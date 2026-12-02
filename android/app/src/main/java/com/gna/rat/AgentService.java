package com.gna.rat;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;
import android.util.Log;

import androidx.core.app.NotificationCompat;

/**
 * The foreground service that hosts the polling worker (report Section 4.3).
 *
 * A foreground service with a persistent notification is exempt from
 * Android's background-execution limits, so the worker keeps running when
 * the app is backgrounded. This is one of the three overlapping persistence
 * mechanisms; it needs no root.
 */
public class AgentService extends Service {

    public static final String TAG = "RATAgent";
    public static final String CHANNEL_ID = "rat_agent_channel";
    public static final int NOTIFICATION_ID = 4242;

    private static final String ACTION_START = "com.gna.rat.START";
    private static final String ACTION_STOP = "com.gna.rat.STOP";

    private PollWorker worker;
    private Thread workerThread;

    /** Start the service (and the worker with it). Safe to call repeatedly. */
    public static void start(Context ctx) {
        Intent i = new Intent(ctx, AgentService.class);
        i.setAction(ACTION_START);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            ctx.startForegroundService(i);
        } else {
            ctx.startService(i);
        }
    }

    public static void stop(Context ctx) {
        Intent i = new Intent(ctx, AgentService.class);
        i.setAction(ACTION_STOP);
        ctx.startService(i);
    }

    @Override
    public void onCreate() {
        super.onCreate();
        createNotificationChannel();
        startForeground(NOTIFICATION_ID, buildNotification());
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        String action = intent != null ? intent.getAction() : null;

        if (ACTION_STOP.equals(action)) {
            Log.i(TAG, "stop requested");
            if (worker != null) {
                worker.quit();
            }
            stopForeground(true);
            stopSelf();
            return START_NOT_STICKY;
        }

        // Default path: make sure the worker is running.
        if (workerThread == null || !workerThread.isAlive()) {
            worker = new PollWorker(this);
            workerThread = new Thread(worker, "rat-poll-worker");
            workerThread.setDaemon(true);
            workerThread.start();
            Log.i(TAG, "poll worker started");
        }
        // START_STICKY so Android restarts the service if it is killed.
        return START_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        if (worker != null) {
            worker.quit();
        }
        super.onDestroy();
    }

    private void createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm == null) {
                return;
            }
            NotificationChannel ch = new NotificationChannel(
                    CHANNEL_ID, "Device Agent", NotificationManager.IMPORTANCE_LOW);
            ch.setDescription("Keeps the device agent running");
            ch.setShowBadge(false);
            nm.createNotificationChannel(ch);
        }
    }

    private Notification buildNotification() {
        String title = "Device Agent";
        String text = "Running";
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            return new NotificationCompat.Builder(this, CHANNEL_ID)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setSmallIcon(android.R.drawable.stat_sys_upload_done)
                    .setPriority(NotificationCompat.PRIORITY_LOW)
                    .setOngoing(true)
                    .build();
        }
        Notification.Builder b = new Notification.Builder(this)
                .setContentTitle(title)
                .setContentText(text)
                .setSmallIcon(android.R.drawable.stat_sys_upload_done)
                .setOngoing(true);
        return b.build();
    }
}

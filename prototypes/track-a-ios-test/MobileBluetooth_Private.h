#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <stdbool.h>

typedef struct BTSessionImpl BTSessionImpl;
typedef struct BTLocalDeviceImpl BTLocalDeviceImpl;
typedef struct BTDeviceImpl BTDeviceImpl;

typedef void (*BTSessionEventCallback)(BTSessionImpl *session, int event, int result, void *userData);

int BTSessionAttachWithQueue(BTSessionImpl **session,
                             const char *sessionName,
                             dispatch_queue_t queue,
                             BTSessionEventCallback callback,
                             void *userData);

int BTSessionDetachWithQueue(BTSessionImpl *session);

int BTLocalDeviceGetDefault(BTSessionImpl *session, BTLocalDeviceImpl **localDevice);
int BTLocalDeviceGetAdvertisingStatus(BTLocalDeviceImpl *localDevice, int *advertising);
int BTLocalDeviceSetDiscoverable(BTLocalDeviceImpl *localDevice, bool discoverable);
int BTLocalDeviceSetConnectable(BTLocalDeviceImpl *localDevice, bool connectable);

// Prototype inferred from symbols only. Do not call until attach/default/status probes work.
int BTLocalDeviceAdvertiseData(BTLocalDeviceImpl *localDevice, void *data, unsigned int length);
int BTLocalDeviceRemoveData(BTLocalDeviceImpl *localDevice, void *data, unsigned int length);

int BTDeviceSetHIDProperties(BTDeviceImpl *device,
                             unsigned int vendorIDSource,
                             unsigned int vendorID,
                             unsigned int productID,
                             unsigned int version,
                             unsigned int hidType);

int BTDeviceGetHIDDeviceBehavior(BTDeviceImpl *device, unsigned int *behavior);

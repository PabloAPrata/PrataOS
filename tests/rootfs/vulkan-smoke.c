#include <stdio.h>
#include <stdlib.h>
#include <vulkan/vulkan.h>
int main(void) {
    VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "rootfs-smoke", .apiVersion = VK_API_VERSION_1_0 };
    VkInstanceCreateInfo info = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
    VkInstance instance;
    VkResult rc = vkCreateInstance(&info, NULL, &instance);
    if (rc != VK_SUCCESS) { fprintf(stderr, "vkCreateInstance: %d\n", rc); return 1; }
    uint32_t count = 0;
    rc = vkEnumeratePhysicalDevices(instance, &count, NULL);
    if (rc != VK_SUCCESS || count == 0) { fprintf(stderr, "vkEnumeratePhysicalDevices: %d count=%u\n", rc, count); vkDestroyInstance(instance, NULL); return 1; }
    VkPhysicalDevice *devices = calloc(count, sizeof(*devices));
    if (!devices) { vkDestroyInstance(instance, NULL); return 1; }
    rc = vkEnumeratePhysicalDevices(instance, &count, devices);
    if (rc != VK_SUCCESS) { free(devices); vkDestroyInstance(instance, NULL); return 1; }
    VkPhysicalDeviceProperties properties;
    vkGetPhysicalDeviceProperties(devices[0], &properties);
    printf("Vulkan: %s, API %u.%u.%u\n", properties.deviceName, VK_API_VERSION_MAJOR(properties.apiVersion), VK_API_VERSION_MINOR(properties.apiVersion), VK_API_VERSION_PATCH(properties.apiVersion));
    free(devices); vkDestroyInstance(instance, NULL); return 0;
}

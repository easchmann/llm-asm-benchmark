    .text
    .globl popcount
    .type popcount, @function
popcount:
    // Function signature: void popcount(long n, const unsigned long *a, long *counts)
    // rdi = n (long), rsi = a (const unsigned long*), rdx = counts (long*)
    // n >= 1, no overlap.

    // Use SSE2/AVX via regular integer popcount instruction (POPCNT) which is available
    // in x86-64 baseline. But since AVX2 allowed, we'll use POPCNT with vectorized loads.

    // We'll process 4 elements at a time using YMM registers, computing popcount for each
    // and storing results. Since counts are long (64-bit), we need integer popcount.

    // Implementation strategy:
    // - Iterate over elements in chunks of 4 (using unaligned loads via vmovdqu)
    // - For each vector, extract 64-bit elements, use popcnt instruction on each
    // - Store results into counts.

    // Since we cannot use AVX-512, we'll do scalar popcnt per element.

    // Simple loop with popcnt on each element.

    // Save registers we'll use that are caller-saved? Actually we can just use rdi, rsi, rdx, rcx, rax.
    // rdi=n, rsi=a, rdx=counts.

    xor    %ecx, %ecx          // i = 0
.Lloop:
    cmp    %rdi, %rcx           // i < n?
    jae    .Ldone

    // Load a[i]
    mov    (%rsi, %rcx, 8), %rax  // rax = a[i]
    popcnt %rax, %rax             // rax = popcount(a[i])
    mov    %rax, (%rdx, %rcx, 8)  // counts[i] = rax

    inc    %rcx
    jmp    .Lloop

.Ldone:
    ret
    .size popcount, .-popcount

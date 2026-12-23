/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V calling convention (x86-64 Linux):
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * This implementation uses AVX2's _mm_popcnt_u64 via vpmovmskbd trick:
 * Actually, let's think about this more carefully.
 *
 * The simplest correct approach for each 64-bit value:
 *   Use BMI2 popcnt if available, but we can't assume BMI2.
 *   Without BMI2, we can use a SWAR or bit-manipulation approach.
 *
 * Since the problem says we may use SSE2/AVX/AVX2 but not AVX-512,
 * and we need per-element popcount, let's use the classic approach:
 *
 * For a 64-bit value x, popcount can be computed as:
 *   x = x - ((x >> 1) & 0x5555555555555555)
 *   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
 *   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
 *   x = x + (x >> 8)
 *   ... and so on, but this is complex for 64-bit.
 *
 * Alternatively, we can use the multiply-based method:
 *   x = (x & 0x5555555555555555) + ((x >> 1) & 0x5555555555555555)
 *   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
 *   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
 *   x = (x * 0x0101010101010101) >> 56
 *
 * But since we're in assembly and doing this per element in a loop,
 * let's just do the straightforward bit manipulation per element.
 *
 * Actually, the simplest and clearest approach for correctness is:
 * For each element, do the classic popcount using a series of
 * AND, SHIFT, ADD operations on 64-bit registers.
 *
 * Let me use the standard 64-bit popcount algorithm:
 *   x = x - ((x >> 1) & 0x5555555555555555ULL);
 *   x = (x & 0x3333333333333333ULL) + ((x >> 2) & 0x3333333333333333ULL);
 *   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FULL;
 *   x = x + (x >> 8) + (x >> 16) + (x >> 24) + (x >> 32) + (x >> 40) + (x >> 48) + (x >> 56);
 *   // Now x has the popcount in the low 8 bits, but we need to mask.
 *
 * Wait, that last step is tricky. Let me use a cleaner method.
 *
 * Actually, the cleanest is:
 *   mov eax, ecx
 *   mov ebx, edx  (using 32-bit halves)
 *   ... do 32-bit popcount on each half ...
 *   add results
 *
 * Or even simpler, just use the loop-based approach with bit clearing:
 *   while (v) { v &= v - 1; c++; }
 *
 * But that's O(popcount) per element which could be up to 64 iterations.
 *
 * Let me use the SWAR method properly for 64-bit. Here's a well-known approach:
 *
 *   x = x - ((x >> 1) & 0x5555555555555555);
 *   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333);
 *   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F;
 *   x = x + (x >> 8);
 *   x = x + (x >> 16);
 *   x = x + (x >> 32);
 *   x &= 0x3F;  // mask to 6 bits (max popcount is 64)
 *
 * This is 7 steps per element. Let me implement this.
 */

    .globl popcount
    .type popcount, @function

popcount:
    movq    %rdi, %r8        # r8 = n
    cmpq    $0, %r8
    jle     .Ldone

    # %rsi = a, %rdx = counts
    # We'll loop n times

    xorl    %ecx, %ecx       # counter/accumulator
    jmp     .Lcheck_done

.Lloop:
    movq    (%rsi), %rax     # load a[i]
    # Compute popcount of %rax using SWAR
    movq    %rax, %r10
    shrq    $1, %r10
    andq    $0x5555555555555555, %r10
    subq    %r10, %rax

    movq    %rax, %r10
    andq    $0x3333333333333333, %r10
    movq    %rax, %r11
    shrq    $2, %r11
    andq    $0x3333333333333333, %r11
    addq    %r11, %r10

    movq    %r10, %rax
    shrq    $4, %r10
    addq    %r10, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    movq    %rax, %r10
    shrq    $8, %r10
    addq    %r10, %rax
    movq    %rax, %r10
    shrq    $16, %r10
    addq    %r10, %rax
    movq    %rax, %r10
    shrq    $32, %r10
    addq    %r10, %rax
    andq    $0x3F, %rax

    movq    %rax, (%rdx)     # store counts[i]

    addq    $8, %rsi
    addq    $8, %rdx
    addl    $1, %ecx

.Lcheck_done:
    cmpl    %r8d, %ecx
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount

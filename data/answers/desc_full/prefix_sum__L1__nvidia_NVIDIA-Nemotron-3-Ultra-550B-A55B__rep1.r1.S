/*
 * prefix_sum - Inclusive prefix sum (scan) of 64-bit integers.
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI:
 *   RDI = n
 *   RSI = a
 *   RDX = out
 */
.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Prologue: arguments in RDI, RSI, RDX. */
    /* RAX will hold the running scalar sum (carry-in). */
    xorq    %rax, %rax            # running_sum = 0
    vxorpd  %ymm4, %ymm4, %ymm4   # YMM4 = 0 (constant zero vector)

    /* Vector loop: process 4 elements (32 bytes) per iteration using AVX2. */
    movq    %rdi, %rcx            # RCX = n
    shrq    $2, %rcx              # RCX = n / 4
    testq   %rcx, %rcx
    jz      .Lremainder           # Skip vector loop if n < 4

.Lvector_loop:
    /* Load 4 elements from a */
    vmovdqu (%rsi), %ymm0         # YMM0 = [a0, a1, a2, a3]

    /* Inclusive scan within each 128-bit lane (2 elements per lane). */
    /* VPALIGNR shifts right by 8 bytes (1 qword) within each lane, zero-filled from YMM4. */
    vpalignr $8, %ymm0, %ymm4, %ymm1   # YMM1 = [0, a0, 0, a2]
    vpaddq   %ymm1, %ymm0, %ymm0       # YMM0 = [a0, a0+a1, a2, a2+a3]

    /* Cross-lane fix-up: add lane0_sum (a0+a1) to all elements of lane1. */
    vextracti128 $1, %ymm0, %xmm1      # XMM1 = high lane  [a2,     a2+a3]
    vextracti128 $0, %ymm0, %xmm2      # XMM2 = low lane   [a0,     a0+a1]

    /* Broadcast lane0_sum (high qword of XMM2) to both qwords of XMM3. */
    vpsrlq   $64, %xmm2, %xmm3         # XMM3 = [0, a0+a1]
    vpermilpd $3, %xmm3, %xmm3         # XMM3 = [a0+a1, a0+a1]  (broadcast high qword)

    vpaddq   %xmm3, %xmm1, %xmm1       # XMM1 = [a2+sum, a2+a3+sum]
    vinserti128 $1, %xmm1, %ymm0, %ymm0# YMM0 = [a0, a0+a1, a2+sum, a2+a3+sum]

    /* Add running scalar sum (carry-in) to the whole vector. */
    vmovq    %rax, %xmm3               # XMM3 = [running_sum, 0]
    vpbroadcastq %xmm3, %ymm3          # YMM3 = [running_sum] x4
    vpaddq   %ymm3, %ymm0, %ymm0       # YMM0 += running_sum

    /* Store results to out. */
    vmovdqu  %ymm0, (%rdx)

    /* Update running_sum with the last element of the vector (index 3). */
    vextracti128 $1, %ymm0, %xmm1      # XMM1 = [elem2, elem3]
    vpsrlq   $64, %xmm1, %xmm1         # XMM1 = [0, elem3]
    vmovq    %xmm1, %rax               # RAX = elem3 (new running_sum)

    /* Advance pointers and loop. */
    addq     $32, %rsi                 # a += 4
    addq     $32, %rdx                 # out += 4
    decq     %rcx
    jnz      .Lvector_loop

.Lremainder:
    /* Handle remaining 0..3 elements with scalar code. */
    andq     $3, %rdi                  # RDI = n % 4
    jz       .Lend
    movq     %rdi, %rcx                # RCX = remainder count

.Lscalar_loop:
    movq     (%rsi), %r8               # Load a[i]
    addq     %r8, %rax                 # running_sum += a[i]
    movq     %rax, (%rdx)              # Store out[i]
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rcx
    jnz      .Lscalar_loop

.Lend:
    vzeroupper                         # Clean upper YMM state for ABI compliance
    ret

.size prefix_sum, .-prefix_sum

/*
 * Prefix sum (inclusive scan) implementation using SSE2 instructions.
 * void prefix_sum(long n, const long *a, long *out)
 * System V AMD64 ABI: n in %rdi, a in %rsi, out in %rdx.
 */
.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* Arguments:
     *   %rdi = n (count, >= 1)
     *   %rsi = a (input array)
     *   %rdx = out (output array)
     */

    /* Running sum (carry) in %rax, initialized to 0 */
    xorq    %rax, %rax

    /* Check if we can enter vectorized loop (n >= 2) */
    cmpq    $2, %rdi
    jl      .Lscalar

    /* Vectorized loop: process 2 elements (16 bytes) per iteration */
    .p2align 4
.Lvec_loop:
    /* Load 2 elements from input (unaligned) */
    movdqu  (%rsi), %xmm0         # xmm0 = [a0, a1] (a0 in low 64 bits, a1 in high 64 bits)

    /* Horizontal inclusive scan within the 2 lanes */
    /* xmm0 = [a0, a1] -> [a0, a0+a1] */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1             # xmm1 = [a1, 0] -> shift left by 8 bytes puts a0 into high lane
    paddq   %xmm1, %xmm0          # xmm0 = [a0, a0+a1]

    /* Add running carry (in %rax) to both lanes */
    movq    %rax, %xmm1           # xmm1 = [carry, 0]
    punpcklqdq %xmm1, %xmm1       # xmm1 = [carry, carry]
    paddq   %xmm1, %xmm0          # xmm0 = [a0+carry, a0+a1+carry]

    /* Store result */
    movdqu  %xmm0, (%rdx)

    /* Update carry: extract high qword (total sum of this chunk + old carry) */
    psrldq  $8, %xmm0             # xmm0 = [0, a0+a1+carry]
    movq    %xmm0, %rax           # New carry in %rax (lane 1)

    /* Advance pointers and counters */
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    cmpq    $2, %rdi
    jge     .Lvec_loop

    /* Scalar remainder loop (n = 0 or 1) */
.Lscalar:
    testq   %rdi, %rdi
    jz      .Lend

.Lscalar_loop:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    ret

.size prefix_sum, .-prefix_sum

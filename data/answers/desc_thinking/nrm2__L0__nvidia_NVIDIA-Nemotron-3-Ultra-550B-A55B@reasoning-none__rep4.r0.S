#include <immintrin.h>

.section .text
.balign 32
.globl nrm2
.type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    /* return value in xmm0 */

    testq   %rdi, %rdi
    jle     .L_zero

    /* 4 accumulators to hide latency, AVX2 256-bit */
    vxorpd  %ymm0, %ymm0, %ymm0      /* sum0 */
    vxorpd  %ymm1, %ymm1, %ymm1      /* sum1 */
    vxorpd  %ymm2, %ymm2, %ymm2      /* sum2 */
    vxorpd  %ymm3, %ymm3, %ymm3      /* sum3 */

    movq    %rdi, %rcx
    shrq    $4, %rcx                  /* rcx = n / 4 (each iter processes 4 doubles = 1 ymm) */
    testq   %rcx, %rcx
    je      .L_tail_vec_start

    /* Align destination pointer to 32 bytes if possible to improve load throughput.
     * Process up to 3 vectors (3*4=12 elements) until aligned or we run out of vector iterations. */
    movq    %rsi, %rax
    andq    $31, %rax                 /* misalignment in bytes */
    jz      .L_aligned_vec_loop

    /* Misaligned: process a few iterations with unaligned loads until aligned or done */
    subq    %rax, %rax
    sarq    $3, %rax                  /* rax = misaligned_doubles (bytes/8) */
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax                /* rax = min(misaligned_doubles/4, rcx) in vectors? Actually misaligned_doubles is count of doubles to next align. */
    /* We want number of vectors to process to reach alignment.
     * Each vector = 4 doubles = 32 bytes. If misalignment is not multiple of 32, we need to process until (rsi + processed*32) % 32 == 0.
     * Simpler: just process one vector at a time until aligned or rcx==0. */
    xorq    %rax, %rax                /* vector counter for alignment loop */

.L_align_loop:
    testq   %rcx, %rcx
    jz      .L_tail_vec_start
    vmovupd (%rsi), %ymm4
    vfmadd231pd %ymm4, %ymm4, %ymm0
    addq    $32, %rsi
    decq    %rcx
    testq   $31, %rsi
    jnz     .L_align_loop

.L_aligned_vec_loop:
    /* Main vector loop: process 4 vectors per iteration (16 doubles) to maximize throughput */
    cmpq    $4, %rcx
    jl      .L_vec_tail

.L_vec_loop_4:
    vmovapd (%rsi), %ymm4
    vmovapd 32(%rsi), %ymm5
    vmovapd 64(%rsi), %ymm6
    vmovapd 96(%rsi), %ymm7
    vfmadd231pd %ymm4, %ymm4, %ymm0
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3
    addq    $128, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .L_vec_loop_4

.L_vec_tail:
    /* Process remaining vectors (0-3) one by one */
    testq   %rcx, %rcx
    jz      .L_tail_vec_start
.L_vec_loop_1:
    vmovapd (%rsi), %ymm4
    vfmadd231pd %ymm4, %ymm4, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_vec_loop_1

.L_tail_vec_start:
    /* Horizontal add of the 4 ymm accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Reduce ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       /* xmm0[63:0] += xmm0[127:64] */

    /* Scalar tail: process remaining elements (n % 4) */
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .L_sqrt

    /* rsi already points to next element */
.L_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_scalar_loop

.L_sqrt:
    vsqrtsd %xmm0, %xmm0
    ret

.L_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2

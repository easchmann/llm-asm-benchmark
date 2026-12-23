/*
 * mvt - Matrix-Vector Transpose multiply
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *   for i in 0..n-1:
 *     x1[i] += sum_j A[i][j] * y_1[j]
 *   for j in 0..n-1:
 *     x2[j] += sum_i A[i][j] * y_2[i]
 *
 * Single pass over A, row by row.
 * AVX 256-bit, separate multiply and add.
 */

#include <linux/unistd.h>

.text
.global mvt
.type mvt, @function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    /* Caller-saved registers used: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 */

    mov     %rdi, %r10            /* r10 = n (keep n in rdi for stride) */
    mov     %r9, %r11             /* r11 = current row pointer (starts at A) */
    mov     %rdi, %rax
    and     $-4, %rax             /* rax = n_vec = n & -4 */
    mov     %rax, %r9             /* r9 = n_vec (vector loop limit) */
    xor     %rax, %rax            /* rax = i = 0 (row index) */

.outer_loop:
    cmp     %r10, %rax            /* if i >= n, done */
    jge     .done

    /* Clear accumulator for x1[i] */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Broadcast y_2[i] into ymm3 */
    vbroadcastsd (%r8,%rax,8), %ymm3

    /* Vector loop over columns j = 0 .. n_vec-1 step 4 */
    xor     %r10, %r10            /* r10 = j = 0 */
    cmp     %r9, %r10
    jge     .scalar_part          /* skip if n_vec == 0 */

.vector_loop:
    /* Load A[i][j..j+3] */
    vmovupd (%r11,%r10,8), %ymm4
    /* Load y_1[j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm5

    /* ymm2 += A * y_1 */
    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    /* x2[j..j+3] += A * y_2[i] */
    vmulpd  %ymm4, %ymm3, %ymm0
    vmovupd (%rdx,%r10,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r10,8)

    add     $4, %r10
    cmp     %r9, %r10
    jl      .vector_loop

.scalar_part:
    /* Reduce ymm2 (4 doubles) to scalar in xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm2, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0[0] = sum of 4 elements */

    /* Scalar loop for tail columns j = n_vec .. n-1 */
    vmovsd  %xmm3, %xmm4          /* xmm4 = y_2[i] (scalar) */
    mov     %r9, %r10             /* r10 = j = n_vec */

.scalar_loop:
    cmp     %rdi, %r10
    jge     .update_x1

    vmovsd  (%r11,%r10,8), %xmm5  /* A[i][j] */
    vmovsd  (%rcx,%r10,8), %xmm6  /* y_1[j] */
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0   /* accumulate x1[i] */

    vmulsd  %xmm5, %xmm4, %xmm7   /* A[i][j] * y_2[i] */
    vaddsd  (%rdx,%r10,8), %xmm7, %xmm8
    vmovsd  %xmm8, (%rdx,%r10,8)  /* x2[j] += ... */

    inc     %r10
    jmp     .scalar_loop

.update_x1:
    /* x1[i] += accumulated sum */
    vmovsd  (%rsi,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    /* Advance to next row: row pointer += n * 8 */
    lea     (%r11,%rdi,8), %r11
    inc     %rax
    jmp     .outer_loop

.done:
    vzeroupper
    ret

.size mvt, .-mvt

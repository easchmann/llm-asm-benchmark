/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes (adding to the initial values of x1 and x2):
 *   for i: for j: x1[i] += A[i*n + j] * y_1[j]
 *   for i: for j: x2[i] += A[j*n + i] * y_2[j]
 *
 * Every individual x1[i] / x2[i] accumulates in exactly the sequential
 * order j = 0 .. n-1 (plain vmulsd/vaddsd chains and lane-wise vaddpd,
 * no reassociation, no FMA), so results are bit-identical to the naive
 * C loops.
 *
 * Speed strategy:
 *  - First loop: 4 rows are processed together with independent scalar
 *    accumulation chains, so the add latencies overlap.  Memory access
 *    stays row-major and sequential.
 *  - Second loop: columns of A are strided by n doubles.  16 consecutive
 *    columns are processed per block with ymm accumulators, and for each
 *    row j a 128-byte slice of that row is folded once into the
 *    accumulators, keeping every x2[i] chain in exact j order while the
 *    matrix is streamed only once.
 */
        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        /* args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              /* rbx = n                      */
        mov     %rdi, %r13
        shl     $3, %r13                /* r13 = n*8: row stride of A   */

/* ---------------- x1[i] += A[i][j] * y1[j] ---------------- */
        mov     %r9, %r15               /* r15 = &A[i0*n], i0 = 0       */
        mov     %r13, %r14
        shl     $2, %r14                /* r14 = 4 rows in bytes        */
        mov     %rbx, %r12
        shr     $2, %r12                /* full groups of 4 rows        */
        jz      .Lp1_tail
.Lp1_group:
        vmovsd  (%rsi), %xmm1
        vmovsd  8(%rsi), %xmm2
        vmovsd  16(%rsi), %xmm3
        vmovsd  24(%rsi), %xmm4         /* accumulators x1[i0..i0+3]    */
        mov     %r15, %r11              /* r11 = &A[i0][0]              */
        lea     (%r11,%r13,2), %r10
        add     %r13, %r10              /* r10 = &A[i0+3][0]            */
        mov     %rcx, %rax              /* rax = &y1[j], j = 0          */
        mov     %rbx, %rdi
.Lp1_inner:
        vmovsd  (%rax), %xmm0           /* y1[j]                        */
        vmulsd  (%r11), %xmm0, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1     /* x1[i0]   += A[i0][j]  * y1[j] */
        vmulsd  (%r11,%r13), %xmm0, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2     /* x1[i0+1] += A[i0+1][j]* y1[j] */
        vmulsd  (%r11,%r13,2), %xmm0, %xmm7
        vaddsd  %xmm7, %xmm3, %xmm3     /* x1[i0+2] += A[i0+2][j]* y1[j] */
        vmulsd  (%r10), %xmm0, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4     /* x1[i0+3] += A[i0+3][j]* y1[j] */
        add     $8, %r11
        add     $8, %r10
        add     $8, %rax
        dec     %rdi
        jnz     .Lp1_inner
        vmovsd  %xmm1, (%rsi)
        vmovsd  %xmm2, 8(%rsi)
        vmovsd  %xmm3, 16(%rsi)
        vmovsd  %xmm4, 24(%rsi)
        add     %r14, %r15              /* next group of rows           */
        add     $32, %rsi
        dec     %r12
        jnz     .Lp1_group

.Lp1_tail:                              /* leftover rows (n mod 4)      */
        mov     %rbx, %r12
        and     $3, %r12
        jz      .Lp1_end
.Lp1_trow:
        vmovsd  (%rsi), %xmm1           /* x1[i]                        */
        mov     %rcx, %rax
        mov     %rbx, %rdi
.Lp1_tin:
        vmovsd  (%r15), %xmm0           /* A[i][j]                      */
        vmulsd  (%rax), %xmm0, %xmm0    /*           * y1[j]            */
        vaddsd  %xmm0, %xmm1, %xmm1
        add     $8, %r15                /* ends r15 at start of next row */
        add     $8, %rax
        dec     %rdi
        jnz     .Lp1_tin
        vmovsd  %xmm1, (%rsi)
        add     $8, %rsi
        dec     %r12
        jnz     .Lp1_trow
.Lp1_end:

/* ---------------- x2[i] += A[j][i] * y2[j] ----------------
 * Columns of A are n doubles apart.  Handle 16 consecutive columns per
 * block with ymm accumulators; each x2[i] still accumulates in exact
 * j order while only streaming every row once. */
        mov     %r9, %r15               /* r15 = &A[i0], i0 = 0         */
        mov     %rbx, %r12
        shr     $4, %r12                /* full blocks of 16 columns    */
        jz      .Lp2_tail
.Lp2_block:
        vmovupd (%rdx), %ymm0
        vmovupd 32(%rdx), %ymm1
        vmovupd 64(%rdx), %ymm2
        vmovupd 96(%rdx), %ymm3         /* accumulators x2[i0..i0+15]   */
        mov     %r15, %r10              /* r10 = &A[j*n + i0], j = 0    */
        mov     %r8, %rax
        mov     %rbx, %rdi
.Lp2_inner:
        vbroadcastsd (%rax), %ymm4      /* y2[j] in all lanes           */
        vmovupd (%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0     /* x2[i0..  +3] += A[j][i..]*y2  */
        vmovupd 32(%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%r10), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add     %r13, %r10              /* next row of A                */
        add     $8, %rax                /* next element of y2           */
        dec     %rdi
        jnz     .Lp2_inner
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm1, 32(%rdx)
        vmovupd %ymm2, 64(%rdx)
        vmovupd %ymm3, 96(%rdx)
        add     $128, %r15              /* next column block            */
        add     $128, %rdx
        dec     %r12
        jnz     .Lp2_block

.Lp2_tail:                              /* leftover columns (n mod 16)  */
        mov     %rbx, %r12
        and     $15, %r12
        jz      .Ldone
.Lp2_tcol:
        vmovsd  (%rdx), %xmm1           /* x2[i]                        */
        mov     %r15, %r10              /* r10 = &A[j*n + i], j = 0     */
        mov     %r8, %rax
        mov     %rbx, %rdi
.Lp2_tin:
        vmovsd  (%r10), %xmm0           /* A[j*n + i]                   */
        vmulsd  (%rax), %xmm0, %xmm0    /*            * y2[j]           */
        vaddsd  %xmm0, %xmm1, %xmm1
        add     %r13, %r10
        add     $8, %rax
        dec     %rdi
        jnz     .Lp2_tin
        vmovsd  %xmm1, (%rdx)
        add     $8, %rdx
        add     $8, %r15
        dec     %r12
        jnz     .Lp2_tcol

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits

/* trmm: B <- alpha * (L^T-style accumulation)
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   for i = 0 .. m-1:
 *     for j = 0 .. n-1:
 *       B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
 *
 * A is m x m row-major, unit lower triangular (only entries A[k][i] with k>i used).
 * B is m x n row-major, updated in place.  Rows are processed in increasing i,
 * so rows k>i still hold their original values when row i is computed.
 *
 * SysV AMD64:  rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .align  16
trmm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8               /* m            */
        mov     %rsi, %r9               /* n            */
        mov     %rdx, %r11              /* A            */
        mov     %rcx, %r10              /* B            */

        test    %r8, %r8
        jle     .Ldone
        test    %r9, %r9
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm14      /* ymm14 = alpha broadcast */

        mov     %r9, %rbp
        shl     $3, %rbp                /* rbp = n*8  (row stride of B) */
        mov     %r8, %rsi
        shl     $3, %rsi                /* rsi = m*8  (row stride of A) */

        xor     %rbx, %rbx              /* i = 0 */
        mov     %r10, %r12              /* r12 = &B[i][0] */

/* ---------------------------------------------------------------- row loop */
.Lrow:
        /* r13 = &A[i+1][i] = A + (i+1)*m*8 + i*8 */
        lea     (%r11,%rbx,8), %r13
        add     %rsi, %r13

        /* r14 = number of k iterations = m-1-i */
        mov     %r8, %r14
        sub     %rbx, %r14
        dec     %r14

        xor     %rax, %rax              /* byte offset into the row (j*8) */
        mov     %r9, %rdx               /* remaining columns */

/* ------------------------------------------------- 16 columns at a time */
.Lj16:
        cmp     $16, %rdx
        jl      .Lj4

        vmovupd   (%r12,%rax), %ymm0
        vmovupd 32(%r12,%rax), %ymm1
        vmovupd 64(%r12,%rax), %ymm2
        vmovupd 96(%r12,%rax), %ymm3

        mov     %r14, %rcx
        test    %rcx, %rcx
        jle     .Lj16_store

        mov     %r13, %r15              /* &A[k][i]   */
        lea     (%r12,%rbp), %rdi       /* &B[k][0]   */
        .align  16
.Lj16_k:
        vbroadcastsd (%r15), %ymm4
        vmovupd   (%rdi,%rax), %ymm5
        vmovupd 32(%rdi,%rax), %ymm6
        vmovupd 64(%rdi,%rax), %ymm7
        vmovupd 96(%rdi,%rax), %ymm8
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        add     %rsi, %r15
        add     %rbp, %rdi
        dec     %rcx
        jnz     .Lj16_k

.Lj16_store:
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vmovupd %ymm0,   (%r12,%rax)
        vmovupd %ymm1, 32(%r12,%rax)
        vmovupd %ymm2, 64(%r12,%rax)
        vmovupd %ymm3, 96(%r12,%rax)

        add     $128, %rax
        sub     $16, %rdx
        jmp     .Lj16

/* -------------------------------------------------- 4 columns at a time */
.Lj4:
        cmp     $4, %rdx
        jl      .Lj1

        vmovupd (%r12,%rax), %ymm0

        mov     %r14, %rcx
        test    %rcx, %rcx
        jle     .Lj4_store

        mov     %r13, %r15
        lea     (%r12,%rbp), %rdi
        .align  16
.Lj4_k:
        vbroadcastsd (%r15), %ymm4
        vmulpd  (%rdi,%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     %rsi, %r15
        add     %rbp, %rdi
        dec     %rcx
        jnz     .Lj4_k

.Lj4_store:
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rax)

        add     $32, %rax
        sub     $4, %rdx
        jmp     .Lj4

/* ------------------------------------------------------ scalar tail */
.Lj1:
        test    %rdx, %rdx
        jle     .Lrow_next
.Lj1_loop:
        vmovsd  (%r12,%rax), %xmm0

        mov     %r14, %rcx
        test    %rcx, %rcx
        jle     .Lj1_store

        mov     %r13, %r15
        lea     (%r12,%rbp), %rdi
        .align  16
.Lj1_k:
        vmovsd  (%r15), %xmm4
        vmulsd  (%rdi,%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        add     %rsi, %r15
        add     %rbp, %rdi
        dec     %rcx
        jnz     .Lj1_k

.Lj1_store:
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax)

        add     $8, %rax
        dec     %rdx
        jnz     .Lj1_loop

/* ------------------------------------------------------------ next row */
.Lrow_next:
        add     %rbp, %r12              /* advance to next row of B */
        inc     %rbx
        cmp     %r8, %rbx
        jl      .Lrow

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits

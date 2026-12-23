/* gemver: x86-64 SysV, AVX/AVX2 (no AVX-512, no FMA)
 *
 *  void gemver(long n, double alpha, double beta, double *A,
 *              const double *u1, const double *v1,
 *              const double *u2, const double *v2,
 *              double *w, double *x, const double *y, const double *z)
 *
 *  rdi = n
 *  xmm0 = alpha, xmm1 = beta
 *  rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *  stack: w, x, y, z
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15              /* n            */
        mov     %rsi, %r12              /* A            */
        mov     56(%rsp), %r10          /* w            */
        mov     64(%rsp), %r13          /* x            */
        mov     72(%rsp), %r14          /* y            */
        mov     80(%rsp), %r11          /* z            */

        vbroadcastsd %xmm0, %ymm14      /* alpha        */
        vbroadcastsd %xmm1, %ymm15      /* beta         */

        test    %r15, %r15
        jle     .Ldone

        mov     %r15, %rsi
        and     $-4, %rsi               /* n4 = n & ~3  */

/* ------------------------------------------------------------------
 * Phase 1 + 2 (fused over rows i):
 *      A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *      x[j]    += (beta*y[i]) * A[i][j]
 * ------------------------------------------------------------------ */
        xor     %rbx, %rbx              /* i = 0        */
        mov     %r12, %rbp              /* &A[0][0]     */
.Lrow1:
        vbroadcastsd (%rdx,%rbx,8), %ymm3       /* u1[i]        */
        vbroadcastsd (%r8,%rbx,8), %ymm4        /* u2[i]        */
        vmulsd  (%r14,%rbx,8), %xmm15, %xmm5    /* beta*y[i]    */
        vbroadcastsd %xmm5, %ymm5

        xor     %rax, %rax              /* j = 0        */
        test    %rsi, %rsi
        je      .Lrem1
.Lj1:
        vmovupd (%rcx,%rax,8), %ymm0            /* v1[j]        */
        vmulpd  %ymm3, %ymm0, %ymm0             /* u1[i]*v1[j]  */
        vmovupd (%r9,%rax,8), %ymm1             /* v2[j]        */
        vmulpd  %ymm4, %ymm1, %ymm1             /* u2[i]*v2[j]  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  (%rbp,%rax,8), %ymm0, %ymm0     /* + A[i][j]    */
        vmovupd %ymm0, (%rbp,%rax,8)            /* store A      */
        vmulpd  %ymm5, %ymm0, %ymm2
        vmovupd (%r13,%rax,8), %ymm1            /* x[j]         */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        add     $4, %rax
        cmp     %rsi, %rax
        jb      .Lj1
.Lrem1:
        cmp     %r15, %rax
        jae     .Lnextrow1
.Lj1s:
        vmovsd  (%rcx,%rax,8), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%r9,%rax,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  (%rbp,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp,%rax,8)
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%r13,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        cmp     %r15, %rax
        jb      .Lj1s
.Lnextrow1:
        lea     (%rbp,%r15,8), %rbp     /* next row     */
        inc     %rbx
        cmp     %r15, %rbx
        jb      .Lrow1

/* ------------------------------------------------------------------
 * Phase 3:  x[i] += z[i]
 * ------------------------------------------------------------------ */
        xor     %rax, %rax
        test    %rsi, %rsi
        je      .Lp3rem
.Lp3:
        vmovupd (%r13,%rax,8), %ymm0
        vaddpd  (%r11,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        add     $4, %rax
        cmp     %rsi, %rax
        jb      .Lp3
.Lp3rem:
        cmp     %r15, %rax
        jae     .Lp4init
.Lp3s:
        vmovsd  (%r13,%rax,8), %xmm0
        vaddsd  (%r11,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        cmp     %r15, %rax
        jb      .Lp3s

/* ------------------------------------------------------------------
 * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
 * ------------------------------------------------------------------ */
.Lp4init:
        xor     %rbx, %rbx
        mov     %r12, %rbp
.Lrow4:
        vxorpd  %xmm0, %xmm0, %xmm0     /* acc = 0 (zeroes ymm0) */
        xor     %rax, %rax
        test    %rsi, %rsi
        je      .Lp4horiz
.Lj4:
        vmovupd (%rbp,%rax,8), %ymm1
        vmulpd  (%r13,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %rax
        cmp     %rsi, %rax
        jb      .Lj4
.Lp4horiz:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        cmp     %r15, %rax
        jae     .Lp4store
.Lj4s:
        vmovsd  (%rbp,%rax,8), %xmm1
        vmulsd  (%r13,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rax
        cmp     %r15, %rax
        jb      .Lj4s
.Lp4store:
        vmulsd  %xmm14, %xmm0, %xmm0            /* alpha * dot  */
        vaddsd  (%r10,%rbx,8), %xmm0, %xmm0     /* + w[i]       */
        vmovsd  %xmm0, (%r10,%rbx,8)
        lea     (%rbp,%r15,8), %rbp
        inc     %rbx
        cmp     %r15, %rbx
        jb      .Lrow4

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits

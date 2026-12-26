        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        /* void syrk(long n, long m, double alpha, double beta,
         *           double *C, const double *A)
         * rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
         *
         * C is n x n and A is n x m, both row-major; only the lower
         * triangle of C (j <= i) is read/updated.
         */
        pushq   %rbx
        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = 4*(m/4): end of vector part */
        movq    %rdx, %r9               /* r9 = pointer to row i of C        */
        movq    %rcx, %r8               /* r8 = pointer to row i of A        */
        xorl    %edx, %edx              /* i = 0 ; rcx is kept = base of A   */

        .p2align 4
.Lrow:                                  /* for i = 0 ... n-1                 */
        movq    %rcx, %r10              /* r10 = row j of A starting at A    */
        xorl    %r11d, %r11d            /* j = 0                             */

        .p2align 4
.Lcol:                                  /* for j = 0 ... i                   */
        /* d = sum_k A[i][k] * A[j][k] */
        vpxor   %ymm2, %ymm2, %ymm2     /* dot accumulator (4 lanes)         */
        xorl    %eax, %eax              /* k = 0                             */
        testq   %rbx, %rbx
        jz      .Lrest                  /* m < 4: vector part empty          */

        .p2align 4
.Lvec:
        vmovupd (%r8,%rax,8), %ymm3     /* A[i][k .. k+3]                    */
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jl      .Lvec

        /* horizontal reduce of ymm2 into xmm2[0] */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     /* [p0+p2, p1+p3]                    */
        vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = total sum               */

.Lrest:                                 /* scalar tail k = rbx ... m-1       */
        cmpq    %rsi, %rax
        jge     .Lupdate
        .p2align 4
.Lsca:
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lsca

.Lupdate:                               /* C[i][j] = beta*C[i][j] + alpha*d  */
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3     /* beta * C[i][j]                    */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * dot                       */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        leaq    (%r10,%rsi,8), %r10     /* next row j of A (row length m)    */
        incq    %r11                    /* j++                               */
        cmpq    %rdx, %r11
        jle     .Lcol                   /* continue while j <= i             */

        leaq    (%r9,%rdi,8), %r9       /* next row of C (row length n)      */
        leaq    (%r8,%rsi,8), %r8       /* next row i of A (row length m)    */
        incq    %rdx                    /* i++                               */
        cmpq    %rdi, %rdx
        jl      .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits

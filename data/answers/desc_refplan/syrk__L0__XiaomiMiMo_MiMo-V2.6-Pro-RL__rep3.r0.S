        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        /* System V: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx */
        pushq   %rbx
        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = 4 * (m / 4): vector part bound */
        movq    %rdx, %r9               /* r9  = base of current row of C */
        movq    %rcx, %r8               /* r8  = base of row i of A */
        xorl    %edx, %edx              /* i = 0 (rdx is free from here on) */

        .p2align 4
.Lrow:                                  /* for i = 0 .. n-1 */
        movq    %r8, %r10               /* r10 = base of row j of A (starts at A) */
        xorl    %r11d, %r11d            /* j = 0 */

        .p2align 4
.Lcol:                                  /* for j = 0 .. i */
        vpxor   %ymm2, %ymm2, %ymm2     /* dot accumulator */
        xorl    %eax, %eax              /* k = 0 */
        testq   %rbx, %rbx
        jz      .Lrest                  /* m < 4: no vector part */

        .p2align 4
.Lvec:                                  /* vector dot product, 4 terms per pass */
        vmovupd (%r8,%rax,8), %ymm3     /* A[i][k .. k+3] */
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jl      .Lvec

        /* reduce the 4 lanes of ymm2 to a scalar in xmm2[0] */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = dot */

.Lrest:                                 /* scalar tail for k = rbx .. m-1 */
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

.Lupdate:                               /* C[i][j] = beta*C[i][j] + alpha*dot */
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)

        leaq    (%r10,%rsi,8), %r10     /* next row of A for j */
        incq    %r11                    /* j++ */
        cmpq    %rdx, %r11
        jle     .Lcol                   /* continue while j <= i */

        leaq    (%r9,%rdi,8), %r9       /* next row of C  (row length n) */
        leaq    (%r8,%rsi,8), %r8       /* next row of A  (row length m) */
        incq    %rdx                    /* i++ */
        cmpq    %rdi, %rdx
        jl      .Lrow

        vzeroupper
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits

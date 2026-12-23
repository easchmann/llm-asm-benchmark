/* syrk(n, m, alpha, beta, C, A)
 *
 *   C(i,j) = beta * C(i,j) + alpha * sum_{k=0}^{m-1} A(i,k) * A(j,k)   for j <= i
 *
 * C is n x n and A is n x m, both row-major.  Only the lower triangle of C
 * (including the diagonal) is touched.
 *
 * The sum over k for a fixed element (i,j) is accumulated in exactly the same
 * order as in the reference loop, so the produced values are bit-identical to
 * it.  Vectorisation is applied across j (4 columns at a time, blocked per
 * k), which keeps every lane's accumulation order unchanged.
 *
 * Register use (%rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
 *               %rdx = C, %rcx = A on entry)
 *   %rbx  = A (base)
 *   %rbp  = pointer to row i of C
 *   %r11  = pointer to row i of A
 *   %r8   = 8*m  (row stride of A)
 *   %r9   = 8*n  (row stride of C)
 *   %r10  = end of the current row of C  (first element after the diagonal)
 *   %rdi  = outer loop counter
 *   %rcx  = C element pointer (i,j)
 *   %r12  = A row j pointer (j = j0)
 *   %r13,%r14,%r15 = A rows j0+1, j0+2, j0+3
 *   %rax  = byte offset along the rows inside the k loop
 *   %rdx  = k loop counter
 *   %ymm1 = beta in every lane, %xmm0 = alpha
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %rbp              /* pointer to row i of C        */
        movq    %rcx, %rbx              /* A                            */
        leaq    0(,%rdi,8), %r9         /* 8*n                          */
        leaq    0(,%rsi,8), %r8         /* 8*m                          */
        leaq    8(%rbp), %r10           /* end of the j loop for i = 0  */
        vbroadcastsd %xmm1, %ymm1       /* beta in every lane           */
        movq    %rbx, %r11              /* pointer to row i of A        */

.Lrow:
        movq    %rbp, %rcx              /* C(i,j), j = 0                */
        movq    %rbx, %r12              /* A(j,0), j = 0                */

.Lblk_test:
        leaq    32(%rcx), %rax          /* room for 4 columns?          */
        cmpq    %r10, %rax
        ja      .Ltail_test

.Lblk:                                  /* update C(i,j0 .. j0+3)       */
        leaq    (%r12,%r8,1), %r13      /* row j0+1 of A                */
        leaq    (%r13,%r8,1), %r14      /* row j0+2 of A                */
        leaq    (%r14,%r8,1), %r15      /* row j0+3 of A                */
        vmovupd  (%rcx), %ymm2          /* C(i,j0..j0+3)                */
        vmulpd   %ymm1, %ymm2, %ymm2    /* * beta                       */
        xorq     %rax, %rax             /* byte offset along the rows   */
        movq     %rsi, %rdx             /* k loop counter               */
.Lk:
        vmulsd   %xmm0, (%r11,%rax,1), %xmm4  /* s = alpha * A(i,k)     */
        vmovsd   (%r12,%rax,1), %xmm5
        vmovsd   (%r13,%rax,1), %xmm6
        vmovsd   (%r14,%rax,1), %xmm7
        vmovsd   (%r15,%rax,1), %xmm3
        vunpcklpd %xmm6, %xmm5, %xmm5    /* [A(j0,k)   A(j0+1,k)]      */
        vunpcklpd %xmm3, %xmm7, %xmm7    /* [A(j0+2,k) A(j0+3,k)]      */
        vinsertf128 $1, %xmm7, %ymm5, %ymm5
        vbroadcastsd %xmm4, %ymm4        /* s in all lanes              */
        vmulpd   %ymm4, %ymm5, %ymm5     /* s * A(j,k)                  */
        vaddpd   %ymm5, %ymm2, %ymm2     /* accumulate                  */
        addq     $8, %rax
        decq     %rdx
        jnz      .Lk
        vmovupd  %ymm2, (%rcx)           /* store C(i,j0..j0+3)         */
        leaq     (%r15,%r8,1), %r12      /* next row j0+4 of A          */
        addq     $32, %rcx
        jmp      .Lblk_test

.Ltail_test:
        cmpq     %r10, %rcx
        jae      .Lrow_done

.Ltail:                                  /* scalar update of C(i,j)     */
        vmulsd   %xmm1, (%rcx), %xmm2    /* C(i,j) * beta               */
        xorq     %rax, %rax
        movq     %rsi, %rdx
.Lk2:
        vmulsd   %xmm0, (%r11,%rax,1), %xmm4  /* s = alpha * A(i,k)     */
        vmulsd   %xmm4, (%r12,%rax,1), %xmm4  /* s * A(j,k)             */
        vaddsd   %xmm4, %xmm2, %xmm2          /* accumulate             */
        addq     $8, %rax
        decq     %rdx
        jnz      .Lk2
        vmovsd   %xmm2, (%rcx)
        leaq     (%r12,%r8,1), %r12      /* next row j of A             */
        addq     $8, %rcx
        jmp      .Ltail_test

.Lrow_done:
        addq     %r9, %rbp               /* next row of C               */
        leaq     8(%r10,%r9), %r10       /* end of that row             */
        addq     %r8, %r11               /* next row of A               */
        decq     %rdi
        jnz      .Lrow

        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack, "", @progbits

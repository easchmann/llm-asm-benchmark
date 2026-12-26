/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C   (row-major, x86-64 System V) */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* save callee-saved registers (48 bytes of stack) */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack arguments have moved by 48 bytes */
        movq    56(%rsp), %r10              /* r10 = B */
        movq    64(%rsp), %r11              /* r11 = C */
        movq    72(%rsp), %r12              /* r12 = D */

        movq    %r9, %r14                   /* r14 = row pointer into A */
        movq    %rsi, %r9
        andq    $-4, %r9                    /* r9  = nj & ~3 */

        /* -------------------------------------------------------- */
        /* phase 1:  tmp = alpha * A * B                            */
        /* rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r10=B                 */
        /* rbx=i  rbp=k  rax=j  r13=&tmp[i][0]  r14=&A[i][0]        */
        /* r15=&B[k][0]                                             */
        /* -------------------------------------------------------- */

        xorq    %rbx, %rbx                  /* i = 0 */
        movq    %r8, %r13                   /* &tmp[i][0] */
.L1i:
        /* clear tmp[i][0..nj-1] */
        xorl    %eax, %eax
        vxorpd  %ymm4, %ymm4, %ymm4
        cmpq    %r9, %rax
        jae     .L1zscalar
.L1zvec:
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L1zvec
.L1zscalar:
        cmpq    %rsi, %rax
        jae     .L1zdone
.L1zloop:
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1zloop
.L1zdone:

        xorq    %rbp, %rbp                  /* k = 0 */
        movq    %r10, %r15                  /* &B[k][0] */
.L1k:
        vmovsd  (%r14,%rbp,8), %xmm2        /* A[i][k] */
        vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * A[i][k] */
        vbroadcastsd %xmm2, %ymm2           /* broadcast scalar */

        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .L1jtail
.L1jvec:
        vmovupd (%r15,%rax,8), %ymm4        /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm5         /* s * B        */
        vaddpd  (%r13,%rax,8), %ymm5, %ymm4 /* tmp + product */
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L1jvec
.L1jtail:
        cmpq    %rsi, %rax
        jae     .L1kdone
.L1jscal:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm5
        vaddsd  (%r13,%rax,8), %xmm5, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1jscal
.L1kdone:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15         /* next row of B */
        cmpq    %rdx, %rbp
        jb      .L1k

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp */
        leaq    (%r14,%rdx,8), %r14         /* next row of A   */
        cmpq    %rdi, %rbx
        jb      .L1i

        /* -------------------------------------------------------- */
        /* phase 2:  D = beta * D + tmp * C                         */
        /* r9 = nl & ~3  rbp=j  rax=l  r13=&tmp[i][0]               */
        /* r14=&D[i][0]  r15=&C[k][0] (= j-th row of C)             */
        /* -------------------------------------------------------- */

        vbroadcastsd %xmm1, %ymm3           /* beta broadcast */
        movq    %rcx, %r9
        andq    $-4, %r9                    /* r9 = nl & ~3 */

        xorq    %rbx, %rbx                  /* i = 0 */
        movq    %r8, %r13                   /* &tmp[i][0] */
        movq    %r12, %r14                  /* &D[i][0]   */
.L2i:
        /* D[i][0..nl-1] *= beta */
        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .L2stail
.L2svec:
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L2svec
.L2stail:
        cmpq    %rcx, %rax
        jae     .L2jinit
.L2sloop:
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .L2sloop
.L2jinit:
        xorq    %rbp, %rbp                  /* j = 0 */
        movq    %r11, %r15                  /* &C[j][0] */
.L2j:
        vbroadcastsd (%r13,%rbp,8), %ymm2   /* tmp[i][j] */

        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .L2ltail
.L2lvec:
        vmovupd (%r15,%rax,8), %ymm4        /* C[j][l..l+3] */
        vmulpd  %ymm2, %ymm4, %ymm5         /* tmp * C      */
        vaddpd  (%r14,%rax,8), %ymm5, %ymm4 /* D + product  */
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L2lvec
.L2ltail:
        cmpq    %rcx, %rax
        jae     .L2jdone
.L2lscal:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm5
        vaddsd  (%r14,%rax,8), %xmm5, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .L2lscal
.L2jdone:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15         /* next row of C */
        cmpq    %rsi, %rbp
        jb      .L2j

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp */
        leaq    (%r14,%rcx,8), %r14         /* next row of D   */
        cmpq    %rdi, %rbx
        jb      .L2i

        vzeroupper

        /* restore callee-saved registers */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits

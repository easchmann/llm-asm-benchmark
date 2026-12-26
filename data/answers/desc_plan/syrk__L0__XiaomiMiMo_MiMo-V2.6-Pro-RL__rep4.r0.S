/*  syrk:  lower-triangular rank-k update, row-major
 *
 *  syrk(n, m, alpha, beta, C, A)
 *      C is n x n, A is n x m, both row-major.
 *      For j <= i:  C[i][j] = beta*C[i][j] + sum_k (alpha*A[i][k]) * A[j][k]
 *      Entries j > i of C are left untouched.
 *
 *  x86-64 System V:  n=rdi  m=rsi  alpha=xmm0  beta=xmm1  C=rdx  A=rcx
 *
 *  The per-element operation sequence is kept exactly as the reference:
 *  one multiply by beta, then m adds in increasing k, each addend computed
 *  as round(round(alpha*A[i][k]) * A[j][k]).  Only vmulpd/vmulpd-scalar and
 *  vaddpd/vaddsd are used (no FMA), and the k-order is preserved, hence the
 *  result is bit-identical to the scalar reference.
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* rsp is 16-byte aligned here */

        subq    $32, %rsp

        movq    %rdi, %r14
        salq    $3, %r14                /* r14 = 8*n : row stride of C       */
        movq    %rsi, %r15
        salq    $3, %r15                /* r15 = 8*m : row stride of A       */

        /* ymm14 = (0, r15, 2*r15, 3*r15) : gather index vector            */
        xorq    %rax, %rax
        movq    %rax, (%rsp)
        movq    %r15, 8(%rsp)
        leaq    (%r15,%r15), %rax
        movq    %rax, 16(%rsp)
        leaq    (%r15,%r15,2), %rax
        movq    %rax, 24(%rsp)
        vmovdqu (%rsp), %ymm14
        addq    $32, %rsp

        vbroadcastsd %xmm1, %ymm15      /* beta in 4 lanes                  */

        movq    %rdx, %r12              /* r12 = &C[i][0]                   */
        movq    %rcx, %r13              /* r13 = &A[i][0]                   */
        xorq    %rbx, %rbx              /* i = 0                            */

        .p2align 4
.Li:
        cmpq    %rdi, %rbx
        jge     .Ldone

        leaq    1(%rbx), %r8            /* L = i+1 live elements            */
        movq    %r8, %r10
        shrq    $2, %r10                /* Nblk = L >> 2                    */
        movq    %r12, %r9               /* r9 = &C[i][jb],  jb = 0          */
        movq    %rcx, %rax              /* rax = &A[jb][0], jb = 0          */
        testq   %r10, %r10
        jz      .Ltail                  /* nothing wide to do               */

        .p2align 4
.Lblk:
        vmovupd (%r9), %ymm10           /* C[i][jb .. jb+3]                 */
        vmulpd  %ymm15, %ymm10, %ymm12  /* acc = beta * C  (fused scaling)  */
        movq    %r13, %r8               /* r8 = &A[i][k]                    */
        movq    %rax, %r11              /* r11 = &A[jb][k]                  */
        movq    %rsi, %rdx              /* k countdown = m                  */
        .p2align 4
.Lk:
        vmulsd  (%r8), %xmm0, %xmm4     /* s = alpha * A[i][k]              */
        vbroadcastsd %xmm4, %ymm11      /* s in 4 lanes                     */
        vpcmpeqd %ymm13, %ymm13, %ymm13                         /* mask    */
        vpgatherpd %ymm13, (%r11,%ymm14,1), %ymm10  /* A[jb..jb+3][k]      */
        vmulpd  %ymm11, %ymm10, %ymm10  /* s * A[jb+t][k]                  */
        vaddpd  %ymm10, %ymm12, %ymm12  /* acc += ...                      */
        addq    $8, %r8
        addq    $8, %r11
        decq    %rdx
        jnz     .Lk

        vmovupd %ymm12, (%r9)           /* C[i][jb .. jb+3] = acc          */
        addq    $32, %r9                /* next C block                     */
        leaq    (%rax,%r15,4), %rax     /* next A block (4 rows)            */
        decq    %r10
        jnz     .Lblk

        /* r9 = &C[i][L4],  rax = &A[L4][0],  L4 = 4*Nblk                   */
.Ltail:
        leaq    1(%rbx), %r10
        andq    $3, %r10                /* T = (i+1) & 3                    */
        testq   %r10, %r10
        jz      .Lnext

        .p2align 4
.Ltj:
        vmulsd  (%r9), %xmm1, %xmm3     /* c = beta * C[i][j]               */
        movq    %rax, %r11              /* r11 = &A[j][k]                   */
        movq    %r13, %r8               /* r8 = &A[i][k]                    */
        movq    %rsi, %rdx              /* k countdown = m                  */
.Ltk:
        vmulsd  (%r8), %xmm0, %xmm4     /* alpha * A[i][k]                  */
        vmulsd  (%r11), %xmm4, %xmm5    /* (alpha*A[i][k]) * A[j][k]        */
        vaddsd  %xmm5, %xmm3, %xmm3     /* c += ...                         */
        addq    $8, %r8
        addq    $8, %r11
        decq    %rdx
        jnz     .Ltk
        vmovsd  %xmm3, (%r9)            /* C[i][j] = c                      */
        addq    $8, %r9
        addq    %r15, %rax              /* next row of A                    */
        decq    %r10
        jnz     .Ltj

.Lnext:
        addq    %r14, %r12              /* next row of C                    */
        addq    %r15, %r13              /* next row of A                    */
        incq    %rbx
        jmp     .Li

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits

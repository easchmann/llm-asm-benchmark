        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        /* System V x86-64:
           n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx */
        vmovapd %xmm0, %xmm13               /* alpha */
        vmovapd %xmm1, %xmm12               /* beta  */

        movq    %rdi, %rbx                  /* n */
        movq    %rsi, %r14                  /* m */
        movq    %rdx, %r12                  /* C */
        movq    %rcx, %r13                  /* A */
        imulq   $8, %r14, %r15              /* A row stride in bytes (8*m) */

        /* row/col blocking factor pb */
        movq    $32, %rax
        cmpq    $64, %r14
        jbe     .Lpbdone
        movq    $16, %rax
        cmpq    $256, %r14
        jbe     .Lpbdone
        movq    $8, %rax
        cmpq    $1024, %r14
        jbe     .Lpbdone
        movq    $4, %rax
.Lpbdone:
        movq    %rax, %rbp                  /* pb */

        movq    $0, 0(%rsp)                 /* i0 = 0 */
.Li0:
        movq    0(%rsp), %rax
        cmpq    %rbx, %rax
        jge     .Ldone

        leaq    (%rax,%rbp), %rcx
        cmpq    %rbx, %rcx
        cmovg   %rbx, %rcx
        movq    %rcx, 8(%rsp)               /* iend = min(i0+pb, n) */
        movq    $0, 16(%rsp)                /* j0 = 0 */

.Lj0:
        movq    0(%rsp), %rax               /* i0 */
        movq    16(%rsp), %rcx              /* j0 */
        cmpq    %rcx, %rax
        jl      .Lnext_i0                   /* j0 > i0 : no more column blocks */

        leaq    (%rcx,%rbp), %rdx
        cmpq    %rbx, %rdx
        cmovg   %rbx, %rdx
        movq    %rdx, 24(%rsp)              /* jend = min(j0+pb, n) */

        movq    %rax, 32(%rsp)              /* i = i0 */

.Li:
        movq    32(%rsp), %rdi              /* i */
        cmpq    8(%rsp), %rdi
        jge     .Lnext_j0

        leaq    1(%rdi), %rax               /* i+1 */
        movq    24(%rsp), %rcx              /* jend */
        cmpq    %rcx, %rax
        cmovg   %rcx, %rax                  /* min(i+1, jend) */
        subq    16(%rsp), %rax              /* min(i+1,jend) - j0 = #dots */
        movq    %rax, %r8

        /* pointers are recomputed for every row: no stale cursors */
        movq    %rdi, %rsi
        imulq   %r14, %rsi
        leaq    (%r13,%rsi,8), %rsi         /* x  = &A[i][0]   */

        movq    %rdi, %rax
        imulq   %rbx, %rax
        leaq    (%r12,%rax,8), %rdi
        movq    16(%rsp), %rcx
        leaq    (%rdi,%rcx,8), %rdi         /* cp = &C[i][j0]  */

        movq    16(%rsp), %rax
        imulq   %r14, %rax
        leaq    (%r13,%rax,8), %r10         /* yp = &A[j0][0]  */

.Ldot:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4         /* scalar tail accumulator */

        movq    %rsi, %rax                  /* x cursor */
        movq    %r10, %rdx                  /* y cursor */

        movq    %r14, %rcx
        shrq    $4, %rcx
        jz      .Lt8
.L16:
        vmovupd (%rax), %ymm5
        vmulpd  (%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm5
        vmulpd  32(%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd 64(%rax), %ymm5
        vmulpd  64(%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 96(%rax), %ymm5
        vmulpd  96(%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $128, %rax
        addq    $128, %rdx
        decq    %rcx
        jnz     .L16
.Lt8:
        testb   $8, %r14b
        jz      .Lt4
        vmovupd (%rax), %ymm5
        vmulpd  (%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm5
        vmulpd  32(%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %rdx
.Lt4:
        testb   $4, %r14b
        jz      .Lt1
        vmovupd (%rax), %ymm5
        vmulpd  (%rdx), %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rdx
.Lt1:
        movq    %r14, %rcx
        andq    $3, %rcx
        jz      .Lsum
.Ls1:
        vmovsd  (%rax), %xmm5
        vmulsd  (%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ls1
.Lsum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0         /* low lane = full sum */
        vaddsd  %xmm4, %xmm0, %xmm0         /* + scalar tail (added last) */

        /* C[i][j] = alpha * s + beta * C[i][j] */
        vmulsd  %xmm13, %xmm0, %xmm0
        vmovsd  (%rdi), %xmm9
        vmulsd  %xmm12, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        addq    $8, %rdi                    /* next column of C */
        addq    %r15, %r10                  /* next row of A    */
        decq    %r8
        jnz     .Ldot

        incq    32(%rsp)
        jmp     .Li

.Lnext_j0:
        movq    16(%rsp), %rax
        addq    %rbp, %rax
        movq    %rax, 16(%rsp)
        jmp     .Lj0

.Lnext_i0:
        movq    0(%rsp), %rax
        addq    %rbp, %rax
        movq    %rax, 0(%rsp)
        jmp     .Li0

.Ldone:
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   syrk, .-syrk

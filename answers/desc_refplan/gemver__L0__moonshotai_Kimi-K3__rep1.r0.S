/* gemver: A += u1*v1^T + u2*v2^T; x += beta*A^T*y; x += z; w += alpha*A*x
 *
 * System V AMD64:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   xmm0 = alpha, xmm1 = beta
 *   stack on entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
 *
 * After pushing rbx, r12-r15 (40 bytes):
 *   48(%rsp)=w -> r10, 56(%rsp)=x -> r11, 64(%rsp)=y -> rbx, 72(%rsp)=z -> r12
 *   r13 = current row pointer of A, r14 = row index, rax = column index,
 *   r15 = n & -4 (vector loop bound)
 */
    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10          /* w  */
    movq    56(%rsp), %r11          /* x  */
    movq    64(%rsp), %rbx          /* y  */
    movq    72(%rsp), %r12          /* z  */
    movq    %rdi, %r15
    andq    $-4, %r15               /* r15 = n & -4 */

/* ---------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.Ls1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm3   /* u1[i] */
    vbroadcastsd (%r8,%r14,8),  %ymm4   /* u2[i] */
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .Ls1_tail
.Ls1_vec:
    vmovupd (%r13,%rax,8), %ymm5        /* A[i][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm6        /* v1[j..j+3] */
    vmulpd  %ymm3, %ymm6, %ymm6         /* u1[i]*v1[j] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd (%r9,%rax,8), %ymm7         /* v2[j..j+3] */
    vmulpd  %ymm4, %ymm7, %ymm7         /* u2[i]*v2[j] */
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Ls1_vec
.Ls1_tail:
    cmpq    %rdi, %rax
    jae     .Ls1_next
    vmovsd  (%r13,%rax,8), %xmm5
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  (%r9,%rax,8), %xmm4, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Ls1_tail
.Ls1_next:
    leaq    (%r13,%rdi,8), %r13         /* next row of A */
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Ls1_row

/* ---------- Step 2: x[c] += beta * A[r][c] * y[r] (row-wise => A^T*y) --- */
    vbroadcastsd %xmm1, %ymm2           /* beta */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.Ls2_row:
    vbroadcastsd (%rbx,%r14,8), %ymm3   /* y[r] */
    vmulpd  %ymm2, %ymm3, %ymm3         /* t = beta*y[r], broadcast */
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .Ls2_tail
.Ls2_vec:
    vmovupd (%r11,%rax,8), %ymm5        /* x[c..c+3] */
    vmulpd  (%r13,%rax,8), %ymm3, %ymm6 /* t*A[r][c] */
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Ls2_vec
.Ls2_tail:
    cmpq    %rdi, %rax
    jae     .Ls2_next
    vmovsd  (%r11,%rax,8), %xmm5
    vmulsd  (%r13,%rax,8), %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls2_tail
.Ls2_next:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Ls2_row

/* ---------- Step 3: x[c] += z[c] ---------- */
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .Ls3_tail
.Ls3_vec:
    vmovupd (%r11,%rax,8), %ymm5
    vaddpd  (%r12,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Ls3_vec
.Ls3_tail:
    cmpq    %rdi, %rax
    jae     .Ls4_init
    vmovsd  (%r11,%rax,8), %xmm5
    vaddsd  (%r12,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls3_tail

/* ---------- Step 4: w[i] += alpha * (A[i][:] . x[:]) ---------- */
.Ls4_init:
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.Ls4_row:
    vxorpd  %ymm5, %ymm5, %ymm5         /* 4-lane dot accumulator */
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .Ls4_reduce
.Ls4_vec:
    vmovupd (%r13,%rax,8), %ymm6        /* A[i][j..j+3] */
    vmulpd  (%r11,%rax,8), %ymm6, %ymm6 /* * x[j..j+3] */
    vaddpd  %ymm6, %ymm5, %ymm5
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Ls4_vec
.Ls4_reduce:
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5         /* xmm5 = partial dot product */
.Ls4_tail:
    cmpq    %rdi, %rax
    jae     .Ls4_store
    vmovsd  (%r13,%rax,8), %xmm6
    vmulsd  (%r11,%rax,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rax
    jmp     .Ls4_tail
.Ls4_store:
    vmovsd  (%r10,%r14,8), %xmm6
    vmulsd  %xmm5, %xmm0, %xmm7         /* alpha * dot */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r14,8)
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Ls4_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits

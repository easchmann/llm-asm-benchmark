    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack: w, x, y, z
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r10          # w
    movq    64(%rsp), %r11          # x
    movq    72(%rsp), %r12          # y
    movq    80(%rsp), %r13          # z

    leaq    (,%rdi,8), %rbp         # row stride in bytes
    movq    %rdi, %r15
    andq    $-4, %r15               # n rounded down to multiple of 4

    # ---------------- Step 1: A += u1 v1^T + u2 v2^T ----------------
    movq    %rsi, %rax
    xorl    %ebx, %ebx
.L1_i:
    vbroadcastsd (%rdx,%rbx,8), %ymm2
    vbroadcastsd (%r8,%rbx,8), %ymm3
    xorl    %r14d, %r14d
    cmpq    %r15, %r14
    jge     .L1_tail
.L1_vec:
    vmulpd  (%rcx,%r14,8), %ymm2, %ymm4
    vaddpd  (%rax,%r14,8), %ymm4, %ymm4
    vmulpd  (%r9,%r14,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r14,8)
    addq    $4, %r14
    cmpq    %r15, %r14
    jl      .L1_vec
.L1_tail:
    cmpq    %rdi, %r14
    jge     .L1_next
.L1_sc:
    vmulsd  (%rcx,%r14,8), %xmm2, %xmm4
    vaddsd  (%rax,%r14,8), %xmm4, %xmm4
    vmulsd  (%r9,%r14,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%r14,8)
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L1_sc
.L1_next:
    addq    %rbp, %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L1_i

    # ---------------- Step 2: x += beta A^T y; x += z ----------------
    movq    %rsi, %rax
    xorl    %ebx, %ebx              # j (row)
.L2_j:
    vmulsd  (%r12,%rbx,8), %xmm1, %xmm2     # s = beta*y[j]
    vbroadcastsd %xmm2, %ymm2
    xorl    %r14d, %r14d            # i
    cmpq    %r15, %r14
    jge     .L2_tail
.L2_vec:
    vmulpd  (%rax,%r14,8), %ymm2, %ymm4
    vaddpd  (%r11,%r14,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    addq    $4, %r14
    cmpq    %r15, %r14
    jl      .L2_vec
.L2_tail:
    cmpq    %rdi, %r14
    jge     .L2_next
.L2_sc:
    vmulsd  (%rax,%r14,8), %xmm2, %xmm4
    vaddsd  (%r11,%r14,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r14,8)
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L2_sc
.L2_next:
    addq    %rbp, %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L2_j

    # x += z
    xorl    %r14d, %r14d
    cmpq    %r15, %r14
    jge     .L2z_tail
.L2z_vec:
    vmovupd (%r11,%r14,8), %ymm4
    vaddpd  (%r13,%r14,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    addq    $4, %r14
    cmpq    %r15, %r14
    jl      .L2z_vec
.L2z_tail:
    cmpq    %rdi, %r14
    jge     .L3_start
.L2z_sc:
    vmovsd  (%r11,%r14,8), %xmm4
    vaddsd  (%r13,%r14,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r14,8)
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L2z_sc

    # ---------------- Step 3: w += alpha A x ----------------
.L3_start:
    movq    %rsi, %rax
    xorl    %ebx, %ebx
.L3_i:
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %r14d, %r14d
    cmpq    %r15, %r14
    jge     .L3_red
.L3_vec:
    vmovupd (%r11,%r14,8), %ymm5
    vmulpd  (%rax,%r14,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %r14
    cmpq    %r15, %r14
    jl      .L3_vec
.L3_red:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    cmpq    %rdi, %r14
    jge     .L3_store
.L3_sc:
    vmovsd  (%r11,%r14,8), %xmm5
    vmulsd  (%rax,%r14,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L3_sc
.L3_store:
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rbx,8)
    addq    %rbp, %rax
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L3_i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits

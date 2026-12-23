    .text
    .globl gemver
    .type gemver, @function
# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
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

    movq    %rdi, %rbp
    andq    $-4, %rbp               # n4 = n & ~3
    leaq    (,%rdi,8), %rax         # row stride in bytes

    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta

    # ---------- Step 1: A += u1*v1^T + u2*v2^T ----------
    movq    %rsi, %rbx              # row pointer
    xorq    %r14, %r14              # i
.Ls1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2
    vbroadcastsd (%r8,%r14,8), %ymm3
    xorq    %r15, %r15              # j
.Ls1_vec:
    cmpq    %rbp, %r15
    jge     .Ls1_tail
    vmovupd (%rbx,%r15,8), %ymm4
    vmulpd  (%rcx,%r15,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  (%r9,%r15,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%r15,8)
    addq    $4, %r15
    jmp     .Ls1_vec
.Ls1_tail:
    cmpq    %rdi, %r15
    jge     .Ls1_next
    vmovsd  (%rbx,%r15,8), %xmm4
    vmulsd  (%rcx,%r15,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r9,%r15,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%r15,8)
    incq    %r15
    jmp     .Ls1_tail
.Ls1_next:
    addq    %rax, %rbx
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Ls1_row

    # ---------- Step 2: x += beta * A^T y ----------
    xorq    %r14, %r14              # i (column)
.Ls2_vcol:
    cmpq    %rbp, %r14
    jge     .Ls2_scol
    vxorpd  %ymm4, %ymm4, %ymm4
    leaq    (%rsi,%r14,8), %rbx
    xorq    %r15, %r15              # j (row)
.Ls2_vj:
    vbroadcastsd (%r12,%r15,8), %ymm5
    vmulpd  (%rbx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    %rax, %rbx
    incq    %r15
    cmpq    %rdi, %r15
    jl      .Ls2_vj
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%r11,%r14,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r14,8)
    addq    $4, %r14
    jmp     .Ls2_vcol
.Ls2_scol:
    cmpq    %rdi, %r14
    jge     .Ls3
    vxorpd  %xmm4, %xmm4, %xmm4
    leaq    (%rsi,%r14,8), %rbx
    xorq    %r15, %r15
.Ls2_sj:
    vmovsd  (%r12,%r15,8), %xmm5
    vmulsd  (%rbx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    %rax, %rbx
    incq    %r15
    cmpq    %rdi, %r15
    jl      .Ls2_sj
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  (%r11,%r14,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r14,8)
    incq    %r14
    jmp     .Ls2_scol

    # ---------- Step 3: x += z ----------
.Ls3:
    xorq    %r14, %r14
.Ls3_loop:
    vmovsd  (%r11,%r14,8), %xmm4
    vaddsd  (%r13,%r14,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r14,8)
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Ls3_loop

    # ---------- Step 4: w += alpha * A x ----------
    movq    %rsi, %rbx
    xorq    %r14, %r14
.Ls4_row:
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %r15, %r15
.Ls4_vec:
    cmpq    %rbp, %r15
    jge     .Ls4_red
    vmovupd (%rbx,%r15,8), %ymm5
    vmulpd  (%r11,%r15,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %r15
    jmp     .Ls4_vec
.Ls4_red:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
.Ls4_tail:
    cmpq    %rdi, %r15
    jge     .Ls4_fin
    vmovsd  (%rbx,%r15,8), %xmm5
    vmulsd  (%r11,%r15,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %r15
    jmp     .Ls4_tail
.Ls4_fin:
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  (%r10,%r14,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r14,8)
    addq    %rax, %rbx
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Ls4_row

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

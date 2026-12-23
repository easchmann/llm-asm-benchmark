    .text
    .globl mm2
    .type mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack (after 6 pushes): 56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r13          # B
    movq    64(%rsp), %r14          # C
    movq    72(%rsp), %r15          # D

    vbroadcastsd %xmm1, %ymm1       # beta broadcast (low lane still beta)

    # ---------------- Phase 1: tmp = alpha*A*B ----------------
    xorq    %r10, %r10              # i
    movq    %r8, %r11               # tmp row
    movq    %r9, %r12               # A row
    leaq    (,%rsi,8), %r9          # nj*8
.Lp1_i:
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax
.Lp1_z4:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    ja      .Lp1_z1
    vmovupd %ymm3, (%r11,%rax,8)
    movq    %rbx, %rax
    jmp     .Lp1_z4
.Lp1_z1:
    cmpq    %rsi, %rax
    jae     .Lp1_zdone
    vmovsd  %xmm3, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp1_z1
.Lp1_zdone:
    xorq    %rbp, %rbp              # k
    movq    %r13, %rbx              # B row
.Lp1_k:
    vmulsd  (%r12,%rbp,8), %xmm0, %xmm4   # alpha*A[i,k]
    vbroadcastsd %xmm4, %ymm4
    xorq    %rax, %rax              # j
.Lp1_j4:
    leaq    4(%rax), %r8
    cmpq    %rsi, %r8
    ja      .Lp1_j1
    vmulpd  (%rbx,%rax,8), %ymm4, %ymm5
    vaddpd  (%r11,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    movq    %r8, %rax
    jmp     .Lp1_j4
.Lp1_j1:
    cmpq    %rsi, %rax
    jae     .Lp1_jdone
    vmulsd  (%rbx,%rax,8), %xmm4, %xmm5
    vaddsd  (%r11,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Lp1_j1
.Lp1_jdone:
    addq    %r9, %rbx
    incq    %rbp
    cmpq    %rdx, %rbp
    jb      .Lp1_k

    addq    %r9, %r11               # next tmp row
    leaq    (%r12,%rdx,8), %r12     # next A row
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lp1_i

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    # tmp base = r11 - ni*nj*8; recompute: r11 -= ni * (nj*8)
    movq    %rdi, %rax
    imulq   %r9, %rax
    subq    %rax, %r11              # r11 = tmp base
    movq    %r15, %r12              # D row
    leaq    (,%rcx,8), %r9          # nl*8
    xorq    %r10, %r10              # i
.Lp2_i:
    xorq    %rax, %rax
.Lp2_b4:
    leaq    4(%rax), %rbx
    cmpq    %rcx, %rbx
    ja      .Lp2_b1
    vmulpd  (%r12,%rax,8), %ymm1, %ymm5
    vmovupd %ymm5, (%r12,%rax,8)
    movq    %rbx, %rax
    jmp     .Lp2_b4
.Lp2_b1:
    cmpq    %rcx, %rax
    jae     .Lp2_bdone
    vmulsd  (%r12,%rax,8), %xmm1, %xmm5
    vmovsd  %xmm5, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp2_b1
.Lp2_bdone:
    xorq    %rbp, %rbp              # k
    movq    %r14, %rbx              # C row
.Lp2_k:
    vbroadcastsd (%r11,%rbp,8), %ymm4  # tmp[i,k]
    xorq    %rax, %rax
.Lp2_j4:
    leaq    4(%rax), %rdx
    cmpq    %rcx, %rdx
    ja      .Lp2_j1
    vmulpd  (%rbx,%rax,8), %ymm4, %ymm5
    vaddpd  (%r12,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r12,%rax,8)
    movq    %rdx, %rax
    jmp     .Lp2_j4
.Lp2_j1:
    cmpq    %rcx, %rax
    jae     .Lp2_jdone
    vmulsd  (%rbx,%rax,8), %xmm4, %xmm5
    vaddsd  (%r12,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp2_j1
.Lp2_jdone:
    addq    %r9, %rbx
    incq    %rbp
    cmpq    %rsi, %rbp
    jb      .Lp2_k

    leaq    (%r11,%rsi,8), %r11     # next tmp row
    addq    %r9, %r12               # next D row
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lp2_i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

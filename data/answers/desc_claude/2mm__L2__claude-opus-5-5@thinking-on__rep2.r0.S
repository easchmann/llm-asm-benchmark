    .text
    .globl  mm2
    .type   mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    vbroadcastsd %xmm1, %ymm15      # beta broadcast

    # ---------- Phase 1: tmp = alpha * A * B ----------
    movq    %rsi, %rbx
    andq    $-4, %rbx               # nj & ~3
    xorq    %r12, %r12              # i
.L1i:
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r15      # tmp row i
    # zero tmp row
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %r14, %r14
    cmpq    %rbx, %r14
    jae     .L1zt
.L1zv:
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    cmpq    %rbx, %r14
    jb      .L1zv
.L1zt:
    cmpq    %rsi, %r14
    jae     .L1zd
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .L1zt
.L1zd:
    movq    %r12, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %rbp      # A row i
    xorq    %r13, %r13              # k
.L1k:
    vmulsd  (%rbp,%r13,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    movq    %r13, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %rax     # B row k
    xorq    %r14, %r14
    cmpq    %rbx, %r14
    jae     .L1t
.L1v:
    vmulpd  (%rax,%r14,8), %ymm2, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    cmpq    %rbx, %r14
    jb      .L1v
.L1t:
    cmpq    %rsi, %r14
    jae     .L1kd
    vmulsd  (%rax,%r14,8), %xmm2, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .L1t
.L1kd:
    incq    %r13
    cmpq    %rdx, %r13
    jb      .L1k
    incq    %r12
    cmpq    %rdi, %r12
    jb      .L1i

    # ---------- Phase 2: D = beta*D + tmp * C ----------
    movq    72(%rsp), %r10          # D
    movq    %rcx, %rbx
    andq    $-4, %rbx               # nl & ~3
    xorq    %r12, %r12              # i
.L2i:
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%r10,%rax,8), %r15     # D row i
    # scale by beta
    xorq    %r14, %r14
    cmpq    %rbx, %r14
    jae     .L2st
.L2sv:
    vmulpd  (%r15,%r14,8), %ymm15, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    cmpq    %rbx, %r14
    jb      .L2sv
.L2st:
    cmpq    %rcx, %r14
    jae     .L2sd
    vmulsd  (%r15,%r14,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .L2st
.L2sd:
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %rbp      # tmp row i
    xorq    %r13, %r13              # k over nj
.L2k:
    vbroadcastsd (%rbp,%r13,8), %ymm2
    movq    %r13, %rax
    imulq   %rcx, %rax
    leaq    (%r11,%rax,8), %rax     # C row k
    xorq    %r14, %r14
    cmpq    %rbx, %r14
    jae     .L2t
.L2v:
    vmulpd  (%rax,%r14,8), %ymm2, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    cmpq    %rbx, %r14
    jb      .L2v
.L2t:
    cmpq    %rcx, %r14
    jae     .L2kd
    vmulsd  (%rax,%r14,8), %xmm2, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .L2t
.L2kd:
    incq    %r13
    cmpq    %rsi, %r13
    jb      .L2k
    incq    %r12
    cmpq    %rdi, %r12
    jb      .L2i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

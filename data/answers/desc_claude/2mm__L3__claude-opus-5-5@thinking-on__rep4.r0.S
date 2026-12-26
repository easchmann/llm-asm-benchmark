    .text
    .globl  mm2
    .type   mm2, @function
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
    movq    72(%rsp), %rbx          # D
    subq    $16, %rsp
    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, (%rsp)            # nj & ~3
    movq    %rcx, %rax
    andq    $-4, %rax
    movq    %rax, 8(%rsp)           # nl & ~3

    vbroadcastsd %xmm1, %ymm1       # beta in all lanes (low lane = beta)

# ---------------- Phase 1: tmp = alpha*A*B ----------------
    xorq    %r12, %r12              # i
.Li1:
    movq    %r12, %r15
    imulq   %rsi, %r15
    leaq    (%r8,%r15,8), %r15      # tmp row
    movq    %r12, %rbp
    imulq   %rdx, %rbp
    leaq    (%r9,%rbp,8), %rbp      # A row

    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %r14, %r14
.Lz4:
    cmpq    (%rsp), %r14
    jae     .Lz1
    vmovupd %ymm5, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .Lz4
.Lz1:
    cmpq    %rsi, %r14
    jae     .Lzd
    vmovsd  %xmm5, (%r15,%r14,8)
    incq    %r14
    jmp     .Lz1
.Lzd:
    xorq    %r13, %r13              # k
.Lk1:
    vmovsd  (%rbp,%r13,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2     # alpha*A[i][k]
    vbroadcastsd %xmm2, %ymm2
    movq    %r13, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %rax     # B row k
    xorq    %r14, %r14
.Lj1v:
    cmpq    (%rsp), %r14
    jae     .Lj1s
    vmulpd  (%rax,%r14,8), %ymm2, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .Lj1v
.Lj1s:
    cmpq    %rsi, %r14
    jae     .Lj1d
    vmulsd  (%rax,%r14,8), %xmm2, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Lj1s
.Lj1d:
    incq    %r13
    cmpq    %rdx, %r13
    jb      .Lk1
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Li1

# ---------------- Phase 2: D = beta*D + tmp*C ----------------
    xorq    %r12, %r12              # i
.Li2:
    movq    %r12, %r15
    imulq   %rcx, %r15
    leaq    (%rbx,%r15,8), %r15     # D row
    movq    %r12, %rbp
    imulq   %rsi, %rbp
    leaq    (%r8,%rbp,8), %rbp      # tmp row

    xorq    %r14, %r14
.Ls4:
    cmpq    8(%rsp), %r14
    jae     .Ls1
    vmulpd  (%r15,%r14,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .Ls4
.Ls1:
    cmpq    %rcx, %r14
    jae     .Lsd
    vmulsd  (%r15,%r14,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Ls1
.Lsd:
    xorq    %r13, %r13              # k
.Lk2:
    vbroadcastsd (%rbp,%r13,8), %ymm2
    movq    %r13, %rax
    imulq   %rcx, %rax
    leaq    (%r11,%rax,8), %rax     # C row k
    xorq    %r14, %r14
.Lj2v:
    cmpq    8(%rsp), %r14
    jae     .Lj2s
    vmulpd  (%rax,%r14,8), %ymm2, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .Lj2v
.Lj2s:
    cmpq    %rcx, %r14
    jae     .Lj2d
    vmulsd  (%rax,%r14,8), %xmm2, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Lj2s
.Lj2d:
    incq    %r13
    cmpq    %rsi, %r13
    jb      .Lk2
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Li2

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

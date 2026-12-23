# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D

    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %rbx          # B
    movq    64(%rsp), %r14          # C
    movq    72(%rsp), %r15          # D
    movq    %r8, %rbp               # tmp base

    # ---------------- Phase 1: tmp = alpha*A*B ----------------
    movq    %rsi, %r13
    andq    $-4, %r13               # nj rounded down to multiple of 4
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %r10, %r10              # i
.Li1:
    # zero tmp row
    xorq    %rax, %rax
.Lz1v:
    cmpq    %r13, %rax
    jae     .Lz1s
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz1v
.Lz1s:
    cmpq    %rsi, %rax
    jae     .Lz1d
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    jmp     .Lz1s
.Lz1d:
    xorq    %r11, %r11              # k
    movq    %rbx, %r12              # B row pointer
.Lk1:
    vmulsd  (%r9,%r11,8), %xmm0, %xmm2   # alpha*A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xorq    %rax, %rax
.Lj1v:
    cmpq    %r13, %rax
    jae     .Lj1s
    vmulpd  (%r12,%rax,8), %ymm2, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj1v
.Lj1s:
    cmpq    %rsi, %rax
    jae     .Lj1d
    vmulsd  (%r12,%rax,8), %xmm2, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    incq    %rax
    jmp     .Lj1s
.Lj1d:
    leaq    (%r12,%rsi,8), %r12
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lk1

    leaq    (%r8,%rsi,8), %r8
    leaq    (%r9,%rdx,8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Li1

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    movq    %rbp, %r8               # tmp row pointer
    movq    %rcx, %r13
    andq    $-4, %r13               # nl rounded down to multiple of 4
    vbroadcastsd %xmm1, %ymm5       # beta
    xorq    %r10, %r10              # i
.Li2:
    # D row *= beta
    xorq    %rax, %rax
.Lb2v:
    cmpq    %r13, %rax
    jae     .Lb2s
    vmulpd  (%r15,%rax,8), %ymm5, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lb2v
.Lb2s:
    cmpq    %rcx, %rax
    jae     .Lb2d
    vmulsd  (%r15,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)
    incq    %rax
    jmp     .Lb2s
.Lb2d:
    xorq    %r11, %r11              # k
    movq    %r14, %r12              # C row pointer
.Lk2:
    vbroadcastsd (%r8,%r11,8), %ymm2     # tmp[i][k]
    xorq    %rax, %rax
.Lj2v:
    cmpq    %r13, %rax
    jae     .Lj2s
    vmulpd  (%r12,%rax,8), %ymm2, %ymm4
    vaddpd  (%r15,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lj2v
.Lj2s:
    cmpq    %rcx, %rax
    jae     .Lj2d
    vmulsd  (%r12,%rax,8), %xmm2, %xmm4
    vaddsd  (%r15,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)
    incq    %rax
    jmp     .Lj2s
.Lj2d:
    leaq    (%r12,%rcx,8), %r12
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lk2

    leaq    (%r8,%rsi,8), %r8
    leaq    (%r15,%rcx,8), %r15
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Li2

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

    .text
    .globl mm2
    .type mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: 8(%rsp)=B 16(%rsp)=C 24(%rsp)=D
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

    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta

    # ---------------- Phase 1: tmp = alpha*A*B ----------------
    xorq    %r12, %r12              # i
.Li1:
    cmpq    %rdi, %r12
    jge     .Lphase2
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r15      # tmp row i

    # zero tmp row
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %r14, %r14
.Lz_v:
    leaq    4(%r14), %rax
    cmpq    %rsi, %rax
    jg      .Lz_s
    vmovupd %ymm4, (%r15,%r14,8)
    movq    %rax, %r14
    jmp     .Lz_v
.Lz_s:
    cmpq    %rsi, %r14
    jge     .Lz_e
    vmovsd  %xmm4, (%r15,%r14,8)
    incq    %r14
    jmp     .Lz_s
.Lz_e:

    xorq    %r13, %r13              # k
.Lk1:
    cmpq    %rdx, %r13
    jge     .Lk1e
    movq    %r12, %rax
    imulq   %rdx, %rax
    addq    %r13, %rax
    vmulsd  (%r9,%rax,8), %xmm0, %xmm2   # alpha*A[i][k]
    vbroadcastsd %xmm2, %ymm2
    movq    %r13, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %rbp     # B row k
    xorq    %r14, %r14              # j
.Lj1v:
    leaq    4(%r14), %rax
    cmpq    %rsi, %rax
    jg      .Lj1s
    vmovupd (%rbp,%r14,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    movq    %rax, %r14
    jmp     .Lj1v
.Lj1s:
    cmpq    %rsi, %r14
    jge     .Lj1e
    vmovsd  (%rbp,%r14,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Lj1s
.Lj1e:
    incq    %r13
    jmp     .Lk1
.Lk1e:
    incq    %r12
    jmp     .Li1

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
.Lphase2:
    xorq    %r12, %r12              # i
.Li2:
    cmpq    %rdi, %r12
    jge     .Ldone
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%rbx,%rax,8), %r15     # D row i

    # scale D row by beta
    xorq    %r14, %r14
.Ls_v:
    leaq    4(%r14), %rax
    cmpq    %rcx, %rax
    jg      .Ls_s
    vmovupd (%r15,%r14,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    movq    %rax, %r14
    jmp     .Ls_v
.Ls_s:
    cmpq    %rcx, %r14
    jge     .Ls_e
    vmovsd  (%r15,%r14,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Ls_s
.Ls_e:

    xorq    %r13, %r13              # j
.Lj2:
    cmpq    %rsi, %r13
    jge     .Lj2e
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    vbroadcastsd (%r8,%rax,8), %ymm2     # tmp[i][j]
    movq    %r13, %rax
    imulq   %rcx, %rax
    leaq    (%r11,%rax,8), %rbp     # C row j
    xorq    %r14, %r14              # l
.Ll2v:
    leaq    4(%r14), %rax
    cmpq    %rcx, %rax
    jg      .Ll2s
    vmovupd (%rbp,%r14,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r15,%r14,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r14,8)
    movq    %rax, %r14
    jmp     .Ll2v
.Ll2s:
    cmpq    %rcx, %r14
    jge     .Ll2e
    vmovsd  (%rbp,%r14,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r15,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r14,8)
    incq    %r14
    jmp     .Ll2s
.Ll2e:
    incq    %r13
    jmp     .Lj2
.Lj2e:
    incq    %r12
    jmp     .Li2

.Ldone:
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

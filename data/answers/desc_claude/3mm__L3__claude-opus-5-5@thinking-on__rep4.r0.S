    .text
    .globl mm3
    .type mm3, @function
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
# rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# stack at entry: 8=A 16=B 24=F 32=C 40=D 48=G
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $144, %rsp
    # after 6 pushes + 144: A=200 B=208 F=216 C=224 D=232 G=240

    # Phase 0: E = A*B  (M=ni, N=nj, K=nk)
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    200(%rsp), %rax
    movq    %rax, 24(%rsp)
    movq    208(%rsp), %rax
    movq    %rax, 32(%rsp)
    movq    %r9, 40(%rsp)

    # Phase 1: F = C*D  (M=nj, N=nl, K=nm)
    movq    %rsi, 48(%rsp)
    movq    %rcx, 56(%rsp)
    movq    %r8, 64(%rsp)
    movq    224(%rsp), %rax
    movq    %rax, 72(%rsp)
    movq    232(%rsp), %rax
    movq    %rax, 80(%rsp)
    movq    216(%rsp), %rax
    movq    %rax, 88(%rsp)

    # Phase 2: G = E*F  (M=ni, N=nl, K=nj)
    movq    %rdi, 96(%rsp)
    movq    %rcx, 104(%rsp)
    movq    %rsi, 112(%rsp)
    movq    %r9, 120(%rsp)
    movq    216(%rsp), %rax
    movq    %rax, 128(%rsp)
    movq    240(%rsp), %rax
    movq    %rax, 136(%rsp)

    movq    %rsp, %rbp

.Lphase:
    movq    0(%rbp), %r8        # M
    movq    8(%rbp), %r9        # N
    movq    16(%rbp), %r10      # K
    movq    24(%rbp), %r11      # X (M x K)
    movq    32(%rbp), %r12      # Y (K x N)
    movq    40(%rbp), %r13      # Z (M x N)

    movq    %r9, %rdi
    andq    $-4, %rdi           # N rounded down to multiple of 4

    movq    %r11, %r14          # X row ptr
    movq    %r13, %r15          # Z row ptr
    xorl    %ebx, %ebx          # i

.Li:
    # zero Z row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz4:
    cmpq    %rdi, %rax
    jae     .Lzt
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lzt:
    cmpq    %r9, %rax
    jae     .Lzdone
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzt
.Lzdone:

    xorl    %ecx, %ecx          # k
    movq    %r12, %rdx          # Y row ptr
.Lk:
    vbroadcastsd (%r14,%rcx,8), %ymm1
    xorl    %eax, %eax          # j
.Lj4:
    cmpq    %rdi, %rax
    jae     .Ljt
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm2
    vaddpd  (%r15,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Ljt:
    cmpq    %r9, %rax
    jae     .Lkn
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm2
    vaddsd  (%r15,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%rax,8)
    incq    %rax
    jmp     .Ljt
.Lkn:
    leaq    (%rdx,%r9,8), %rdx
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lk

    leaq    (%r14,%r10,8), %r14
    leaq    (%r15,%r9,8), %r15
    incq    %rbx
    cmpq    %r8, %rbx
    jb      .Li

    addq    $48, %rbp
    leaq    144(%rsp), %rax
    cmpq    %rax, %rbp
    jb      .Lphase

    vzeroupper
    addq    $144, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits

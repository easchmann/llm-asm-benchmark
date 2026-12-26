    .text
    .globl axpy
    .type axpy, @function

# void axpy(long n, double a, const double *x, double *y)
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      # ymm15 = {a,a,a,a}

    xorq    %rax, %rax              # i = 0

    movq    %rdi, %rcx
    andq    $-16, %rcx               # count of elements in 16-wide blocks
    jz      .Lblk4_setup

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm1
    vmovupd 64(%rsi,%rax,8), %ymm2
    vmovupd 96(%rsi,%rax,8), %ymm3

    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5
    vmovupd 64(%rdx,%rax,8), %ymm6
    vmovupd 96(%rdx,%rax,8), %ymm7

    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd %ymm0, (%rdx,%rax,8)
    vmovupd %ymm1, 32(%rdx,%rax,8)
    vmovupd %ymm2, 64(%rdx,%rax,8)
    vmovupd %ymm3, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lblk4_setup:
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lblk1_setup

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lblk1_setup:
    cmpq    %rdi, %rax
    jae     .Lcleanup_done

.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lcleanup_done:
    vzeroupper
.Ldone:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits

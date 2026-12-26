    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    movq    %rsi, %r8           # row pointer = L
    xorq    %r9, %r9            # i = 0
    movq    %rdi, %r10
    shlq    $3, %r10            # row stride in bytes = n*8

.Lrow_loop:
    leaq    1(%r9), %r11        # len = i+1  (number of elements to process)
    xorq    %rax, %rax          # j = 0

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %r11, %rbx
    andq    $-16, %rbx          # count rounded down to multiple of 16
    jz      .Ltail4_setup

.Lloop16:
    vmovupd 0(%r8,%rax,8),   %ymm4
    vmovupd 32(%r8,%rax,8),  %ymm5
    vmovupd 64(%r8,%rax,8),  %ymm6
    vmovupd 96(%r8,%rax,8),  %ymm7
    vmulpd  0(%rdx,%rax,8),  %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rbx, %rax
    jb      .Lloop16

.Ltail4_setup:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %r11, %rbx
    andq    $-4, %rbx           # count rounded down to multiple of 4
    cmpq    %rbx, %rax
    jae     .Lhoriz

.Lloop4:
    vmovupd 0(%r8,%rax,8), %ymm4
    vmulpd  0(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lloop4

.Lhoriz:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar remainder
    cmpq    %r11, %rax
    jae     .Lstore

.Lloop1:
    vmovsd  0(%r8,%rax,8), %xmm4
    vmulsd  0(%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r11, %rax
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    %r10, %r8           # advance row pointer
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits

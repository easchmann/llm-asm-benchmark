    .text
    .globl trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12

    movq    %rsi, %r8           # row pointer = L
    xorq    %r9, %r9            # i = 0
    movq    %rdi, %r10
    shlq    $3, %r10            # row stride in bytes = n*8

.Lrow_loop:
    leaq    1(%r9), %r11        # k = i+1 elements in this row
    xorq    %rax, %rax          # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    movq    %r11, %rbx
    andq    $-8, %rbx
    testq   %rbx, %rbx
    je      .Ltail4

.Lloop8:
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd 32(%r8,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %rbx, %rax
    jb      .Lloop8

.Ltail4:
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %r11, %r12
    subq    %rax, %r12
    cmpq    $4, %r12
    jb      .Lhsum
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax

.Lhsum:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm0

    cmpq    %r11, %rax
    jae     .Lstore

.Lloop1:
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%rdx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rax
    cmpq    %r11, %rax
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    %r10, %r8
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow_loop

    vzeroupper
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits

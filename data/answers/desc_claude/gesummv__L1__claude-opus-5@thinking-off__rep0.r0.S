    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = B
# rcx = tmp
# r8  = x
# r9  = y

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm14      # not needed as vector, but keep scalars safe
    vmovapd %xmm0, %xmm12           # alpha (scalar)
    vmovapd %xmm1, %xmm13           # beta  (scalar)

    movq    %rdi, %r10              # n
    movq    %rsi, %r11              # A row pointer
    movq    %rdx, %rbx              # B row pointer
    xorq    %r12, %r12              # i = 0

    # byte stride of a row = n*8
    movq    %r10, %r13
    shlq    $3, %r13                # rowbytes

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # acc A (vector)
    vxorpd  %ymm1, %ymm1, %ymm1     # acc B (vector)
    xorq    %rax, %rax              # j = 0

    movq    %r10, %rbp
    andq    $-4, %rbp               # n4 = n & ~3
    testq   %rbp, %rbp
    je      .Ltail_init

.Lvec:
    vmovupd (%r8,%rax,8), %ymm2     # x[j..j+3]
    vmovupd (%r11,%rax,8), %ymm3    # A[i][j..j+3]
    vmovupd (%rbx,%rax,8), %ymm4    # B[i][j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm0
    vfmadd231pd %ymm2, %ymm4, %ymm1
    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lvec

.Ltail_init:
    # horizontal reduce ymm0 -> xmm8, ymm1 -> xmm9
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm8     # sumA

    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm9     # sumB

    cmpq    %r10, %rax
    jae     .Lrow_fin

.Ltail:
    vmovsd  (%r8,%rax,8), %xmm2
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%rbx,%rax,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm8
    vfmadd231sd %xmm2, %xmm4, %xmm9
    incq    %rax
    cmpq    %r10, %rax
    jb      .Ltail

.Lrow_fin:
    vmovsd  %xmm8, (%rcx,%r12,8)    # tmp[i] = sumA
    vmulsd  %xmm13, %xmm9, %xmm9    # beta * sumB
    vfmadd132sd %xmm12, %xmm9, %xmm8 # alpha*sumA + beta*sumB
    vmovsd  %xmm8, (%r9,%r12,8)

    addq    %r13, %r11
    addq    %r13, %rbx
    incq    %r12
    cmpq    %r10, %r12
    jb      .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits

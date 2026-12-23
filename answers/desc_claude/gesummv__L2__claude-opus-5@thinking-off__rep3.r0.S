    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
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

    # Broadcast alpha and beta into ymm registers
    vbroadcastsd %xmm0, %ymm14          # alpha (not strictly needed as vector)
    vbroadcastsd %xmm1, %ymm15          # beta
    vmovapd %xmm0, %xmm12               # alpha scalar
    vmovapd %xmm1, %xmm13               # beta scalar

    movq    %rdi, %r10                  # r10 = n
    movq    %rsi, %r11                  # r11 = A row pointer
    movq    %rdx, %rax                  # rax = B row pointer

    # byte stride of a row = n * 8
    leaq    0(,%rdi,8), %rsi            # rsi = rowbytes (A arg no longer needed)

    xorq    %rdi, %rdi                  # rdi = i

.Lrow_loop:
    # accumulate sumA in ymm0/xmm0-ish, sumB in ymm1
    vxorpd  %ymm0, %ymm0, %ymm0         # sumA vec
    vxorpd  %ymm1, %ymm1, %ymm1         # sumB vec
    vxorpd  %ymm2, %ymm2, %ymm2         # sumA vec2
    vxorpd  %ymm3, %ymm3, %ymm3         # sumB vec2

    xorq    %rcx, %rcx                  # j = 0

    # ---- main unrolled-by-8 loop ----
    movq    %r10, %rdx
    andq    $-8, %rdx                   # rdx = n & ~7
    cmpq    $0, %rdx
    je      .Ltail4_setup

.Lloop8:
    vmovupd (%r8,%rcx,8), %ymm4         # x[j..j+3]
    vmovupd 32(%r8,%rcx,8), %ymm5       # x[j+4..j+7]

    vmovupd (%r11,%rcx,8), %ymm6        # A[i][j..j+3]
    vmovupd 32(%r11,%rcx,8), %ymm7
    vmovupd (%rax,%rcx,8), %ymm8        # B[i][j..j+3]
    vmovupd 32(%rax,%rcx,8), %ymm9

    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm1
    vfmadd231pd %ymm5, %ymm9, %ymm3

    addq    $8, %rcx
    cmpq    %rdx, %rcx
    jb      .Lloop8

.Ltail4_setup:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    # ---- handle a block of 4 if available ----
    movq    %r10, %rdx
    subq    %rcx, %rdx                  # remaining
    cmpq    $4, %rdx
    jb      .Ltail1_setup

    vmovupd (%r8,%rcx,8), %ymm4
    vmovupd (%r11,%rcx,8), %ymm6
    vmovupd (%rax,%rcx,8), %ymm8
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm4, %ymm8, %ymm1
    addq    $4, %rcx

.Ltail1_setup:
    # horizontal reduce ymm0 -> xmm0, ymm1 -> xmm1
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0         # sumA scalar

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1         # sumB scalar

    # ---- scalar tail ----
    cmpq    %r10, %rcx
    jae     .Lreduce

.Lloop1:
    vmovsd  (%r8,%rcx,8), %xmm4
    vmovsd  (%r11,%rcx,8), %xmm6
    vmovsd  (%rax,%rcx,8), %xmm8
    vfmadd231sd %xmm4, %xmm6, %xmm0
    vfmadd231sd %xmm4, %xmm8, %xmm1
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Lloop1

.Lreduce:
    # y[i] = alpha*sumA + beta*sumB
    vmulsd  %xmm13, %xmm1, %xmm1        # beta * sumB
    vfmadd132sd %xmm12, %xmm1, %xmm0    # alpha*sumA + beta*sumB
    vmovsd  %xmm0, (%r9,%rdi,8)

    addq    %rsi, %r11                  # A += rowbytes
    addq    %rsi, %rax                  # B += rowbytes
    incq    %rdi
    cmpq    %r10, %rdi
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits

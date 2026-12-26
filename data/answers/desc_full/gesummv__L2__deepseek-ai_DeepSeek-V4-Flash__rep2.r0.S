    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
# rdi = n, rsi = alpha (double), rdx = beta (double),
# rcx = A, r8 = B, r9 = tmp, rsp+8 = x, rsp+16 = y

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments that need to survive loops
    movq    %rdi, %r12           # n
    movq    %rcx, %r13           # A
    movq    %r8,  %r14           # B
    movq    %r9,  %r15           # tmp

    movsd   %xmm0, -8(%rbp)     # store alpha (low 8 bytes)
    movsd   %xmm1, -16(%rbp)    # store beta

    movq    16(%rbp), %r10      # x
    movq    24(%rbp), %r11      # y

    # Broadcast alpha and beta into ymm registers for vector use
    vbroadcastsd -8(%rbp), %ymm8    # ymm8 = {alpha, alpha, alpha, alpha}
    vbroadcastsd -16(%rbp), %ymm9   # ymm9 = {beta, beta, beta, beta}

    xorl    %ebx, %ebx          # i = 0

.Louter_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # tmp[i] = 0,  y[i] = 0
    vxorps  %ymm10, %ymm10, %ymm10
    vmovupd %ymm10, (%r15,%rbx,8)   # tmp[i] = 0 (but we'll store scalar later)
    vmovupd %ymm10, (%r11,%rbx,8)   # y[i] = 0

    xorl    %eax, %eax          # j = 0
    vxorps  %ymm11, %ymm11, %ymm11  # sum_a = 0
    vxorps  %ymm12, %ymm12, %ymm12  # sum_b = 0

.Linner_loop:
    cmpq    %r12, %rax
    jge     .Linner_done

    # load A[i*n + j] and B[i*n + j], x[j]
    movq    %r12, %rcx
    imulq   %rbx, %rcx          # i*n
    addq    %rax, %rcx          # i*n + j
    shlq    $3, %rcx            # double index

    vmovupd (%r13,%rcx), %ymm1   # 4 A values
    vmovupd (%r14,%rcx), %ymm2   # 4 B values
    vmovupd (%r10,%rax,8), %ymm3 # 4 x values

    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm11, %ymm11

    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm12, %ymm12

    addq    $4, %rax            # j += 4
    jmp     .Linner_loop

.Linner_done:
    # Reduce sums (horizontal) — we do scalar loops if n%4 != 0
    # But here we only fully handle n multiple of 4 for speed.
    # For general n, we do remainders separately.

    # Handle remainder (n % 4)
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lno_rem

    # remainder loop
    movq    %r12, %rcx
    subq    %rax, %rcx          # start = n - rem
    xorl    %edx, %edx

.Lrem_loop:
    cmpq    %r12, %rcx
    jge     .Lno_rem

    movq    %r12, %rsi
    imulq   %rbx, %rsi          # i*n
    addq    %rcx, %rsi          # i*n + j
    shlq    $3, %rsi

    vmovsd  (%r13,%rsi), %xmm1
    vmovsd  (%r14,%rsi), %xmm2
    vmovsd  (%r10,%rcx,8), %xmm3

    vmulsd  %xmm1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm11, %xmm11

    vmulsd  %xmm2, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm12, %xmm12

    incq    %rcx
    jmp     .Lrem_loop

.Lno_rem:
    # Now sum_a and sum_b are horizontal in ymm11, ymm12.
    # Reduce to scalar
    vhaddpd  %ymm11, %ymm11, %ymm13
    vperm2f128 $1, %ymm13, %ymm13, %ymm14
    vaddpd   %ymm13, %ymm14, %ymm13
    vmovsd   %xmm13, %xmm0       # sum_a (scalar)

    vhaddpd  %ymm12, %ymm12, %ymm14
    vperm2f128 $1, %ymm14, %ymm14, %ymm15
    vaddpd   %ymm14, %ymm15, %ymm14
    vmovsd   %xmm14, %xmm1       # sum_b

    # tmp[i] = sum_a
    vmovsd   %xmm0, (%r15,%rbx,8)

    # y[i] = alpha*sum_a + beta*sum_b
    vmulsd   -8(%rbp), %xmm0, %xmm2
    vmulsd   -16(%rbp), %xmm1, %xmm3
    vaddsd   %xmm2, %xmm3, %xmm4
    vmovsd   %xmm4, (%r11,%rbx,8)

    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gesummv, .-gesummv

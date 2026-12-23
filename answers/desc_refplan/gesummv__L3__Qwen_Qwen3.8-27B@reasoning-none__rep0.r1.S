# x86-64 Linux, System V calling convention
# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)

    .section .text
    .globl gesummv
    .p2align 4

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Save arguments to callee-saved and other registers
    movq    %rdi, %r10        # r10 = n
    movq    %rsi, %r12        # r12 = A base
    movq    %rdx, %r13        # r13 = B base
    movq    %rcx, %r14        # r14 = tmp base
    movq    %r8,  %r15        # r15 = x base
    movq    %r9,  %r11        # r11 = y base

    # Check if n == 0
    cmpq    $0, %r10
    je      .Ldone

    # rax = n & -4 (largest multiple of 4 <= n)
    movq    %r10, %rax
    andq    $-4, %rax         # rax = vector element count

    # Outer loop: i = 0 to n-1
    xorl    %ecx, %ecx        # i = 0

.Louter:
    # Compute row offset
    movq    %r10, %r8         # r8 = n
    imulq   %rcx, %r8         # r8 = i * n
    shlq    $3, %r8           # r8 = i * n * 8 (bytes)

    leaq    (%r12, %r8), %rdi   # rdi = &A[i][0]
    leaq    (%r13, %r8), %rsi   # rsi = &B[i][0]
    leaq    (%r14, %r8), %rdx   # rdx = &tmp[i]
    leaq    (%r11, %r8), %r9    # r9 = &y[i]

    # Initialize accumulators
    vpxor   %xmm2, %xmm2, %ymm2  # ymm2 = 0 (A accumulator)
    vpxor   %xmm3, %xmm3, %ymm3  # ymm3 = 0 (B accumulator)

    # Vector inner loop: process 4 doubles at a time
    movq    %rax, %r11        # r11 = j (element index)

    cmpq    $0, %rax
    jle     .Lscalar_start    # If no vector part, skip

.Lvec_inner:
    # Load 4 doubles from A row, B row, and x
    vmovupd (%rdi, %r11, 8), %ymm4   # ymm4 = A[i][j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5   # ymm5 = B[i][j..j+3]
    vmovupd (%r15, %r11, 8), %ymm6   # ymm6 = x[j..j+3]

    # Multiply and accumulate
    vfmadd231pd %ymm6, %ymm4, %ymm2  # ymm2 += A[j..j+3] * x[j..j+3]
    vfmadd231pd %ymm6, %ymm5, %ymm3  # ymm3 += B[j..j+3] * x[j..j+3]

    addq    $4, %r11
    cmpq    %rax, %r11        # rax = n & -4 (vector element count)
    jl      .Lvec_inner

    # Reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm4    # xmm4 = [a2, a3]
    vaddpd    %xmm4, %xmm2, %xmm2    # xmm2 = [a0+a2, a1+a3]
    vextractf128 $0, %xmm2, %xmm4    # xmm4 = [a0+a2, a1+a3] (low 128)
    vshufpd   $0x1, %xmm4, %xmm4, %xmm5  # xmm5 = [a1+a3, a1+a3]
    vaddsd    %xmm5, %xmm4, %xmm4    # xmm4 = a0+a2+a1+a3

    # Reduce ymm3 to scalar
    vextractf128 $1, %ymm3, %xmm5    # xmm5 = [b2, b3]
    vaddpd    %xmm5, %xmm3, %xmm3    # xmm3 = [b0+b2, b1+b3]
    vextractf128 $0, %xmm3, %xmm6    # xmm6 = [b0+b2, b1+b3] (low 128)
    vshufpd   $0x1, %xmm6, %xmm6, %xmm5  # xmm5 = [b1+b3, b1+b3]
    vaddsd    %xmm5, %xmm6, %xmm6    # xmm6 = b0+b2+b1+b3

.Lscalar_start:
    # Scalar part: handle remaining j from rax to n-1
    movq    %rax, %r11        # r11 = starting j for scalar
    cmpq    %r10, %r11
    jge     .Lstore           # If r11 >= n, no scalar part

.Lscalar_inner:
    # Load A[i][r11], B[i][r11], x[r11]
    movsd   (%rdi, %r11, 8), %xmm7   # xmm7 = A[i][j]
    movsd   (%rsi, %r11, 8), %xmm8   # xmm8 = B[i][j]
    movsd   (%r15, %r11, 8), %xmm9   # xmm9 = x[j]

    vmulsd  %xmm7, %xmm9, %xmm9       # xmm9 = A[i][j] * x[j]
    vaddsd  %xmm9, %xmm4, %xmm4       # xmm4 += A[i][j]*x[j]

    vmulsd  %xmm8, %xmm9, %xmm9       # Wait, I need x[j] again
    # Let me reload x[j]
    movsd   (%r15, %r11, 8), %xmm9   # x[j] again
    vmulsd  %xmm8, %xmm9, %xmm9       # xmm9 = B[i][j] * x[j]
    vaddsd  %xmm9, %xmm6, %xmm6       # xmm6 += B[i][j]*x[j]

    incq    %r11
    cmpq    %r10, %r11
    jl      .Lscalar_inner

.Lstore:
    # xmm4 = ax (sum of A[i][j]*x[j])
    # xmm6 = bx (sum of B[i][j]*x[j])
    # y[i] = alpha * ax + beta * bx
    # tmp[i] = ax

    # Store tmp[i] = ax
    movsd   %xmm4, (%rdx)

    # Compute y[i] = alpha * ax + beta * bx
    vmulsd  %xmm4, %xmm0, %xmm7       # xmm7 = alpha * ax
    vmulsd  %xmm6, %xmm1, %xmm8       # xmm8 = beta * bx
    vaddsd  %xmm8, %xmm7, %xmm7       # xmm7 = alpha*ax + beta*bx
    movsd   %xmm7, (%r9)               # y[i] = xmm7

    # Next row
    incq    %rcx
    cmpq    %r10, %rcx
    jl      .Louter

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits

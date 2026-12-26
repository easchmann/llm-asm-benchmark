.text
.globl gesummv
gesummv:
    # Save base pointers on stack (32 bytes, keeps 16-byte alignment)
    subq    $32, %rsp
    movq    %rsi, (%rsp)        # A
    movq    %rdx, 8(%rsp)       # B
    movq    %r8,  16(%rsp)      # x
    movq    %r9,  24(%rsp)      # y

    # RDI = n, XMM0 = alpha, XMM1 = beta
    # Compute stride = n*8 in R11
    movq    %rdi, %r11
    salq    $3, %r11            # r11 = n * 8

    # Outer loop index i in R10
    xorq    %r10, %r10          # i = 0

outer_loop:
    # Reload base pointers for this row
    movq    (%rsp), %rsi        # A_base
    movq    8(%rsp), %rdx       # B_base
    movq    16(%rsp), %r8       # x_base
    movq    24(%rsp), %r9       # y_base

    # Compute row start address: offset = i * stride
    movq    %r10, %rax
    imulq   %r11, %rax          # rax = i * n * 8
    addq    %rax, %rsi          # &A[i][0]
    addq    %rax, %rdx          # &B[i][0]
    # r8 = &x[0], r9 = &y[0]

    # Zero vector accumulators (4 doubles each)
    vxorpd  %ymm2, %ymm2, %ymm2     # sumA_vec
    vxorpd  %ymm3, %ymm3, %ymm3     # sumB_vec
    # Zero scalar remainder accumulators
    vxorpd  %xmm4, %xmm4, %xmm4     # sumA_rem
    vxorpd  %xmm5, %xmm5, %xmm5     # sumB_rem

    # Vector loop count (n/4) and remainder (n%4)
    movq    %rdi, %rax
    shrq    $2, %rax                # rax = n / 4
    movq    %rdi, %rcx
    andq    $3, %rcx                # rcx = n % 4

    testq   %rax, %rax
    jz      remainder_loop

vector_loop:
    vmovupd (%r8), %ymm6            # load 4 x elements
    vmovupd (%rsi), %ymm7           # load 4 A elements
    vmulpd  %ymm6, %ymm7, %ymm7     # A * x
    vaddpd  %ymm7, %ymm2, %ymm2     # accumulate sumA
    vmovupd (%rdx), %ymm7           # load 4 B elements
    vmulpd  %ymm6, %ymm7, %ymm7     # B * x
    vaddpd  %ymm7, %ymm3, %ymm3     # accumulate sumB
    addq    $32, %rsi               # advance A pointer (4*8)
    addq    $32, %rdx               # advance B pointer
    addq    $32, %r8                # advance x pointer
    decq    %rax
    jnz     vector_loop

remainder_loop:
    testq   %rcx, %rcx
    jz      after_remainder

    # 1st remainder element
    vmovsd  (%r8), %xmm6
    vmovsd  (%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rdx), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jz      after_remainder

    # 2nd remainder element
    vmovsd  (%r8), %xmm6
    vmovsd  (%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rdx), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jz      after_remainder

    # 3rd remainder element
    vmovsd  (%r8), %xmm6
    vmovsd  (%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rdx), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

after_remainder:
    # Horizontal reduction of YMM2 -> XMM2 (sumA)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # sumA in low 64 bits of xmm2

    # Horizontal reduction of YMM3 -> XMM3 (sumB)
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     # sumB in low 64 bits of xmm3

    # Add remainder contributions
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm3, %xmm3

    # Scale by alpha and beta
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * sumB
    vaddsd  %xmm3, %xmm2, %xmm2     # y[i] = alpha*A*x + beta*B*x

    # Store result to y[i]
    leaq    (%r9,%r10,8), %rax
    vmovsd  %xmm2, (%rax)

    # Next row
    incq    %r10
    cmpq    %rdi, %r10
    jl      outer_loop

    # Restore stack and return
    addq    $32, %rsp
    ret

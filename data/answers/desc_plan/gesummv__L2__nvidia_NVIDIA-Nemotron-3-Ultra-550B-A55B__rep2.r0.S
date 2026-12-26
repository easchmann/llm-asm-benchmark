.text
.globl gesummv
gesummv:
    # Save base pointers on stack (32 bytes, keeps 16-byte alignment)
    sub     rsp, 32
    mov     [rsp],     rsi        # A
    mov     [rsp+8],   rdx        # B
    mov     [rsp+16],  r8         # x
    mov     [rsp+24],  r9         # y

    # RDI = n, XMM0 = alpha, XMM1 = beta
    # Compute stride = n*8 in R11
    mov     r11, rdi
    shl     r11, 3                # r11 = n * 8

    # Outer loop index i in R10
    xor     r10, r10              # i = 0

outer_loop:
    # Reload base pointers for this row
    mov     rsi, [rsp]            # A_base
    mov     rdx, [rsp+8]          # B_base
    mov     r8,  [rsp+16]         # x_base
    mov     r9,  [rsp+24]         # y_base

    # Compute row start address: offset = i * stride
    mov     rax, r10
    imul    rax, r11              # rax = i * n * 8
    add     rsi, rax              # &A[i][0]
    add     rdx, rax              # &B[i][0]
    # r8 = &x[0], r9 = &y[0]

    # Zero vector accumulators (4 doubles each)
    vxorpd  ymm2, ymm2, ymm2      # sumA_vec
    vxorpd  ymm3, ymm3, ymm3      # sumB_vec
    # Zero scalar remainder accumulators
    vxorpd  xmm4, xmm4, xmm4      # sumA_rem
    vxorpd  xmm5, xmm5, xmm5      # sumB_rem

    # Vector loop count (n/4) and remainder (n%4)
    mov     rax, rdi
    shr     rax, 2                # rax = n / 4
    mov     rcx, rdi
    and     rcx, 3                # rcx = n % 4

    test    rax, rax
    jz      remainder_loop

vector_loop:
    vmovupd ymm6, [r8]            # load 4 x elements
    vmovupd ymm7, [rsi]           # load 4 A elements
    vmulpd  ymm7, ymm7, ymm6      # A * x
    vaddpd  ymm2, ymm2, ymm7      # accumulate sumA
    vmovupd ymm7, [rdx]           # load 4 B elements
    vmulpd  ymm7, ymm7, ymm6      # B * x
    vaddpd  ymm3, ymm3, ymm7      # accumulate sumB
    add     rsi, 32               # advance A pointer (4*8)
    add     rdx, 32               # advance B pointer
    add     r8,  32               # advance x pointer
    dec     rax
    jnz     vector_loop

remainder_loop:
    test    rcx, rcx
    jz      after_remainder

    # 1st remainder element
    vmovsd  xmm6, [r8]
    vmovsd  xmm7, [rsi]
    vmulsd  xmm7, xmm7, xmm6
    vaddsd  xmm4, xmm4, xmm7
    vmovsd  xmm7, [rdx]
    vmulsd  xmm7, xmm7, xmm6
    vaddsd  xmm5, xmm5, xmm7
    add     rsi, 8
    add     rdx, 8
    add     r8,  8
    dec     rcx
    jz      after_remainder

    # 2nd remainder element
    vmovsd  xmm6, [r8]
    vmovsd  xmm7, [rsi]
    vmulsd  xmm7, xmm7, xmm6
    vaddsd  xmm4, xmm4, xmm7
    vmovsd  xmm7, [rdx]
    vmulsd  xmm7, xmm7, xmm6
    vaddsd  xmm5, xmm5, xmm7
    add     rsi, 8
    add     rdx, 8
    add     r8,  8
    dec     rcx
    jz      after_remainder

    # 3rd remainder element
    vmovsd  xmm6, [r8]
    vmovsd  xmm7, [rsi]
    vmulsd  xmm7, xmm7, xmm6
    vaddsd  xmm4, xmm4, xmm7
    vmovsd  xmm7, [rdx]
    vmulsd  xmm7, xmm7, xmm6
    vaddsd  xmm5, xmm5, xmm7

after_remainder:
    # Horizontal reduction of YMM2 -> XMM2 (sumA)
    vextractf128 xmm6, ymm2, 1
    vaddpd  xmm2, xmm2, xmm6
    vhaddpd xmm2, xmm2, xmm2      # sumA in low 64 bits of xmm2

    # Horizontal reduction of YMM3 -> XMM3 (sumB)
    vextractf128 xmm6, ymm3, 1
    vaddpd  xmm3, xmm3, xmm6
    vhaddpd xmm3, xmm3, xmm3      # sumB in low 64 bits of xmm3

    # Add remainder contributions
    vaddsd  xmm2, xmm2, xmm4
    vaddsd  xmm3, xmm3, xmm5

    # Scale by alpha and beta
    vmulsd  xmm2, xmm2, xmm0      # alpha * sumA
    vmulsd  xmm3, xmm3, xmm1      # beta * sumB
    vaddsd  xmm2, xmm2, xmm3      # y[i] = alpha*A*x + beta*B*x

    # Store result to y[i]
    lea     rax, [r9 + r10*8]
    vmovsd  [rax], xmm2

    # Next row
    inc     r10
    cmp     r10, rdi
    jl      outer_loop

    # Restore stack and return
    add     rsp, 32
    ret

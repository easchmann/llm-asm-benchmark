    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V ABI:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    movq    %r8, %rbx           # rbx = y_2
    movq    %r9, %r11           # r11 = A (base)

    # Precompute row stride: n * 8
    movq    %r12, %rax
    salq    $3, %rax            # rax = n * 8 (row stride in bytes)
    movq    %rax, %r10          # r10 = row_stride

    xorq    %rax, %rax          # i = 0 (row index)

.Lrow_loop:
    cmpq    %r12, %rax
    jge     .Lrow_done

    # Current row pointer = r11 + rax * row_stride
    # Let's use r8 as current row base... but r8 was y_2. Let me use a temp
    movq    %r11, %r8           # r8 = A base
    movq    %rax, %rcx
    imulq   %r10, %rcx          # rcx = i * row_stride
    leaq    (%r11, %rcx), %r8   # r8 = A + i*n*8 (start of row i)

    # --- Part 1: dot product for x1[i] = sum_j A[i*n+j] * y_1[j] ---
    vpxor   %ymm0, %ymm0, %ymm0

    movq    %r12, %rcx
    shrq    $2, %rcx            # rcx = n / 4

    xorq    %r9, %r9            # j = 0

.Ldot_vec:
    testq   %rcx, %rcx
    jle     .Ldot_tail

    vmovupd (%r8, %r9, 8), %ymm1       # A[i][j..j+3]
    vmovupd (%r15, %r9, 8), %ymm2      # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # element-wise product
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate

    addq    $4, %r9
    decq    %rcx
    jg      .Ldot_vec

.Ldot_tail:
    cmpq    %r12, %r9
    jge     .Ldot_reduce

.Ldot_scalar:
    vmovsd  (%r8, %r9, 8), %xmm1
    vmovsd  (%r15, %r9, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r9
    cmpq    %r12, %r9
    jl      .Ldot_scalar

.Ldot_reduce:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper two lanes
    vaddpd    %xmm1, %xmm0, %xmm0    # xmm0 = [0+2, 1+3]
    vshufpd   $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [1+3, 0+2]
    vaddsd    %xmm1, %xmm0, %xmm0        # xmm0 = total

    # x1[i] += sum
    vaddsd    (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd    %xmm0, (%r13, %rax, 8)

    # --- Part 2: x2[j] += A[i*n+j] * y_2[j] for all j ---
    xorq    %r9, %r9            # j = 0
    movq    %r12, %rcx
    shrq    $2, %rcx            # rcx = n / 4

.Lx2_vec:
    testq   %rcx, %rcx
    jle     .Lx2_tail

    vmovupd (%r8, %r9, 8), %ymm1       # A[i][j..j+3]
    vmovupd (%rbx, %r9, 8), %ymm2      # y_2[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1        # A[i][j..j+3] * y_2[j..j+3]
    vmovupd (%r14, %r9, 8), %ymm3      # x2[j..j+3]
    vaddpd  %ymm1, %ymm3, %ymm3        # x2[j..j+3] += product
    vmovupd %ymm3, (%r14, %r9, 8)      # store back

    addq    $4, %r9
    decq    %rcx
    jg      .Lx2_vec

.Lx2_tail:
    cmpq    %r12, %r9
    jge     .Lx2_done_row

.Lx2_scalar:
    vmovsd  (%r8, %r9, 8), %xmm1
    vmovsd  (%rbx, %r9, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r14, %r9, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14, %r9, 8)
    addq    $1, %r9
    cmpq    %r12, %r9
    jl      .Lx2_scalar

.Lx2_done_row:
    # Advance to next row
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Lrow_loop

.Lrow_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt

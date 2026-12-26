    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V ABI:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    #
    # x1[i] += sum_j A[i*n+j] * y_1[j]
    # x2[i] += sum_j A[j*n+i] * y_2[j]
    #
    # We'll process row by row. For each row i:
    #   - Compute dot product of row i of A with y_1 -> add to x1[i]
    #   - For each element A[i*n+j] in the row, add A[i*n+j] * y_2[j] to x2[j]

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # r8 = y_2, r9 = A

    # r10 = row index i
    # r11 = column index j
    # rax = current row pointer in A
    # rbx = temp for multiplication

    # Precompute n*8 for row stride
    movq    %r12, %rbx
    salq    $3, %rbx            # rbx = n * 8

    xorq    %r10, %r10          # i = 0
    movq    %r9, %rax           # rax = A (start of row 0)

.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Lrow_done

    # rax = pointer to start of row i (A + i*n*8)

    # --- Part 1: dot product for x1[i] ---
    # sum = 0
    vpxor   %ymm0, %ymm0, %ymm0

    # Number of 4-element vectors
    movq    %r12, %rcx
    shrq    $2, %rcx            # rcx = n / 4

    xorq    %r11, %r11          # j = 0

.Ldot_vec:
    testq   %rcx, %rcx
    jle     .Ldot_tail

    vmovupd (%rax, %r11, 8), %ymm1       # A[i][j..j+3]
    vmovupd (%r15, %r11, 8), %ymm2       # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1          # element-wise product
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate

    addq    $4, %r11
    decq    %rcx
    jg      .Ldot_vec

.Ldot_tail:
    # Scalar tail for remaining elements
    cmpq    %r12, %r11
    jge     .Ldot_reduce

.Ldot_scalar:
    vmovsd  (%rax, %r11, 8), %xmm1
    vmovsd  (%r15, %r11, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Ldot_scalar

.Ldot_reduce:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 lanes: [3][2][1][0] in memory order
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [3][2]
    vaddpd    %xmm1, %xmm0, %xmm0    # xmm0 = [1+3][0+2]
    # Swap the two doubles in xmm0
    vshufpd   $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [0+2][1+3]
    vaddsd    %xmm1, %xmm0, %xmm0        # xmm0 = total sum

    # x1[i] += sum
    vaddsd    %xmm0, (%r13, %r10, 8), %xmm0
    vmovsd    %xmm0, (%r13, %r10, 8)

    # --- Part 2: update x2[j] for all j using row i of A ---
    # x2[j] += A[i*n+j] * y_2[j]

    xorq    %r11, %r11          # j = 0
    movq    %r12, %rcx
    shrq    $2, %rcx            # rcx = n / 4

.Lx2_vec:
    testq   %rcx, %rcx
    jle     .Lx2_tail

    vmovupd (%rax, %r11, 8), %ymm1       # A[i][j..j+3]
    vmovupd (%r8, %r11, 8), %ymm2        # y_2[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1          # A[i][j..j+3] * y_2[j..j+3]
    vmovupd (%r14, %r11, 8), %ymm3       # x2[j..j+3]
    vaddpd  %ymm1, %ymm3, %ymm3          # x2[j..j+3] += product
    vmovupd %ymm3, (%r14, %r11, 8)       # store back

    addq    $4, %r11
    decq    %rcx
    jg      .Lx2_vec

.Lx2_tail:
    cmpq    %r12, %r11
    jge     .Lx2_done_row

.Lx2_scalar:
    vmovsd  (%rax, %r11, 8), %xmm1
    vmovsd  (%r8, %r11, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, (%r14, %r11, 8), %xmm1
    vmovsd  %xmm1, (%r14, %r11, 8)
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Lx2_scalar

.Lx2_done_row:
    # Advance to next row
    addq    $1, %r10
    addq    %rbx, %rax            # rax += n*8
    cmpq    %r12, %r10
    jl      .Lrow_loop

.Lrow_done:
    vzeroupper
    ret

    .size mvt, .-mvt

    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V ABI:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Save arguments into callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # r8 = y_2, r9 = A

    # r12 = n
    # We'll use r10 for row/col index, r11 for inner index, rax for row base

    # --- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ---
    xorq    %r10, %r10      # i = 0

.Lx1_loop:
    cmpq    %r12, %r10
    jge     .Lx1_done

    # Row i base address: A + i*n*8
    movq    %r9, %rax
    movq    %r10, %rbx
    mulq    %r12              # rbx = i * n
    leaq    (%rax, %rbx, 8), %rax   # rax = row base = A + i*n*8

    # Vector dot product: accumulate A[i][j] * y_1[j] for j=0..n-1
    vpxor   %ymm0, %ymm0, %ymm0    # accumulator = 0

    # Number of full 4-element chunks
    movq    %r12, %rcx
    shrq    $2, %rcx              # rcx = n / 4

    xorq    %r11, %r11            # j = 0

.Ldot_vec:
    testq   %rcx, %rcx
    jle     .Ldot_tail

    vmovupd (%rax, %r11, 8), %ymm1      # A[i][j..j+3]
    vmovupd (%r15, %r11, 8), %ymm2      # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1         # product
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate

    addq    $4, %r11
    decq    %rcx
    jg      .Ldot_vec

.Ldot_tail:
    # Handle remaining elements (n % 4)
    cmpq    %r12, %r11
    jge     .Lx1_reduce

.Ldot_scalar:
    vmovsd  (%rax, %r11, 8), %xmm1
    vmovsd  (%r15, %r11, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Ldot_scalar

.Lx1_reduce:
    # Reduce ymm0 to a single scalar sum
    # ymm0 = [lane3][lane2][lane1][lane0]
    # Extract upper 128 bits
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [lane3][lane2]
    # Add upper to lower
    vaddpd    %xmm1, %xmm0, %xmm0   # xmm0 = [lane1+lane3][lane0+lane2]
    # Now reduce two doubles to one
    # Use vshufpd to swap, then vaddsd
    vshufpd   $1, %xmm0, %xmm0, %xmm1  # xmm1 = [lane0+lane2][lane1+lane3] (swapped)
    vaddsd    %xmm1, %xmm0, %xmm0       # xmm0 = sum of all four lanes

    # Add to x1[i]
    vaddsd    %xmm0, (%r13, %r10, 8), %xmm0
    vmovsd    %xmm0, (%r13, %r10, 8)

    addq      $1, %r10
    cmpq      %r12, %r10
    jl        .Lx1_loop

.Lx1_done:
    # --- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ---
    # This is x2 += A^T * y_2
    # Swap loops: for j=0..n-1: for i=0..n-1: x2[i] += A[j*n+i]*y_2[j]
    # Vectorize over i (4 at a time)

    xorq    %r10, %r10    # j = 0

.Lx2_loop:
    cmpq    %r12, %r10
    jge     .Lx2_done

    # Load y_2[j]
    vmovsd  (%r8, %r10, 8), %xmm1

    # Row j of A: A + j*n*8
    movq    %r9, %rax
    movq    %r10, %rbx
    mulq    %r12              # rbx = j*n
    leaq    (%rax, %rbx, 8), %rax   # rax = A + j*n*8

    # Number of full 4-element chunks
    movq    %r12, %rcx
    shrq    $2, %rcx              # rcx = n / 4

    xorq    %r11, %r11            # i = 0

.Lx2_vec:
    testq   %rcx, %rcx
    jle     .Lx2_tail

    vmovupd (%rax, %r11, 8), %ymm2      # A[j][i..i+3]
    vbroadcastsd %xmm1, %ymm3           # y_2[j] broadcast to all 4 lanes
    vmulpd  %ymm3, %ymm2, %ymm2         # A[j][i..i+3] * y_2[j]

    vmovupd (%r14, %r11, 8), %ymm4      # x2[i..i+3]
    vaddpd  %ymm2, %ymm4, %ymm4         # x2[i..i+3] += product
    vmovupd %ymm4, (%r14, %r11, 8)      # store back

    addq    $4, %r11
    decq    %rcx
    jg      .Lx2_vec

.Lx2_tail:
    # Handle remaining elements (n % 4)
    cmpq    %r12, %r11
    jge     .Lx2_next

.Lx2_scalar:
    vmovsd  (%rax, %r11, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         # A[j][i] * y_2[j]
    vaddsd  (%r14, %r11, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %r11, 8)
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Lx2_scalar

.Lx2_next:
    addq      $1, %r10
    cmpq      %r12, %r10
    jl        .Lx2_loop

.Lx2_done:
    vzeroupper
    ret

    .size mvt, .-mvt

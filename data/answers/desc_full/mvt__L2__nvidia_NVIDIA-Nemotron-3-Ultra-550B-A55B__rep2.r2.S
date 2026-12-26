.globl mvt
.type mvt, @function
mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = x1
    movq    %rdx, %r13        # r13 = x2
    movq    %rcx, %r14        # r14 = y_1
    movq    %r8,  %r15        # r15 = y_2
    # r9 = A (keep in r9)

    # Compute row_stride = n * 8
    movq    %rbx, %r10
    shlq    $3, %r10          # r10 = row_stride

    # ---------------------------------------------------------
    # Compute x1 = x1 + A * y_1
    # ---------------------------------------------------------
    movq    %r9, %r8          # r8 = current row pointer (starts at A)
    xorq    %rax, %rax        # i = 0

.loop_i_x1:
    cmpq    %rbx, %rax
    jge     .done_x1

    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx        # j = 0

    # Vector loop: process 4 elements per iteration
    movq    %rbx, %rdx
    shrq    $2, %rdx          # rdx = n / 4
    testq   %rdx, %rdx
    jz      .scalar_x1_start

.vector_x1:
    vmovupd (%r8, %rcx, 8), %ymm1       # load 4 elements from A row
    vmovupd (%r14, %rcx, 8), %ymm2      # load 4 elements from y_1
    vmulpd  %ymm2, %ymm1, %ymm1         # multiply
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    addq    $4, %rcx
    decq    %rdx
    jnz     .vector_x1

.scalar_x1_start:
    # Scalar remainder: n % 4
    movq    %rbx, %rdx
    andq    $3, %rdx          # rdx = remainder
    testq   %rdx, %rdx
    jz      .horizontal_sum_x1

.scalar_x1:
    vmovsd  (%r8, %rcx, 8), %xmm1       # load A element
    vmovsd  (%r14, %rcx, 8), %xmm2      # load y_1 element
    vmulsd  %xmm2, %xmm1, %xmm1         # multiply
    vaddsd  %xmm1, %xmm0, %xmm0         # accumulate into low lane of ymm0
    incq    %rcx
    decq    %rdx
    jnz     .scalar_x1

.horizontal_sum_x1:
    # Horizontal sum of ymm0 (4 lanes) -> xmm0
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits (lanes 2,3)
    vaddpd   %xmm1, %xmm0, %xmm0        # xmm0 = [lane0+lane2, lane1+lane3]
    vmovhlps %xmm0, %xmm0, %xmm1        # move high 64 bits to low of xmm1
    vaddsd   %xmm1, %xmm0, %xmm0        # xmm0[0] = sum of all 4 lanes

    # Add to x1[i] and store
    vaddsd  (%r12, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rax, 8)

    # Advance to next row
    addq    %r10, %r8
    incq    %rax
    jmp     .loop_i_x1

.done_x1:

    # ---------------------------------------------------------
    # Compute x2 = x2 + A^T * y_2
    # ---------------------------------------------------------
    movq    %r9, %r8          # reset row pointer to A
    xorq    %rax, %rax        # j = 0

.loop_j_x2:
    cmpq    %rbx, %rax
    jge     .done_x2

    # Load y_2[j] and broadcast to ymm1
    vmovsd  (%r15, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = [y2_j, y2_j, y2_j, y2_j]

    xorq    %rcx, %rcx        # i = 0

    # Vector loop over columns (i) step 4
    movq    %rbx, %rdx
    shrq    $2, %rdx          # rdx = n / 4
    testq   %rdx, %rdx
    jz      .scalar_x2_start

.vector_x2:
    vmovupd (%r8, %rcx, 8), %ymm2       # load 4 elements from A row
    vmulpd  %ymm1, %ymm2, %ymm2         # scale by y2_j
    vmovupd (%r13, %rcx, 8), %ymm3      # load x2 elements
    vaddpd  %ymm2, %ymm3, %ymm3         # accumulate
    vmovupd %ymm3, (%r13, %rcx, 8)      # store back
    addq    $4, %rcx
    decq    %rdx
    jnz     .vector_x2

.scalar_x2_start:
    # Scalar remainder
    movq    %rbx, %rdx
    andq    $3, %rdx          # rdx = remainder
    testq   %rdx, %rdx
    jz      .next_row_x2

.scalar_x2:
    vmovsd  (%r8, %rcx, 8), %xmm2       # load A element
    vmulsd  %xmm1, %xmm2, %xmm2         # scale by y2_j
    vmovsd  (%r13, %rcx, 8), %xmm3      # load x2 element
    vaddsd  %xmm2, %xmm3, %xmm3         # accumulate
    vmovsd  %xmm3, (%r13, %rcx, 8)      # store back
    incq    %rcx
    decq    %rdx
    jnz     .scalar_x2

.next_row_x2:
    addq    %r10, %r8
    incq    %rax
    jmp     .loop_j_x2

.done_x2:

    # Clean up YMM state (not strictly required but good practice)
    vzeroupper

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt

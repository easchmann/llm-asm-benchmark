.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # r10 = m (preserved throughout)
    # r11 = n (preserved throughout)
    # r12 = current row pointer (A)
    # r13 = x base pointer
    # r14 = current tmp pointer
    # r15 = y base pointer
    # rsi = row stride in bytes (n*8)
    # rbx = saved original A base
    # rbp = saved original tmp base
    # rcx = row loop counter (used in both parts)
    # rax = column index (inner loops)
    # rdx = vector chunk count (n/4)

    movq    %rdi, %r10            # m
    movq    %rsi, %r11            # n
    movq    %rdx, %rbx            # save original A
    movq    %rdx, %r12            # current row pointer = A
    movq    %rcx, %r13            # x
    movq    %r8,  %r15            # y
    movq    %r9,  %rbp            # save original tmp
    movq    %r9,  %r14            # current tmp pointer = tmp

    # Compute row stride = n * 8
    movq    %r11, %rsi
    salq    $3, %rsi              # rsi = n*8

    # ---------------------------------------------------------
    # Part 1: tmp = A * x
    # ---------------------------------------------------------
    movq    %r10, %rcx            # rcx = m (row counter)
    testq   %rcx, %rcx
    jz      part1_done            # m >= 1 per spec, but safe

    .p2align 4
part1_row_loop:
    # Vector accumulator (4 doubles) and scalar accumulator
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0
    vxorpd  %xmm4, %xmm4, %xmm4   # xmm4 = 0 (scalar sum)

    # Vectorized inner loop (step 4)
    movq    %r11, %rdx
    shrq    $2, %rdx              # rdx = n/4
    xorq    %rax, %rax            # rax = column index
    testq   %rdx, %rdx
    jz      part1_scalar_start

    .p2align 4
part1_vec_loop:
    vmovupd (%r12,%rax,8), %ymm1  # load 4 doubles from A[row][rax]
    vmovupd (%r13,%rax,8), %ymm2  # load 4 doubles from x[rax]
    vmulpd  %ymm1, %ymm2, %ymm3   # multiply
    vaddpd  %ymm3, %ymm0, %ymm0   # accumulate
    addq    $4, %rax
    decq    %rdx
    jnz     part1_vec_loop

part1_scalar_start:
    # Scalar remainder loop
    cmpq    %r11, %rax
    jge     part1_horiz_sum

    .p2align 4
part1_scalar_loop:
    vmovsd  (%r12,%rax,8), %xmm1  # A element
    vmovsd  (%r13,%rax,8), %xmm2  # x element
    vmulsd  %xmm1, %xmm2, %xmm3   # product
    vaddsd  %xmm3, %xmm4, %xmm4   # scalar accumulate
    incq    %rax
    cmpq    %r11, %rax
    jl      part1_scalar_loop

part1_horiz_sum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # hadd -> low 64 = sum of 4
    vaddsd  %xmm4, %xmm0, %xmm0       # add scalar remainder
    vmovsd  %xmm0, (%r14)             # store to tmp[i]

    # Advance to next row
    addq    %rsi, %r12                # A += n*8
    addq    $8, %r14                  # tmp += 8
    decq    %rcx
    jnz     part1_row_loop

part1_done:

    # ---------------------------------------------------------
    # Part 2: y = A^T * tmp  (via outer product accumulation)
    # ---------------------------------------------------------
    # Reset pointers to start of A and tmp
    movq    %rbx, %r12                # r12 = A base
    movq    %rbp, %r14                # r14 = tmp base

    # Zero y vector (length n)
    movq    %r15, %rdi                # rdi = y pointer
    movq    %r11, %rcx                # rcx = n
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rdx
    shrq    $2, %rdx                  # rdx = n/4
    testq   %rdx, %rdx
    jz      part2_zero_scalar
    .p2align 4
part2_zero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     part2_zero_vec
part2_zero_scalar:
    andq    $3, %rcx                  # remainder
    testq   %rcx, %rcx
    jz      part2_zero_done
    .p2align 4
part2_zero_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     part2_zero_scalar_loop
part2_zero_done:

    # Outer loop over rows (m times)
    movq    %r10, %rcx                # rcx = m (preserved in r10)
    testq   %rcx, %rcx
    jz      part2_done

    .p2align 4
part2_row_loop:
    # Load tmp[i] and broadcast to all lanes of ymm4
    vmovsd  (%r14), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Vectorized inner loop over columns (step 4)
    movq    %r11, %rdx
    shrq    $2, %rdx                  # rdx = n/4
    xorq    %rax, %rax                # rax = column index
    testq   %rdx, %rdx
    jz      part2_scalar_start

    .p2align 4
part2_vec_loop:
    vmovupd (%r12,%rax,8), %ymm0      # load 4 doubles from A[row][rax]
    vmovupd (%r15,%rax,8), %ymm1      # load 4 doubles from y[rax]
    vmulpd  %ymm0, %ymm4, %ymm2       # A * tmp[i]
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate into y
    vmovupd %ymm1, (%r15,%rax,8)      # store back to y
    addq    $4, %rax
    decq    %rdx
    jnz     part2_vec_loop

part2_scalar_start:
    # Scalar remainder loop
    movq    %r11, %rdx
    andq    $3, %rdx                  # remainder count
    testq   %rdx, %rdx
    jz      part2_row_done
    .p2align 4
part2_scalar_loop:
    vmovsd  (%r12,%rax,8), %xmm0      # A element
    vmovsd  (%r15,%rax,8), %xmm1      # y element
    vmulsd  %xmm0, %xmm4, %xmm2       # multiply by tmp[i] (low lane)
    vaddsd  %xmm2, %xmm1, %xmm1       # accumulate
    vmovsd  %xmm1, (%r15,%rax,8)      # store
    incq    %rax
    decq    %rdx
    jnz     part2_scalar_loop

part2_row_done:
    # Advance to next row and next tmp element
    addq    %rsi, %r12                # A += n*8
    addq    $8, %r14                  # tmp += 8
    decq    %rcx
    jnz     part2_row_loop

part2_done:
    # Clean up AVX state
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax

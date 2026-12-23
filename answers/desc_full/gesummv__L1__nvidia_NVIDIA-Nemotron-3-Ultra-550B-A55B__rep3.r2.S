.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # B
    movq    %rcx, %rbx          # tmp
    movq    %r8,  %r15          # x
    # r9 = y (keep in r9)

    vmovapd %xmm0, %xmm6        # alpha
    vmovapd %xmm1, %xmm7        # beta

    # Compute row stride in bytes: n * 8
    movq    %r12, %r8
    shlq    $3, %r8             # r8 = n * 8

    # Initialize row pointers for A and B
    movq    %r13, %rsi          # current row of A
    movq    %r14, %rdi          # current row of B

    xorq    %r10, %r10          # row index i = 0

.row_loop:
    cmpq    %r10, %r12
    jge     .row_loop_end

    # Zero vector accumulators for dot products (YMM for 4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0     # dotA accumulator
    vxorpd  %ymm1, %ymm1, %ymm1     # dotB accumulator

    xorq    %r11, %r11          # column index j = 0

.inner_loop_vector:
    # Check if at least 4 elements remain
    leaq    4(%r11), %rax
    cmpq    %rax, %r12
    jl      .inner_loop_reduce

    # Load 4 doubles from A row, B row, and x vector
    vmovupd (%rsi, %r11, 8), %ymm2      # A[i][j..j+3]
    vmovupd (%rdi, %r11, 8), %ymm3      # B[i][j..j+3]
    vmovupd (%r15, %r11, 8), %ymm4      # x[j..j+3]

    # Multiply and accumulate
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0         # dotA += A*x
    vaddpd  %ymm3, %ymm1, %ymm1         # dotB += B*x

    addq    $4, %r11
    jmp     .inner_loop_vector

.inner_loop_reduce:
    # Reduce YMM accumulators to XMM (add high 128 bits to low 128 bits)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0         # xmm0 = low + high
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1         # xmm1 = low + high

.inner_loop_scalar:
    cmpq    %r11, %r12
    jle     .inner_loop_end

    # Scalar remainder (1-3 elements) - accumulate into XMM
    vmovsd  (%rsi, %r11, 8), %xmm2
    vmovsd  (%rdi, %r11, 8), %xmm3
    vmovsd  (%r15, %r11, 8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %r11
    jmp     .inner_loop_scalar

.inner_loop_end:
    # Horizontal sum of xmm0 (dotA) -> xmm0[0]
    vhaddpd %xmm0, %xmm0, %xmm0         # [a0+a1, a2+a3] -> both = sum
    # Horizontal sum of xmm1 (dotB) -> xmm1[0]
    vhaddpd %xmm1, %xmm1, %xmm1

    # Store tmp[i] = dotA
    vmovsd  %xmm0, (%rbx, %r10, 8)

    # y[i] = alpha * dotA + beta * dotB
    vmulsd  %xmm6, %xmm0, %xmm0         # alpha * dotA
    vmulsd  %xmm7, %xmm1, %xmm1         # beta * dotB
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %r10, 8)       # store y[i]

    # Advance to next row
    addq    %r8, %rsi
    addq    %r8, %rdi
    incq    %r10
    jmp     .row_loop

.row_loop_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv

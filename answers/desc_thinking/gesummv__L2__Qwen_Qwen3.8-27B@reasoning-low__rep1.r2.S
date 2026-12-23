    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # System V AMD64 ABI arguments:
    #   %rdi  = n
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rsi  = A
    #   %rdx  = B
    #   %rcx  = tmp
    #   %r8   = x
    #   %r9   = y

    movq %rsi, %r12             # r12 = A base
    movq %rdx, %r13             # r13 = B base
    movq %rcx, %r14             # r14 = tmp
    movq %r8, %r15              # r15 = x
    movq %r9, %rbx              # rbx = y

    movapd %xmm0, %xmm2         # xmm2 = alpha
    movapd %xmm1, %xmm3         # xmm3 = beta

    # Row stride in bytes = n * 8
    movq %rdi, %rax
    shlq $3, %rax
    movq %rax, %r11             # r11 = n * 8

    xorl %r10d, %r10d           # row index i = 0

.outer_loop:
    # r12 = &A[i,0], r13 = &B[i,0]
    movq %r12, %rsi             # inner-loop A pointer
    movq %r13, %rdx             # inner-loop B pointer
    movq %r15, %rcx             # inner-loop x pointer

    vxorps %ymm4, %ymm4, %ymm4  # vector accumulator for A dot x
    vxorps %ymm5, %ymm5, %ymm5  # vector accumulator for B dot x
    vxorps %xmm6, %xmm6, %xmm6  # scalar remainder accumulator for A
    vxorps %xmm7, %xmm7, %xmm7  # scalar remainder accumulator for B

    movq %rdi, %rax             # j count = n

    cmpq $4, %rax
    jl  .rem_start

.inner_main:
    vmovupd (%rsi), %ymm8       # A[j..j+3]
    vmovupd (%rdx), %ymm9       # B[j..j+3]
    vmovupd (%rcx), %ymm10      # x[j..j+3]

    vmulpd %ymm10, %ymm8, %ymm8   # ymm8 = A[j..j+3] * x[j..j+3]
    vmulpd %ymm10, %ymm9, %ymm9   # ymm9 = B[j..j+3] * x[j..j+3]

    vaddpd %ymm8, %ymm4, %ymm4    # ymm4 += ymm8
    vaddpd %ymm9, %ymm5, %ymm5    # ymm5 += ymm9

    addq $32, %rsi
    addq $32, %rdx
    addq $32, %rcx
    subq $4, %rax

    cmpq $4, %rax
    jge .inner_main

    # Fall through to handle remaining elements

.rem_start:
    testq %rax, %rax
    jz   .inner_done

.rem_loop:
    movsd (%rsi), %xmm8
    movsd (%rdx), %xmm9
    movsd (%rcx), %xmm10

    mulsd %xmm10, %xmm8        # xmm8 = A[j] * x[j]
    mulsd %xmm10, %xmm9        # xmm9 = B[j] * x[j]

    addsd %xmm8, %xmm6
    addsd %xmm9, %xmm7

    addq $8, %rsi
    addq $8, %rdx
    addq $8, %rcx
    decq %rax
    jnz .rem_loop

.inner_done:
    # Reduce ymm4 to scalar: sum of 4 lanes
    vextractf128 $1, %ymm4, %xmm8
    addpd %xmm4, %xmm8
    movhlps %xmm8, %xmm9
    addsd %xmm9, %xmm8
    addsd %xmm6, %xmm8         # xmm8[0] = dot_a

    # Reduce ymm5 to scalar: sum of 4 lanes
    vextractf128 $1, %ymm5, %xmm9
    addpd %xmm5, %xmm9
    movhlps %xmm9, %xmm10
    addsd %xmm10, %xmm9
    addsd %xmm7, %xmm9         # xmm9[0] = dot_b

    # tmp[i] = dot_a
    movsd %xmm8, (%r14, %r10, 8)

    # y[i] = alpha * dot_a + beta * dot_b
    movsd %xmm2, %xmm10
    mulsd %xmm8, %xmm10        # xmm10 = alpha * dot_a
    movsd %xmm3, %xmm11
    mulsd %xmm9, %xmm11        # xmm11 = beta * dot_b
    addsd %xmm11, %xmm10       # xmm10 = alpha*dot_a + beta*dot_b
    movsd %xmm10, (%rbx, %r10, 8)

    # Advance to next row
    addq %r11, %r12
    addq %r11, %r13
    incq %r10
    cmpq %rdi, %r10
    jl  .outer_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gesummv, .-gesummv

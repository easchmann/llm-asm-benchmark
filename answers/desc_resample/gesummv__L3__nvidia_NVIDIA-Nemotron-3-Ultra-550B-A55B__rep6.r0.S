.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Save alpha and beta in caller-saved XMM registers
    vmovsd %xmm0, %xmm2        # alpha
    vmovsd %xmm1, %xmm3        # beta

    # n in %rdi
    movq %rdi, %r10            # loop counter for n
    # Compute row stride in bytes: n * 8
    movq %rdi, %r12
    shlq $3, %r12              # r12 = n * 8

    # Base pointers
    movq %rsi, %rax            # A row pointer
    movq %rdx, %rbx            # B row pointer
    # %r8 = x base
    # %r9 = y base

    xorq %r11, %r11            # i = 0

outer_loop:
    cmpq %r10, %r11
    jge end_outer

    # Initialize vector accumulators for dot products
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5

    xorq %rcx, %rcx            # j = 0

inner_loop:
    cmpq %r10, %rcx
    jge end_inner

    # Load 4 doubles from A[i, j:j+4]
    vmovupd (%rax, %rcx, 8), %ymm6
    # Load 4 doubles from x[j:j+4]
    vmovupd (%r8, %rcx, 8), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    # Load 4 doubles from B[i, j:j+4]
    vmovupd (%rbx, %rcx, 8), %ymm6
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5

    addq $4, %rcx
    jmp inner_loop

end_inner:
    # Horizontal sum of ymm4 -> xmm4 (sumA)
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    # Horizontal sum of ymm5 -> xmm5 (sumB)
    vextractf128 $1, %ymm5, %xmm1
    vaddpd %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # Remainder loop for n % 4 elements
remainder_loop:
    cmpq %r10, %rcx
    jge end_remainder

    vmovsd (%rax, %rcx, 8), %xmm6
    vmovsd (%r8, %rcx, 8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    vmovsd (%rbx, %rcx, 8), %xmm6
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    incq %rcx
    jmp remainder_loop

end_remainder:
    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9, %r11, 8)

    # Advance row pointers
    addq %r12, %rax
    addq %r12, %rbx

    incq %r11
    jmp outer_loop

end_outer:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret

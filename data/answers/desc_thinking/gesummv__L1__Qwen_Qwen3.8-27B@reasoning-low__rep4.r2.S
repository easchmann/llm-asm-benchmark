    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    movq %rcx, %rbx          # A_row pointer
    movq %r8, %r13           # B_row pointer
    movq %r9, %r14           # tmp pointer
    movq %r10, %r15          # x base
    # %r11 = y pointer (caller-saved, safe to use)
    # %xmm0 = alpha, %xmm1 = beta

    # stride = n * 8
    movq %r12, %rax
    salq $3, %rax

    xorq %rcx, %rcx          # row counter i = 0

outer_loop:
    # Vector part: process n/4 chunks of 4 doubles
    movq %r12, %rdx
    shrq $2, %rdx            # rdx = n / 4

    vpxor %ymm2, %ymm2, %ymm2   # acc_a = 0
    vpxor %ymm3, %ymm3, %ymm3   # acc_b = 0
    movq %r15, %rdi          # x pointer for inner loop

    testq %rdx, %rdx
    je skip_vec
vec_loop:
    vmovupd %ymm4, (%rbx)    # load 4 doubles from A row
    vmovupd %ymm6, (%rdi)    # load 4 doubles from x
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd %ymm5, (%r13)    # load 4 doubles from B row
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq $32, %rbx
    addq $32, %r13
    addq $32, %rdi
    decq %rdx
    jnz vec_loop
skip_vec:

    # Horizontal sum of ymm2 → xmm4 (lower 64 bits = scalar sum)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4       # [a0+a2, a1+a3]
    vshufpd $1, %xmm4, %xmm4, %xmm7   # xmm7 = [a1+a3, a0+a2]
    vaddpd  %xmm7, %xmm4, %xmm4       # [total, total]

    # Horizontal sum of ymm3 → xmm5
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5       # [b0+b2, b1+b3]
    vshufpd $1, %xmm5, %xmm5, %xmm6   # xmm6 = [b1+b3, b0+b2]
    vaddpd  %xmm6, %xmm5, %xmm5       # [total, total]

    # Scalar tail for remaining n%4 elements
    leaq (%r15, %r12, 8), %r9         # end of x row
tail_loop:
    cmpq %rdi, %r9
    je tail_done
    movsd (%rbx), %xmm6
    mulsd (%rdi), %xmm6
    addsd %xmm6, %xmm4

    movsd (%r13), %xmm6
    mulsd (%rdi), %xmm6
    addsd %xmm6, %xmm5

    addq $8, %rbx
    addq $8, %r13
    addq $8, %rdi
    jmp tail_loop
tail_done:

    # Store results
    movsd %xmm4, (%r14)              # tmp[i] = acc_a
    vmulsd %xmm0, %xmm4, %xmm6       # alpha * acc_a
    vmulsd %xmm1, %xmm5, %xmm5       # beta * acc_b
    vaddsd %xmm5, %xmm6, %xmm6       # alpha*acc_a + beta*acc_b
    movsd %xmm6, (%r11)              # y[i] = result

    # Advance pointers for next row
    addq %rax, %rbx
    addq %rax, %r13
    addq $8, %r14
    addq $8, %r11
    incq %rcx
    cmpq %rcx, %r12
    jne outer_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gesummv, .-gesummv

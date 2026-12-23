    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    movq 8(%rsp), %rsi       # y
    pushq %rbx
    pushq %r12
    pushq %r15
    pushq %r11

    movq %rdi, %r12          # n
    movq %rdx, %rbx          # A_row pointer (starts at A base)
    movq %r8, %r15           # tmp pointer
    movq %r9, %r11           # x base
    # %rcx already holds B base → B_row pointer
    # %xmm0 = alpha, %xmm1 = beta

    # Compute row stride = n * 8 bytes
    movq %r12, %r8
    salq $3, %r8

    xorq %rax, %rax          # row index i = 0

outer_loop:
    # --- Vector part: process n/4 chunks of 4 doubles ---
    movq %r12, %rdx
    shrq $2, %rdx            # rdx = n / 4

    vpxor %ymm2, %ymm2, %ymm2   # acc_a = 0
    vpxor %ymm3, %ymm3, %ymm3   # acc_b = 0
    movq %r11, %rdi          # x pointer for inner loop

    testq %rdx, %rdx
    je skip_vec
vec_loop:
    vmovupd %ymm4, (%rbx)    # load 4 from A row
    vmovupd %ymm6, (%rdi)    # load 4 from x
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd %ymm5, (%rcx)    # load 4 from B row
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq $32, %rbx
    addq $32, %rcx
    addq $32, %rdi
    decq %rdx
    jnz vec_loop
skip_vec:

    # --- Horizontal sum of ymm2 → xmm4 ---
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vshufpd $0x11, %xmm4, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm4, %xmm4

    # --- Horizontal sum of ymm3 → xmm5 ---
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vshufpd $0x11, %xmm5, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm5, %xmm5

    # --- Scalar tail for remaining n%4 elements ---
    leaq (%r11, %r12, 8), %r9   # end of x row
tail_loop:
    cmpq %rdi, %r9
    je tail_done
    movsd (%rbx), %xmm6
    mulsd (%rdi), %xmm6
    addsd %xmm6, %xmm4

    movsd (%rcx), %xmm6
    mulsd (%rdi), %xmm6
    addsd %xmm6, %xmm5

    addq $8, %rbx
    addq $8, %rcx
    addq $8, %rdi
    jmp tail_loop
tail_done:

    # --- Store results ---
    movsd %xmm4, (%r15)             # tmp[i] = acc_a
    vmulsd %xmm0, %xmm4, %xmm6      # alpha * acc_a
    vmulsd %xmm1, %xmm5, %xmm5      # beta * acc_b
    vaddsd %xmm5, %xmm6, %xmm6      # alpha*acc_a + beta*acc_b
    movsd %xmm6, (%rsi)             # y[i] = result

    # --- Advance pointers for next row ---
    addq %r8, %rbx                  # A_row += stride
    addq %r8, %rcx                  # B_row += stride
    addq $8, %r15                   # tmp += 8
    addq $8, %rsi                   # y += 8
    incq %rax
    cmpq %rax, %r12
    jne outer_loop

    popq %r11
    popq %r15
    popq %r12
    popq %rbx
    ret

    .size gesummv, .-gesummv

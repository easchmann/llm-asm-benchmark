.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move function arguments
    mov %rdi, %r10          # n
    mov %rsi, %r11          # A
    mov %rdx, %r12          # B
    mov %rcx, %r13          # tmp (unused)
    mov %r8, %r14           # x
    mov %r9, %r15           # y

    # Save alpha and beta in callee-saved xmm registers (xmm10, xmm11)
    vmovsd %xmm0, %xmm10
    vmovsd %xmm1, %xmm11

    # row_step = n * 8 bytes
    mov %r10, %r8
    shl $3, %r8

    # Outer loop: for i = 0 .. n-1
    xor %eax, %eax          # i = 0
.L_outer:
    # Compute row pointers: row_A = A + i*row_step, row_B = B + i*row_step
    mov %rax, %rdx
    imul %r8, %rdx          # i * row_step
    mov %r11, %rbx          # row_A = A
    add %rdx, %rbx
    mov %r12, %rcx          # row_B = B
    add %rdx, %rcx
    mov %r14, %rdx          # x_ptr = x

    # Zero accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # sumA_vec = 0
    vxorpd %ymm3, %ymm3, %ymm3   # sumB_vec = 0
    vxorpd %xmm7, %xmm7, %xmm7   # sumA_tail = 0
    vxorpd %xmm8, %xmm8, %xmm8   # sumB_tail = 0

    # Number of 4-element groups
    mov %r10, %rsi
    shr $2, %rsi

    # Process 4 doubles at a time (AVX packed)
.L_inner_4:
    test %rsi, %rsi
    jz .L_inner_tail
    vmovupd (%rbx), %ymm4     # A[i,j]
    vmovupd (%rcx), %ymm5     # B[i,j]
    vmovupd (%rdx), %ymm6     # x[j]
    vmulpd %ymm4, %ymm6, %ymm4   # A*x
    vmulpd %ymm5, %ymm6, %ymm5   # B*x
    vaddpd %ymm4, %ymm2, %ymm2   # sumA_vec += A*x
    vaddpd %ymm5, %ymm3, %ymm3   # sumB_vec += B*x
    add $32, %rbx
    add $32, %rcx
    add $32, %rdx
    dec %rsi
    jnz .L_inner_4

.L_inner_tail:
    # Handle remaining 0..3 elements
    mov %r10, %rsi
    and $3, %rsi
    test %rsi, %rsi
    jz .L_reduce

.L_tail_loop:
    movsd (%rbx), %xmm4
    movsd (%rcx), %xmm5
    movsd (%rdx), %xmm6
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm8
    add $8, %rbx
    add $8, %rcx
    add $8, %rdx
    dec %rsi
    jnz .L_tail_loop

.L_reduce:
    # Reduce sumA_vec (ymm2) to scalar
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm7, %xmm2, %xmm2   # add tail for A

    # Reduce sumB_vec (ymm3) to scalar
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vaddsd %xmm8, %xmm3, %xmm3   # add tail for B

    # y[i] = alpha * sumA + beta * sumB
    mulsd %xmm10, %xmm2    # alpha * sumA
    mulsd %xmm11, %xmm3    # beta * sumB
    addsd %xmm3, %xmm2

    # Store result
    mov %r15, %rdx         # y base
    mov %rax, %rsi
    shl $3, %rsi           # i*8
    add %rsi, %rdx         # &y[i]
    movsd %xmm2, (%rdx)

    # Next i
    inc %rax
    cmp %r10, %rax
    jl .L_outer

    # Restore callee-saved registers and return
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gesummv, .-gesummv

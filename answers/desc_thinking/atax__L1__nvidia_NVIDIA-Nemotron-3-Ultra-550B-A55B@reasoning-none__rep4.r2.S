.section .text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = m (rows)
    # %rsi = n (cols)
    # %rdx = A (matrix, row-major, m x n)
    # %rcx = x (input vector, n elements)
    # %r8  = y (output vector, n elements)
    # %r9  = tmp (scratch space, m elements)

    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A (base)
    movq %rcx, %r15        # r15 = x (base)
    movq %r8, %rdi         # rdi = y (base) - rename for convenience
    movq %r9, %rsi         # rsi = tmp (base)

    # Initialize y[0..n-1] = 0
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %rcx        # rcx = n
    testq %rcx, %rcx
    jz .L_init_done
    movq %rcx, %rax
    shrq $3, %rax          # n / 8
    testq %rax, %rax
    jz .L_init_remainder
.L_init_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rax
    jnz .L_init_vec
.L_init_remainder:
    movq %rcx, %rax
    andq $7, %rax
    testq %rax, %rax
    jz .L_init_done
    vxorpd %xmm0, %xmm0, %xmm0
.L_init_scalar:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rax
    jnz .L_init_scalar
.L_init_done:

    # Main loop over rows i = 0..m-1
    movq %r12, %rcx        # rcx = m (row counter)
    testq %rcx, %rcx
    jz .L_done

    movq %r14, %rbx        # rbx = A base (constant)
    movq %r15, %r8         # r8  = x base (constant)
    movq %rsi, %r9         # r9  = tmp base (constant)
    movq %rdi, %r10        # r10 = y base (constant)
    xorq %r11, %r11        # r11 = row index i

.L_row_loop:
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    # Row pointer: rbx + i * n * 8
    movq %r11, %rax
    imulq %r13, %rax       # i * n
    shlq $3, %rax          # * 8
    leaq (%rbx,%rax), %rdx # rdx = &A[i][0]

    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4

    movq %r13, %rax        # rax = n
    shrq $3, %rax          # n / 8
    testq %rax, %rax
    jz .L_dot_remainder

    movq %r8, %rsi         # rsi = x pointer (reset per row)
.L_dot_vec8:
    vmovupd (%rdx), %ymm5
    vmovupd (%rsi), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    vmovupd 32(%rdx), %ymm5
    vmovupd 32(%rsi), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    vmovupd 64(%rdx), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    vmovupd 96(%rdx), %ymm5
    vmovupd 96(%rsi), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4

    addq $128, %rdx
    addq $128, %rsi
    decq %rax
    jnz .L_dot_vec8

.L_dot_remainder:
    movq %r13, %rax
    andq $7, %rax
    testq %rax, %rax
    jz .L_dot_sum

    cmpq $4, %rax
    ja .L_dot_rem_5_7

    # 1-4 elements
    testq %rax, %rax
    jz .L_dot_sum
    vmovupd (%rdx), %ymm5
    vmovupd (%rsi), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    jmp .L_dot_sum

.L_dot_rem_5_7:
    # 5-7 elements: process first 4, then 1-3
    vmovupd (%rdx), %ymm5
    vmovupd (%rsi), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %rax
    testq %rax, %rax
    jz .L_dot_sum
    vmovsd (%rdx), %xmm5
    vmovsd (%rsi), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    decq %rax
    jz .L_dot_sum
    addq $8, %rdx
    addq $8, %rsi
    vmovsd (%rdx), %xmm5
    vmovsd (%rsi), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    decq %rax
    jz .L_dot_sum
    addq $8, %rdx
    addq $8, %rsi
    vmovsd (%rdx), %xmm5
    vmovsd (%rsi), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

.L_dot_sum:
    # Horizontal sum of ymm1, ymm2, ymm3, ymm4
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%r11,8)    # Store tmp[i]

    # Now update y: y[j] += A[i][j] * tmp[i]
    # Broadcast tmp[i] to ymm register
    vbroadcastsd (%r9,%r11,8), %ymm5

    # Row pointer again
    movq %r11, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rdx # rdx = &A[i][0]

    movq %r13, %rax        # n
    shrq $3, %rax          # n/8
    testq %rax, %rax
    jz .L_y_remainder

.L_y_vec8:
    vmovupd (%rdx), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vmovupd %ymm0, (%r10)

    vmovupd 32(%rdx), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd 32(%r10), %ymm0, %ymm0
    vmovupd %ymm0, 32(%r10)

    vmovupd 64(%rdx), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd 64(%r10), %ymm0, %ymm0
    vmovupd %ymm0, 64(%r10)

    vmovupd 96(%rdx), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd 96(%r10), %ymm0, %ymm0
    vmovupd %ymm0, 96(%r10)

    addq $128, %rdx
    addq $128, %r10
    decq %rax
    jnz .L_y_vec8

.L_y_remainder:
    movq %r13, %rax
    andq $7, %rax
    testq %rax, %rax
    jz .L_row_next

    cmpq $4, %rax
    ja .L_y_rem_5_7

    # 1-4 elements
    testq %rax, %rax
    jz .L_row_next
    vmovupd (%rdx), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    jmp .L_row_next

.L_y_rem_5_7:
    # 5-7 elements
    vmovupd (%rdx), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq $32, %rdx
    addq $32, %r10
    subq $4, %rax
    testq %rax, %rax
    jz .L_row_next
    vmovsd (%rdx), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmovsd %xmm0, (%r10)
    decq %rax
    jz .L_row_next
    addq $8, %rdx
    addq $8, %r10
    vmovsd (%rdx), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmovsd %xmm0, (%r10)
    decq %rax
    jz .L_row_next
    addq $8, %rdx
    addq $8, %r10
    vmovsd (%rdx), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmovsd %xmm0, (%r10)

.L_row_next:
    incq %r11
    decq %rcx
    jnz .L_row_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax

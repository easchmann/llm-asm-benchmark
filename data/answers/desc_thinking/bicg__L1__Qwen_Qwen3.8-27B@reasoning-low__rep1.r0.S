    .globl bicg
    .type bicg, @function
bicg:
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp

    # 7th argument (r) on stack
    mov 8(%rbp), %r10

    # m=%rdi, n=%rsi, A=%rdx, s=%rcx, q=%r8, p=%r9, r=%r10

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rdi, %r11           # r11 = m
    mov %rsi, %r12           # r12 = n
    mov %rcx, %r13           # r13 = s
    mov %rdx, %r14           # r14 = A row pointer

    # === Step 1: Zero out s[0..m-1] ===
    vpxor %ymm0, %ymm0, %ymm0
    movq %r11, %rax
    shrq $2, %rax            # m/4
    movq %r13, %rbx
.Lzero_vec:
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    decq %rax
    jne .Lzero_vec

    movq %r11, %rax
    andq $3, %rax
.Lzero_rem:
    movq $0, (%rbx)
    addq $8, %rbx
    decq %rax
    jne .Lzero_rem

    # === Step 2: Main loop over rows i ===
    movq $0, %rcx            # rcx = i
    jmp .Louter_test

.Louter_body:
    # Load r[i] and broadcast to ymm
    movsd (%r10, %rcx, 8), %xmm3
    vpbroadcastq %xmm3, %ymm3

    # Dot product accumulator
    vpxor %ymm0, %ymm0, %ymm0

    # --- Vectorized inner loop (m/4 iterations of 4 doubles) ---
    movq %r11, %rax
    shrq $2, %rax
    movq $0, %rbx            # rbx = j offset in elements
.Linner_vec:
    # Load A[i][j..j+3] and p[j..j+3]
    vmovupd (%r14, %rbx, 8), %ymm1
    vmovupd (%r9, %rbx, 8), %ymm2

    # Dot product: ymm0 += A_chunk * p_chunk
    vmulpd %ymm1, %ymm2, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # s update: s[j..j+3] += r[i] * A[i][j..j+3]
    vmovupd (%r13, %rbx, 8), %ymm4
    vmulpd %ymm1, %ymm3, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rbx, 8)

    addq $4, %rbx
    decq %rax
    jne .Linner_vec

    # --- Scalar remainder (m % 4 elements) ---
    movq %r11, %rax
    andq $3, %rax
.Linner_rem:
    # Dot product: ymm0[0] += A[i][j] * p[j]
    movsd (%r14, %rbx, 8), %xmm1
    movsd (%r9, %rbx, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0

    # s update: s[j] += r[i] * A[i][j]
    movsd (%r13, %rbx, 8), %xmm4
    vmulsd %xmm1, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    movsd %xmm4, (%r13, %rbx, 8)

    addq $1, %rbx
    decq %rax
    jne .Linner_rem

    # --- Reduce ymm0 (4 lanes) to scalar sum ---
    vextractf128 %ymm0, $1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Store q[i]
    movsd %xmm0, (%r8, %rcx, 8)

    # Advance to next row: r14 += m * 8
    leaq (%r14, %r11, 8), %r14
    incq %rcx

.Louter_test:
    cmpq %r12, %rcx
    jl .Louter_body

    # === Epilogue ===
    addq $8, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg

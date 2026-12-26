.section .text
.global jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rdi, %r15         # r15 = tsteps
    movq %rsi, %r14         # r14 = n
    movq %rdx, %r12         # r12 = A
    movq %rcx, %r13         # r13 = B

    # Guard: n >= 3 and tsteps >= 1 per spec, but check anyway
    cmpq $3, %r14
    jl .L_end
    testq %r15, %r15
    jz .L_end

    # Load constant 1.0/3.0 into %ymm0 (broadcast to 4 doubles)
    vmovsd .LC_inv3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Precompute addresses and iteration counts
    # Interior element count = n - 2
    movq %r14, %rax
    subq $2, %rax                 # rax = n - 2
    # Vector loop processes 4 doubles (32 bytes) per iteration
    movq %rax, %r11
    shrq $2, %r11                 # r11 = vector_iterations = (n-2) / 4
    # Remainder elements
    andq $3, %rax                 # rax = scalar_remainder = (n-2) % 4

    # Base addresses for interior (index 1)
    leaq 8(%r12), %r8             # r8 = &A[1]
    leaq 8(%r13), %r9             # r9 = &B[1]
    # End address for vector loop (exclusive)
    leaq (%r8, %r11, 32), %r10    # r10 = &A[1] + vector_iterations*32

.L_tstep_loop:
    # ============================================================
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # ============================================================
    # Vectorized loop
    movq %r8, %rdi                # rdi = src_A cursor (&A[i])
    movq %r9, %rsi                # rsi = dst_B cursor (&B[i])

    testq %r11, %r11
    jz .L_vec_done_B

.L_vec_loop_B:
    # Load three overlapping vectors: A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%rdi), %ymm1       # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd (%rdi), %ymm2         # A[i],   A[i+1], A[i+2], A[i+3]
    vmovupd 8(%rdi), %ymm3        # A[i+1], A[i+2], A[i+3], A[i+4]

    vaddpd %ymm2, %ymm1, %ymm1    # ymm1 += ymm2
    vaddpd %ymm3, %ymm1, %ymm1    # ymm1 += ymm3
    vmulpd %ymm0, %ymm1, %ymm1    # ymm1 *= 1/3
    vmovupd %ymm1, (%rsi)         # store B[i..i+3]

    addq $32, %rdi
    addq $32, %rsi
    cmpq %r10, %rdi
    jne .L_vec_loop_B

.L_vec_done_B:
    # Scalar tail for B
    # rdi, rsi already at first unprocessed element
    # Limit: &A[n-1] (exclusive upper bound for i, since i < n-1)
    leaq -8(%r12, %r14, 8), %rax  # rax = &A[n-1]
    testq %rax, %rax              # dummy to avoid empty loop if rax==rdi? not needed.
.L_scalar_tail_B:
    cmpq %rax, %rdi
    jae .L_done_B
    vmovsd -8(%rdi), %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    jmp .L_scalar_tail_B

.L_done_B:
    # ============================================================
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # ============================================================
    # Vectorized loop (same structure, swap roles of A and B)
    movq %r9, %rdi                # rdi = src_B cursor (&B[i])
    movq %r8, %rsi                # rsi = dst_A cursor (&A[i])

    testq %r11, %r11
    jz .L_vec_done_A

.L_vec_loop_A:
    vmovupd -8(%rdi), %ymm1
    vmovupd (%rdi), %ymm2
    vmovupd 8(%rdi), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)

    addq $32, %rdi
    addq $32, %rsi
    cmpq %r10, %rdi
    jne .L_vec_loop_A

.L_vec_done_A:
    # Scalar tail for A
    leaq -8(%r13, %r14, 8), %rax  # rax = &B[n-1]
.L_scalar_tail_A:
    cmpq %rax, %rdi
    jae .L_done_A
    vmovsd -8(%rdi), %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    jmp .L_scalar_tail_A

.L_done_A:
    # Next time step
    decq %r15
    jnz .L_tstep_loop

.L_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
LC_inv3:
    .long 0x3e2aaaab  # 1.0/3.0 as float (0.33333334)
    .long 0
    .long 0
    .long 0
.size LC_inv3, 16

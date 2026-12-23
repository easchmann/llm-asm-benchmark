.file "jacobi1d.s"
.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load 1/3 as broadcast vector (for packed) and scalar (for tail)
    vbroadcastsd .LC0(%rip), %ymm14

    # Precompute:
    #   m = n - 2              (number of interior points)
    #   num_vec = m / 4        (number of 256-bit vectors, 4 doubles each)
    #   rem = m % 4
    movq %rsi, %r8            # r8 = n
    subq $2, %r8              # r8 = m
    movq %r8, %r9             # r9 = m
    andq $3, %r9              # r9 = rem
    movq %r8, %r10
    shrq $2, %r10             # r10 = num_vec

outer_loop:
    testq %rdi, %rdi
    jz .done

    # =========================
    # Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # =========================
    testq %r10, %r10
    jz .scalar_b

    # Vector loop: process 4 interior points at a time.
    # Pointers for the three overlapping loads and one store.
    leaq (%rdx), %rax         # left:   A+0
    leaq 8(%rdx), %rbx        # center: A+1
    leaq 16(%rdx), %r12       # right:  A+2
    leaq 8(%rcx), %r13        # dest:   B+1
    movq %r10, %r14           # counter = num_vec

.b_vec_loop:
    vmovupd (%rax), %ymm0     # A[i-1 .. i+2]
    vmovupd (%rbx), %ymm1     # A[i   .. i+3]
    vmovupd (%r12), %ymm2     # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)     # B[i .. i+3]

    addq $16, %rax
    addq $16, %rbx
    addq $16, %r12
    addq $16, %r13
    decq %r14
    jnz .b_vec_loop

.scalar_b:
    # Scalar tail for B
    leaq 1(,%r10,4), %rax     # i_start = 1 + 4*num_vec
    movq %rsi, %rbx
    subq $2, %rbx             # rbx = n-2
    cmpq %rax, %rbx
    jl .skip_b_scalar

    movq %rax, %r11           # i = i_start
.b_scalar_loop:
    movq %r11, %r15
    shlq $3, %r15             # offset = i*8
    vmovsd -8(%rdx,%r15), %xmm1   # A[i-1]
    vmovsd (%rdx,%r15), %xmm2      # A[i]
    vmovsd 8(%rdx,%r15), %xmm3     # A[i+1]
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd .LC0(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%rcx,%r15)      # B[i]
    incq %r11
    cmpq %rbx, %r11
    jle .b_scalar_loop
.skip_b_scalar:

    # =========================
    # Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # =========================
    testq %r10, %r10
    jz .scalar_a

    # Vector loop for A (same structure, but reading from B, writing to A)
    leaq (%rcx), %rax         # left:   B+0
    leaq 8(%rcx), %rbx        # center: B+1
    leaq 16(%rcx), %r12       # right:  B+2
    leaq 8(%rdx), %r13        # dest:   A+1
    movq %r10, %r14           # counter

.a_vec_loop:
    vmovupd (%rax), %ymm0     # B[i-1 .. i+2]
    vmovupd (%rbx), %ymm1     # B[i   .. i+3]
    vmovupd (%r12), %ymm2     # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)     # A[i .. i+3]

    addq $16, %rax
    addq $16, %rbx
    addq $16, %r12
    addq $16, %r13
    decq %r14
    jnz .a_vec_loop

.scalar_a:
    # Scalar tail for A
    leaq 1(,%r10,4), %rax     # i_start = 1 + 4*num_vec
    movq %rsi, %rbx
    subq $2, %rbx             # rbx = n-2
    cmpq %rax, %rbx
    jl .skip_a_scalar

    movq %rax, %r11
.a_scalar_loop:
    movq %r11, %r15
    shlq $3, %r15
    vmovsd -8(%rcx,%r15), %xmm1   # B[i-1]
    vmovsd (%rcx,%r15), %xmm2      # B[i]
    vmovsd 8(%rcx,%r15), %xmm3     # B[i+1]
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd .LC0(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r15)      # A[i]
    incq %r11
    cmpq %rbx, %r11
    jle .a_scalar_loop
.skip_a_scalar:

    decq %rdi
    jmp outer_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.LC0:
    .double 0.33333333333333333333

.size jacobi1d, .-jacobi1d

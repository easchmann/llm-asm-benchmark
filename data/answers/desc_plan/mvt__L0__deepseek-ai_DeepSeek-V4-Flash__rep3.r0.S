    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = x1
    movq %rdx, %r14        # r14 = x2
    movq %rcx, %r15        # r15 = y_1
    # r8 = y_2, r9 = A (will use directly)

    # Check for small n (n < 4) -> scalar path
    cmpq $4, %r12
    jl  scalar_all

    # --------------------------------------------
    # First loop: x1[i] += A[i*n+j] * y_1[j]
    # --------------------------------------------
    xorq %rbx, %rbx        # i = 0
.L1_outer:
    cmpq %r12, %rbx
    jge .L2_start

    # Compute row pointer: A + i*n*8
    movq %rbx, %rax
    imulq %r12, %rax       # i*n
    shlq $3, %rax          # *8
    leaq (%r9,%rax), %rcx  # rcx = A + i*n*8

    # Initialize x1[i] accumulator
    movq %r13, %rdx        # x1 pointer
    movq %rbx, %rax        # i
    shlq $3, %rax
    addq %rax, %rdx        # rdx = &x1[i]

    # Vector accumulation for j = 0,4,8...
    vxorpd %ymm0, %ymm0, %ymm0    # acc = 0
    xorq %rbp, %rbp        # j = 0

    # Check if we have at least 4 elements left
    movq %r12, %rax
    subq %rbp, %rax        # n - j
    cmpq $4, %rax
    jl  .L1_remainder

.L1_vec_loop:
    vmovupd (%rcx), %ymm1        # A[i*n+j..j+3]
    vmovupd (%r15,%rbp,8), %ymm2 # y_1[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $32, %rcx
    addq $4, %rbp
    movq %r12, %rax
    subq %rbp, %rax
    cmpq $4, %rax
    jge .L1_vec_loop

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = [sum0+sum1, sum2+sum3]
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = sum of all

    # Handle remainder (0-3 elements)
.L1_remainder:
    # scalar for remaining j
    movq %rbp, %rax        # j
.L1_rem_loop:
    cmpq %r12, %rax
    jge .L1_store

    movsd (%rcx), %xmm1    # A[i*n+j]
    mulsd (%r15,%rax,8), %xmm1  # * y_1[j]
    addsd %xmm1, %xmm0
    addq $8, %rcx
    incq %rax
    jmp .L1_rem_loop

.L1_store:
    # Add to x1[i]
    movsd (%rdx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)

    incq %rbx
    jmp .L1_outer

.L2_start:
    # --------------------------------------------
    # Second loop: x2[i] += A[j*n+i] * y_2[j]
    # --------------------------------------------
    xorq %rbx, %rbx        # i = 0
.L2_outer:
    cmpq %r12, %rbx
    jge .L_done

    # Compute x2[i] address
    movq %r14, %rdx        # x2 base
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdx        # rdx = &x2[i]

    # Load initial x2[i]
    movsd (%rdx), %xmm0

    # Inner loop over j: A[j*n+i] * y_2[j]
    xorq %rbp, %rbp        # j = 0
.L2_inner:
    cmpq %r12, %rbp
    jge .L2_store

    # Compute A[j*n+i] address
    movq %rbp, %rax
    imulq %r12, %rax       # j*n
    addq %rbx, %rax        # + i
    shlq $3, %rax
    movq %r9, %rcx
    addq %rax, %rcx        # rcx = &A[j*n+i]

    movsd (%rcx), %xmm1
    mulsd (%r8,%rbp,8), %xmm1  # * y_2[j]
    addsd %xmm1, %xmm0

    incq %rbp
    jmp .L2_inner

.L2_store:
    movsd %xmm0, (%rdx)    # store x2[i]

    incq %rbx
    jmp .L2_outer

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# Scalar path for n < 4
scalar_all:
    # x1 loop
    xorq %rbx, %rbx        # i = 0
.s1_outer:
    cmpq %r12, %rbx
    jge .s2_start
    movq %r13, %rdx
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdx        # &x1[i]
    movsd (%rdx), %xmm0    # initial value

    movq %rbx, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %rcx  # A row start

    xorq %rbp, %rbp        # j = 0
.s1_inner:
    cmpq %r12, %rbp
    jge .s1_store
    movsd (%rcx), %xmm1
    mulsd (%r15,%rbp,8), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rcx
    incq %rbp
    jmp .s1_inner
.s1_store:
    movsd %xmm0, (%rdx)
    incq %rbx
    jmp .s1_outer

.s2_start:
    # x2 loop
    xorq %rbx, %rbx        # i = 0
.s2_outer:
    cmpq %r12, %rbx
    jge .s_done
    movq %r14, %rdx
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdx        # &x2[i]
    movsd (%rdx), %xmm0

    xorq %rbp, %rbp        # j = 0
.s2_inner:
    cmpq %r12, %rbp
    jge .s2_store
    movq %rbp, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    shlq $3, %rax
    movq %r9, %rcx
    addq %rax, %rcx        # &A[j*n+i]
    movsd (%rcx), %xmm1
    mulsd (%r8,%rbp,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rbp
    jmp .s2_inner
.s2_store:
    movsd %xmm0, (%rdx)
    incq %rbx
    jmp .s2_outer

.s_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mvt, .-mvt

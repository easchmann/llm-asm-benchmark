.section .text
.globl syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store arguments 
    movq %rdi, %rbx        # rbx = n
    movq %rsi, %r12        # r12 = m
    movq %rdx, %r13        # r13 = C base
    movq %rcx, %r14        # r14 = A base
    vmovapd %xmm0, %xmm2   # xmm2 = alpha
    vmovapd %xmm1, %xmm3   # xmm3 = beta

    # Compute byte strides
    movq %rbx, %rax
    imulq $8, %rax         # rax = n*8
    movq %rax, %r10        # r10 = C row stride
    movq %r12, %rax
    imulq $8, %rax         # rax = m*8
    movq %rax, %r11        # r11 = A row stride

    # Initialize row loop
    xorl %esi, %esi        # esi = i = 0

.Lrow_loop:
    cmpq %rbx, %rsi
    jge .Ldone

    # Compute C row pointer: C + i*n*8
    movq %rsi, %rax
    imulq %r10, %rax
    addq %r13, %rax        # rax = &C[i][0]
    movq %rax, %r15        # r15 = C row base

    # Compute A row pointer: A + i*m*8
    movq %rsi, %rax
    imulq %r11, %rax
    addq %r14, %rax        # rax = &A[i][0]
    movq %rax, %rdi        # rdi = A[i] row pointer

    # Inner loop over columns j = 0..i
    xorl %ecx, %ecx        # ecx = j = 0

.Lcol_loop:
    cmpq %rsi, %rcx
    jg .Lnext_row

    # Compute A[j] row pointer = A_base + j*m*8
    movq %rcx, %rax
    imulq %r11, %rax
    addq %r14, %rax        # rax = &A[j][0]
    movq %rax, %r8         # r8 = A[j] row pointer

    # Initialize accumulators
    vxorpd %ymm4, %ymm4, %ymm4  # ymm4 = 0.0 (vector accumulator)
    vxorpd %xmm5, %xmm5, %xmm5  # xmm5 = 0.0 (scalar accumulator)

    # Vectorized k loop (step of 4)
    movq $0, %rdx          # k = 0
    movq %r12, %rax
    shrq $2, %rax          # rax = m/4 (vector iterations)

.Lvec_loop:
    cmpq %rax, %rdx
    jge .Lvec_done

    # Address of A[i][k]: rdi + k*32
    movq %rdx, %r9
    shlq $5, %r9
    addq %rdi, %r9
    vmovupd (%r9), %ymm6   # ymm6 = A[i][k..k+3]

    # Address of A[j][k]: r8 + k*32
    movq %rdx, %r9
    shlq $5, %r9
    addq %r8, %r9
    vmovupd (%r9), %ymm7   # ymm7 = A[j][k..k+3]

    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    incq %rdx
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal sum of ymm4 into xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, %xmm5, %xmm5

    # Handle remainder (m % 4)
    movq %r12, %rax
    andq $3, %rax          # rax = m % 4
    movq %rdx, %r9
    shlq $2, %r9           # r9 = vector_k*4
    movq %r9, %r10         # r10 = k (for scalar loop)
    movq %rax, %r11        # r11 = remainder count

.Lscalar_loop:
    testq %r11, %r11
    jle .Ldone_scalar

    # Load A[i][k] scalar
    movq %r10, %r9
    shlq $3, %r9
    addq %rdi, %r9
    vmovsd (%r9), %xmm6

    # Load A[j][k] scalar
    movq %r10, %r9
    shlq $3, %r9
    addq %r8, %r9
    vmovsd (%r9), %xmm7

    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    incq %r10
    decq %r11
    jmp .Lscalar_loop

.Ldone_scalar:
    # Compute C[i][j] pointer: r15 + j*8
    movq %rcx, %rax
    shlq $3, %rax
    addq %r15, %rax        # rax = &C[i][j]

    # Compute beta * C[i][j] + alpha * sum
    vmovsd (%rax), %xmm6         # xmm6 = C[i][j]
    vmulsd %xmm3, %xmm6, %xmm6  # xmm6 = beta * C[i][j]
    vmulsd %xmm2, %xmm5, %xmm7  # xmm7 = alpha * sum
    vaddsd %xmm7, %xmm6, %xmm6  # xmm6 = final result
    vmovsd %xmm6, (%rax)         # store result

    # Next column
    incq %rcx
    jmp .Lcol_loop

.Lnext_row:
    incq %rsi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk

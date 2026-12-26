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

    # Compute byte strides and store on stack to preserve
    movq %rbx, %rax
    imulq $8, %rax         # rax = n*8
    movq %rax, -8(%rsp)    # C row stride
    
    movq %r12, %rax
    imulq $8, %rax         # rax = m*8
    movq %rax, -16(%rsp)   # A row stride

    # Initialize row loop
    xorl %esi, %esi        # esi = i = 0

.Lrow_loop:
    cmpq %rbx, %rsi
    jge .Ldone

    # Compute C row pointer: C + i*n*8
    movq %rsi, %rax
    imulq -8(%rsp), %rax
    addq %r13, %rax        # rax = &C[i][0]
    movq %r15, %r15        # placeholder (will fix)
    # Store C row pointer in r9 (caller-saved, but we control usage)
    movq %rax, %r9

    # Compute A[i] row pointer: A + i*m*8
    movq %rsi, %rax
    imulq -16(%rsp), %rax
    addq %r14, %rax        # rax = &A[i][0]
    movq %rax, %rdi        # rdi = A[i] row pointer

    # Inner loop over columns j = 0..i
    xorl %ecx, %ecx        # ecx = j = 0

.Lcol_loop:
    cmpq %rsi, %rcx
    jg .Lnext_row

    # Compute A[j] row pointer = A_base + j*m*8
    movq %rcx, %rax
    imulq -16(%rsp), %rax
    addq %r14, %rax        # rax = &A[j][0]
    movq %rax, %r8         # r8 = A[j] row pointer

    # Initialize accumulators
    vxorpd %ymm4, %ymm4, %ymm4  # ymm4 = 0.0 (vector accumulator)
    vxorpd %xmm5, %xmm5, %xmm5  # xmm5 = 0.0 (scalar accumulator)

    # Vectorized k loop (step of 4)
    movq $0, %rdx          # k = 0 (vector index)
    movq %r12, %rax
    shrq $2, %rax          # rax = m/4 (number of vector iterations)

.Lvec_loop:
    cmpq %rax, %rdx
    jge .Lvec_done

    # Address of A[i][k]: rdi + k*32
    movq %rdx, %r10
    shlq $5, %r10
    addq %rdi, %r10
    vmovupd (%r10), %ymm6   # ymm6 = A[i][k..k+3]

    # Address of A[j][k]: r8 + k*32
    movq %rdx, %r10
    shlq $5, %r10
    addq %r8, %r10
    vmovupd (%r10), %ymm7   # ymm7 = A[j][k..k+3]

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
    andq $3, %rax          # rax = m % 4 (remainder count)
    
    # Starting k for scalar loop = vector_iters * 4
    movq %rdx, %r10        # r10 = vector_iters
    shlq $2, %r10          # r10 = vector_iters * 4
    
    # If remainder is zero, skip scalar loop
    testq %rax, %rax
    jz .Ldone_scalar
    
    movq %rax, %r11        # r11 = remainder count
    
    # Scalar loop over remaining k values
.Lscalar_loop:
    testq %r11, %r11
    jle .Ldone_scalar

    # Load A[i][k] scalar
    movq %r10, %r15
    shlq $3, %r15
    addq %rdi, %r15
    vmovsd (%r15), %xmm6

    # Load A[j][k] scalar
    movq %r10, %r15
    shlq $3, %r15
    addq %r8, %r15
    vmovsd (%r15), %xmm7

    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    incq %r10
    decq %r11
    jmp .Lscalar_loop

.Ldone_scalar:
    # Compute C[i][j] pointer: r9 + j*8
    movq %rcx, %rax
    shlq $3, %rax
    addq %r9, %rax        # rax = &C[i][j]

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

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

    # Store arguments and setup registers
    movq %rdi, %rbx        # rbx = n
    movq %rsi, %r12        # r12 = m
    movq %rdx, %r13        # r13 = C base
    movq %rcx, %r14        # r14 = A base
    vmovapd %xmm0, %xmm2   # xmm2 = alpha
    vmovapd %xmm1, %xmm3   # xmm3 = beta

    # Compute byte strides
    leaq (%rbx,%rbx,8), %rax    # rax = n * 8 * 2? Actually compute n*8 then double for row stride
    shlq $3, %rax               # rax = n * 8 (this is n*8, need to double for C stride)
    movq %rax, %r10             # r10 = n*8 (will be used as C row stride)
    leaq (%r12,%r12,8), %r11    # r11 = m*8
    shlq $3, %r11               # r11 = m*8 (this is m*8 correctly)
    
    # Actually, recompute:
    movq %rbx, %rax
    imulq $8, %rax              # rax = n*8
    movq %rax, %r10             # r10 = C row stride (n*8)
    movq %r12, %rax
    imulq $8, %rax              # rax = m*8
    movq %rax, %r11             # r11 = A row stride (m*8)

    # Initialize row loop counter
    xorl %esi, %esi             # esi = i = 0

.Lrow_loop:
    cmpq %rbx, %rsi             # i < n?
    jge .Ldone

    # Compute C row pointer: C + i*n*8
    movq %rsi, %rax
    imulq %r10, %rax            # rax = i * n * 8
    addq %r13, %rax             # rax = &C[i][0]
    movq %rax, %r15             # r15 = C row base pointer

    # Compute A row pointer: A + i*m*8
    movq %rsi, %rax
    imulq %r11, %rax            # rax = i * m * 8
    addq %r14, %rax             # rax = &A[i][0]
    movq %rax, %rdi             # rdi = A[i] row pointer

    # Inner loop over columns j = 0..i
    xorl %ecx, %ecx             # ecx = j = 0

.Lcol_loop:
    cmpq %rsi, %rcx             # j <= i?
    jg .Lnext_row

    # Compute address of C[i][j] = C_base + i*n*8 + j*8
    movq %rcx, %rax
    shlq $3, %rax               # rax = j*8
    addq %r15, %rax             # rax = &C[i][j]
    movq %rax, %r9              # r9 = pointer to C[i][j]

    # Compute A[j] row pointer = A_base + j*m*8
    movq %rcx, %rax
    imulq %r11, %rax            # rax = j*m*8
    addq %r14, %rax             # rax = &A[j][0]
    movq %rax, %r8              # r8 = A[j] row pointer

    # Initialize dot product accumulator
    vxorpd %ymm4, %ymm4, %ymm4  # ymm4 = 0.0 (vector accumulator)
    vxorpd %xmm5, %xmm5, %xmm5  # xmm5 = 0.0 (scalar accumulator)

    # Vectorized k loop (in steps of 4)
    movq $0, %rdx               # k = 0
    movq %r12, %rax
    shrq $2, %rax               # rax = m/4

.Lvec_loop:
    cmpq %rax, %rdx             # k < m/4?
    jge .Lvec_done

    # Load 4 doubles from A[i][k]
    movq %rdx, %rbp             # save k
    shlq $5, %rbp               # rbp = k*32 (4 doubles * 8 bytes)
    addq %rdi, %rbp             # rbp = &A[i][k]
    vmovupd (%rbp), %ymm6       # ymm6 = A[i][k..k+3]

    # Load 4 doubles from A[j][k]
    movq %rdx, %rbp
    shlq $5, %rbp               # rbp = k*32
    addq %r8, %rbp              # rbp = &A[j][k]
    vmovupd (%rbp), %ymm7       # ymm7 = A[j][k..k+3]

    # Multiply and add
    vmulpd %ymm7, %ymm6, %ymm6  # ymm6 = A[i][k] * A[j][k]
    vaddpd %ymm6, %ymm4, %ymm4  # ymm4 += product

    incq %rdx
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal sum of ymm4 into xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4   # xmm4 = low + high
    vhaddpd %xmm4, %xmm4, %xmm4  # xmm4[0] = sum of 2
    vmovsd %xmm4, %xmm5, %xmm5   # xmm5[0] = partial sum

    # Handle remainder (m % 4)
    movq %r12, %rax
    andq $3, %rax               # rax = m % 4
    movq %rax, %rbp             # save remainder count
    movq %rdx, %rbp             # k = number of vector iterations*4
    shlq $2, %rbp               # rbp = vector_k*4
    movq %r12, %rax
    subq %rbp, %rax             # rax = m - 4*floor(m/4) = remainder

.Lscalar_loop:
    testq %rax, %rax
    jle .Ldone_scalar

    # Load A[i][k] scalar
    movq %rbp, %r10
    shlq $3, %r10               # r10 = k*8
    addq %rdi, %r10
    vmovsd (%r10), %xmm6

    # Load A[j][k] scalar
    movq %rbp, %r10
    shlq $3, %r10
    addq %r8, %r10
    vmovsd (%r10), %xmm7

    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5

    incq %rbp
    decq %rax
    jmp .Lscalar_loop

.Ldone_scalar:
    # Compute beta * C[i][j] + alpha * sum
    vmovsd (%r9), %xmm6         # xmm6 = C[i][j]
    vmulsd %xmm3, %xmm6, %xmm6  # xmm6 = beta * C[i][j]
    vmulsd %xmm2, %xmm5, %xmm7  # xmm7 = alpha * sum
    vaddsd %xmm7, %xmm6, %xmm6  # xmm6 = final result
    vmovsd %xmm6, (%r9)         # store result

    # Next column
    incq %rcx
    jmp .Lcol_loop

.Lnext_row:
    # Advance A[i] pointer to next row: add m*8
    addq %r11, %rdi
    # Advance C row pointer: add n*8
    addq %r10, %r15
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

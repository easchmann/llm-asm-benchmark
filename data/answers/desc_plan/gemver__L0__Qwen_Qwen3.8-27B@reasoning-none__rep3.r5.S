.section .text
.globl gemver
.type gemver, @function

# Arguments (System V AMD64 ABI):
# rdi: n (long)
# xmm0: alpha (double)
# xmm1: beta (double)
# rsi: A (double*)
# rdx: u1 (double*)
# rcx: v1 (const double*)
# r8: u2 (double*)
# r9: v2 (const double*)
# [rsp+8]: w (double*)
# [rsp+16]: x (double*)
# [rsp+24]: y (const double*)
# [rsp+32]: z (const double*)

# Callee-saved registers to save:
# rbx, r12, r13, r14, r15, rbp

# Register Plan:
# rbx: n
# r12: A
# r13: u1
# r14: v1
# r15: u2
# rbp: v2
# rax: w
# rcx: x
# rdx: y
# rsi: z

# Volatile registers used for loops and temporaries:
# rdi, r8, r9, r10, r11
# xmm0: alpha, xmm1: beta
# xmm2-xmm15, ymm2-ymm15 for computations

gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = A
    movq    %rdx, %r13      # r13 = u1
    movq    %rcx, %r14      # r14 = v1
    movq    %r8,  %r15      # r15 = u2
    movq    %r9,  %rbp      # rbp = v2

    # Load stack arguments (adjust for 6 pushed registers = 48 bytes)
    movq    48(%rsp), %rax  # rax = w
    movq    56(%rsp), %rcx  # rcx = x
    movq    64(%rsp), %rdx  # rdx = y
    movq    72(%rsp), %rsi  # rsi = z

    # Check for n == 0
    testq   %rbx, %rbx
    jz      .L_done

    # ---------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    movq    $0, %rdi
.L_loop1_i:
    cmpq    %rdi, %rbx
    je      .L_loop1_done

    # Calculate A row pointer: r8 = A + i*n*8
    movq    %rdi, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8, 8), %r8

    # Pointers for v1, v2
    movq    %r14, %r9       # r9 = v1
    movq    %rbp, %r10      # r10 = v2
    leaq    (%rbp, %rbx, 8), %r11  # r11 = v2 end

    # Load u1[i] and u2[i] and broadcast to all lanes
    vmovddup (%r13, %rdi, 8), %ymm2
    vmovddup (%r15, %rdi, 8), %ymm3

.L_loop1_j_vec:
    # Check if we have at least 32 bytes (4 doubles) of v2 remaining
    leaq    32(%r10), %rax
    cmpq    %r11, %rax
    jb      .L_loop1_j_do_vec
    jmp     .L_loop1_j_scalar

.L_loop1_j_do_vec:
    # Load v1[4] and v2[4]
    vmovupd (%r9), %ymm4
    vmovupd (%r10), %ymm5

    # Compute: u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %ymm4, %ymm2, %ymm6
    vmulpd  %ymm5, %ymm3, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6

    # A[i][j] += result
    vmovupd (%r8), %ymm8
    vaddpd  %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%r8)

    # Advance pointers
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    jmp     .L_loop1_j_vec

.L_loop1_j_scalar:
    cmpq    %r10, %r11
    je      .L_loop1_i_next

    # Scalar tail
    vmovsd  (%r13, %rdi, 8), %xmm4
    vmovsd  (%r9), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r15, %rdi, 8), %xmm5
    vmovsd  (%r10), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5

    vaddsd  %xmm4, %xmm5, %xmm4

    vmovsd  (%r8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8)

    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    jmp     .L_loop1_j_scalar

.L_loop1_i_next:
    incq    %rdi
    jmp     .L_loop1_i

.L_loop1_done:
    # ---------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ---------------------------------------------------------
    movq    $0, %rdi
.L_loop2_i:
    cmpq    %rdi, %rbx
    je      .L_loop2_done

    # Check if we can process 4 columns
    leaq    4(%rdi), %r8
    cmpq    %r8, %rbx
    jae     .L_loop2_i_scalar

    # Vectorize 4 columns i, i+1, i+2, i+3
    vpxor   %ymm2, %ymm2, %ymm2  # Accumulator

    movq    $0, %r9  # j counter
.L_loop2_j_vec:
    cmpq    %r9, %rbx
    je      .L_loop2_j_vec_done

    # A row pointer for row j: A + j*n*8
    movq    %r9, %r10
    imulq   %rbx, %r10
    leaq    (%r12, %r10, 8), %r10

    # Element offset: i*8
    # A[j][i] is at r10 + i*8
    # We load 4 doubles starting at r10 + i*8
    vmovupd (%r10, %rdi, 8), %ymm3

    # Load y[j] and broadcast
    vmovddup (%rdx, %r9, 8), %ymm4

    # Multiply and accumulate
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm2

    incq    %r9
    jmp     .L_loop2_j_vec

.L_loop2_j_vec_done:
    # Multiply by beta (xmm1)
    vmovddup %xmm1, %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2

    # Load x[i..i+3]
    vmovupd (%rcx, %rdi, 8), %ymm3

    # Add
    vaddpd  %ymm3, %ymm2, %ymm3

    # Store
    vmovupd %ymm3, (%rcx, %rdi, 8)

    addq    $4, %rdi
    jmp     .L_loop2_i

.L_loop2_i_scalar:
    # Scalar handling for remaining i
    vpxor   %xmm2, %xmm2, %xmm2  # acc
    movq    $0, %r9  # j counter
.L_loop2_j_scalar:
    cmpq    %r9, %rbx
    je      .L_loop2_j_scalar_done

    # A row pointer for row j
    movq    %r9, %r10
    imulq   %rbx, %r10
    leaq    (%r12, %r10, 8), %r10

    # acc += A[j][i] * y[j]
    vmovsd  (%r10, %rdi, 8), %xmm3
    vmovsd  (%rdx, %r9, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2

    incq    %r9
    jmp     .L_loop2_j_scalar

.L_loop2_j_scalar_done:
    # x[i] += beta * acc
    vmulsd  %xmm1, %xmm2, %xmm3
    vmovsd  (%rcx, %rdi, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %rdi, 8)

    incq    %rdi
    jmp     .L_loop2_i

.L_loop2_done:
    # ---------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ---------------------------------------------------------
    movq    $0, %rdi
.L_loop3_i:
    cmpq    %rdi, %rbx
    je      .L_loop3_done

    leaq    4(%rdi), %r8
    cmpq    %r8, %rbx
    jae     .L_loop3_i_scalar

    vmovupd (%rcx, %rdi, 8), %ymm2
    vmovupd (%rsi, %rdi, 8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%rcx, %rdi, 8)

    addq    $4, %rdi
    jmp     .L_loop3_i

.L_loop3_i_scalar:
    vmovsd  (%rcx, %rdi, 8), %xmm2
    vmovsd  (%rsi, %rdi, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  %xmm2, (%rcx, %rdi, 8)

    incq    %rdi
    jmp     .L_loop3_i

.L_loop3_done:
    # ---------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ---------------------------------------------------------
    movq    $0, %rdi
.L_loop4_i:
    cmpq    %rdi, %rbx
    je      .L_loop4_done

    # A row pointer
    movq    %rdi, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8, 8), %r8

    # acc = 0
    vpxor   %xmm2, %xmm2, %xmm2

    movq    $0, %r9  # j counter
.L_loop4_j:
    cmpq    %r9, %rbx
    je      .L_loop4_j_done

    leaq    4(%r9), %r10
    cmpq    %r10, %rbx
    jae     .L_loop4_j_scalar

    # Load A[i][j..j+3]
    vmovupd (%r8, %r9, 8), %ymm3
    # Load x[j..j+3]
    vmovupd (%rcx, %r9, 8), %ymm4

    # Product
    vmulpd  %ymm3, %ymm4, %ymm5

    # Horizontal sum of ymm5
    # ymm5 = [p0, p1, p2, p3]
    vshufpd $0x11, %ymm5, %ymm6  # [p1, p0, p3, p2]
    vaddpd  %ymm5, %ymm6, %ymm6  # [p0+p1, p0+p1, p2+p3, p2+p3]

    # Combine high and low 128-bit parts
    # Low 128 of ymm6 is [S0, S0]
    # High 128 of ymm6 is [S1, S1]

    vmovupd %ymm6, %xmm7  # Takes low 128 bits
    vextractf128 $1, %ymm6, %xmm8  # xmm8 = high 128 of ymm6

    # Add low and high
    vaddpd  %xmm7, %xmm8, %xmm7  # xmm7 is [S0+S1, S0+S1]

    # Add to accumulator
    vaddsd  %xmm2, %xmm7, %xmm2  # Adds low 64-bit to acc

    addq    $4, %r9
    jmp     .L_loop4_j

.L_loop4_j_scalar:
    cmpq    %r9, %rbx
    je      .L_loop4_j_done

    # acc += A[i][j] * x[j]
    vmovsd  (%r8, %r9, 8), %xmm3
    vmovsd  (%rcx, %r9, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2

    incq    %r9
    jmp     .L_loop4_j_scalar

.L_loop4_j_done:
    # w[i] += alpha * acc
    vmulsd  %xmm0, %xmm2, %xmm3
    vmovsd  (%rax, %rdi, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax, %rdi, 8)

    incq    %rdi
    jmp     .L_loop4_i

.L_loop4_done:
.L_done:
    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver

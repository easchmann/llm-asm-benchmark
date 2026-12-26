    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # Stack: [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z

    # Store important values in callee-saved registers
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = A
    movq %rdx, %r13          # r13 = u1
    movq %rcx, %r14          # r14 = v1
    movq %r8, %r15           # r15 = u2
    movq %r9, %r10           # r10 = v2

    # Get stack arguments
    movq 16(%rbp), %r11      # r11 = w
    movq 24(%rbp), %r8       # r8 = x
    movq 32(%rbp), %r9       # r9 = y
    movq 40(%rbp), %rsi      # rsi = z

    # Save alpha and beta for later use
    vmovsd %xmm0, -8(%rbp)   # store alpha
    vmovsd %xmm1, -16(%rbp)  # store beta

    # Check if n == 0 (shouldn't happen per spec but safe)
    cmpq $0, %rbx
    jle .Ldone

    # ==================================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==================================================================
    # rbx = n, r12 = A, r13 = u1, r14 = v1, r15 = u2, r10 = v2

    xorq %rdi, %rdi          # rdi = i (outer loop counter)
.Lphase1_outer:
    cmpq %rbx, %rdi
    jge .Lphase1_done

    # Load u1[i] and u2[i]
    vmovsd (%r13,%rdi,8), %xmm8
    vmovsd (%r15,%rdi,8), %xmm9

    # Broadcast to 4 lanes
    vbroadcastsd %xmm8, %ymm10   # ymm10 = [u1[i], u1[i], u1[i], u1[i]]
    vbroadcastsd %xmm9, %ymm11   # ymm11 = [u2[i], u2[i], u2[i], u2[i]]

    # Compute row offset: (i*n)*8
    movq %rdi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx     # rdx = &A[i][0]

    # Inner loop over j in chunks of 4
    xorq %rcx, %rcx              # j = 0
    movq %rbx, %rax              # rax = n
    andq $-4, %rax               # rax = n & ~3 (vector count)
    cmpq $4, %rax
    jl .Lphase1_remainder

.Lphase1_vector:
    cmpq %rax, %rcx
    jge .Lphase1_remainder

    # Load v1[j..j+3] and v2[j..j+3]
    vmovupd (%r14,%rcx,8), %ymm0    # v1[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm1    # v2[j..j+3]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd %ymm0, %ymm10, %ymm2     # u1[i]*v1
    vmulpd %ymm1, %ymm11, %ymm3     # u2[i]*v2
    vaddpd %ymm3, %ymm2, %ymm4      # sum

    # Load A[i][j..j+3] and add
    vmovupd (%rdx,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%rdx,%rcx,8)

    addq $4, %rcx
    jmp .Lphase1_vector

.Lphase1_remainder:
    # Handle remaining elements scalar
.Lphase1_scalar_loop:
    cmpq %rbx, %rcx
    jge .Lphase1_next_i
    vmovsd (%r14,%rcx,8), %xmm0     # v1[j]
    vmovsd (%r10,%rcx,8), %xmm1     # v2[j]
    vmovsd (%rdx,%rcx,8), %xmm2     # A[i][j]

    vfmadd231sd %xmm0, %xmm8, %xmm2 # A += u1[i]*v1[j]
    vfmadd231sd %xmm1, %xmm9, %xmm2 # A += u2[i]*v2[j]
    vmovsd %xmm2, (%rdx,%rcx,8)
    incq %rcx
    jmp .Lphase1_scalar_loop

.Lphase1_next_i:
    incq %rdi
    jmp .Lphase1_outer

.Lphase1_done:

    # ==================================================================
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j] + z[i]
    # ==================================================================
    # We vectorize over i in chunks of 4
    # For each chunk of i, iterate over j and accumulate

    # Restore beta
    vmovsd -16(%rbp), %xmm0

    xorq %rdi, %rdi          # i chunk counter (i = 0,4,8,...)
.Lphase2_outer:
    cmpq %rbx, %rdi
    jge .Lphase2_done

    # Determine how many i's in this chunk (up to 4)
    movq %rbx, %rax
    subq %rdi, %rax          # remaining = n - i
    cmpq $4, %rax
    jl .Lphase2_tail

    # Process i, i+1, i+2, i+3
    vxorpd %ymm8, %ymm8, %ymm8  # accumulator = 0

    xorq %rcx, %rcx          # j counter
.Lphase2_vector_j:
    cmpq %rbx, %rcx
    jge .Lphase2_finish_j

    # Load y[j] and broadcast
    vmovsd (%r9,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Load A[j][i..i+3] - row j, columns i..i+3
    movq %rcx, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx    # &A[j][0]
    vmovupd (%rdx,%rdi,8), %ymm1 # A[j][i..i+3]

    vfmadd231pd %ymm1, %ymm0, %ymm8

    incq %rcx
    jmp .Lphase2_vector_j

.Lphase2_finish_j:
    # ymm8 = sum_j A[j][i..i+3] * y[j]
    # Multiply by beta and add to x[i..i+3]
    vbroadcastsd -16(%rbp), %ymm9   # beta
    vmulpd %ymm8, %ymm9, %ymm8      # beta*sum

    # Load x[i..i+3]
    vmovupd (%r8,%rdi,8), %ymm0
    vaddpd %ymm8, %ymm0, %ymm0
    # Add z[i..i+3]
    vmovupd (%rsi,%rdi,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi,8)

    addq $4, %rdi
    jmp .Lphase2_outer

.Lphase2_tail:
    # Handle remaining i (1-3 elements) scalar
.Lphase2_tail_loop:
    cmpq %rbx, %rdi
    jge .Lphase2_done

    vxorpd %xmm8, %xmm8, %xmm8  # sum = 0
    xorq %rcx, %rcx
.Lphase2_tail_j:
    cmpq %rbx, %rcx
    jge .Lphase2_tail_done_j
    vmovsd (%r9,%rcx,8), %xmm0   # y[j]
    movq %rcx, %rax
    imulq %rbx, %rax
    vmovsd (%r12,%rax,8,%rdi,8), %xmm1  # A[j][i]
    vfmadd231sd %xmm1, %xmm0, %xmm8
    incq %rcx
    jmp .Lphase2_tail_j
.Lphase2_tail_done_j:
    vmovsd -16(%rbp), %xmm0      # beta
    vmulsd %xmm8, %xmm0, %xmm8
    vmovsd (%r8,%rdi,8), %xmm0
    vaddsd %xmm8, %xmm0, %xmm0
    vmovsd (%rsi,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rdi,8)
    incq %rdi
    jmp .Lphase2_tail_loop

.Lphase2_done:

    # ==================================================================
    # Phase 3: w[i] += alpha * sum_j A[i][j] * x[j]
    # ==================================================================
    # Restore alpha
    vmovsd -8(%rbp), %xmm0

    xorq %rdi, %rdi          # i counter
.Lphase3_outer:
    cmpq %rbx, %rdi
    jge .Lphase3_done

    # Row pointer
    movq %rdi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rdx     # &A[i][0]

    vxorpd %ymm8, %ymm8, %ymm8  # accumulator = 0

    xorq %rcx, %rcx              # j counter
    movq %rbx, %rax
    andq $-4, %rax
    cmpq $4, %rax
    jl .Lphase3_remainder

.Lphase3_vector:
    cmpq %rax, %rcx
    jge .Lphase3_remainder

    vmovupd (%rdx,%rcx,8), %ymm0  # A[i][j..j+3]
    vmovupd (%r8,%rcx,8), %ymm1   # x[j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm8

    addq $4, %rcx
    jmp .Lphase3_vector

.Lphase3_remainder:
    # Handle remaining j scalar
.Lphase3_scalar_loop:
    cmpq %rbx, %rcx
    jge .Lphase3_finish_row
    vmovsd (%rdx,%rcx,8), %xmm0   # A[i][j]
    vmovsd (%r8,%rcx,8), %xmm1    # x[j]
    vfmadd231sd %xmm1, %xmm0, %xmm8
    incq %rcx
    jmp .Lphase3_scalar_loop

.Lphase3_finish_row:
    # Horizontal sum of ymm8: add 4 lanes
    vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm0, %xmm8, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum in low 64-bit

    # Multiply by alpha and add to w[i]
    vmovsd -8(%rbp), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vmovsd (%r11,%rdi,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r11,%rdi,8)

    incq %rdi
    jmp .Lphase3_outer

.Lphase3_done:

.Ldone:
    # Restore callee-saved registers and return
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size gemver, .-gemver

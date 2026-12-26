.section .text
.globl bicg
.type bicg, @function
bicg:
    # Save callee-saved registers
    pushq   %r15                    # i (row index)
    movq    16(%rsp), %r11          # r (7th argument, after return address and r15)
    pushq   %rbx                    # will hold m_vec (m/4) and remainder counter
    pushq   %r12                    # will hold m_rem (m%4)

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r11 = r

    # Compute m_vec = m/4 (number of vector iterations) and m_rem = m%4
    movq    %rdi, %rbx
    shrq    $2, %rbx                # rbx = m/4
    movq    %rdi, %r12
    andq    $3, %r12                # r12 = m%4

    # Zero out s array (length m)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xorq    %rax, %rax              # rax = byte offset
    testq   %rbx, %rbx
    jz      .zero_rem
.zero_vec_loop:
    vmovupd %ymm0, (%rcx, %rax)     # store 4 zeros (32 bytes)
    addq    $32, %rax
    decq    %rbx
    jnz     .zero_vec_loop
.zero_rem:
    testq   %r12, %r12
    jz      .zero_done
.zero_scalar_loop:
    movq    $0, (%rcx, %rax)        # store one zero (8 bytes)
    addq    $8, %rax
    decq    %r12
    jnz     .zero_scalar_loop
.zero_done:

    # Main row loop
    xorq    %r15, %r15              # i = 0
.row_loop:
    cmpq    %rsi, %r15              # compare i with n
    jge     .row_done

    # Compute row pointer: A + i * m * 8
    movq    %r15, %rax
    imulq   %rdi, %rax              # rax = i * m
    leaq    (%rdx, %rax, 8), %r10   # r10 = row_ptr = A + i*m*8

    # Load r[i] and broadcast to ymm1
    vmovsd  (%r11, %r15, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = [r_i, r_i, r_i, r_i]

    # Initialize dot product accumulator (vector)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0

    # Vectorized column loop (step 4)
    movq    %rdi, %rbx
    shrq    $2, %rbx                # rbx = m/4 (vector iteration count)
    xorq    %rax, %rax              # rax = byte offset
    testq   %rbx, %rbx
    jz      .col_rem

.col_vec_loop:
    # Load A[i][j:j+4]
    vmovupd (%r10, %rax), %ymm2
    # Load p[j:j+4]
    vmovupd (%r9, %rax), %ymm3
    # Multiply and accumulate dot product: ymm0 += ymm2 * ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Load s[j:j+4]
    vmovupd (%rcx, %rax), %ymm4
    # Compute r_i * A_vec
    vmulpd  %ymm1, %ymm2, %ymm5
    # Update s: s_vec += r_i * A_vec
    vaddpd  %ymm5, %ymm4, %ymm4
    # Store s[j:j+4]
    vmovupd %ymm4, (%rcx, %rax)

    addq    $32, %rax               # advance by 4 doubles (32 bytes)
    decq    %rbx
    jnz     .col_vec_loop

.col_rem:
    # Handle remainder elements (m % 4)
    testq   %r12, %r12
    jz      .dot_store

    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = scalar dot accumulator
    movq    %r12, %rbx              # rbx = remainder count
.rem_loop:
    # Load A element
    vmovsd  (%r10, %rax), %xmm2
    # Load p element
    vmovsd  (%r9, %rax), %xmm3
    # Scalar multiply-accumulate for dot
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    # Load s element
    vmovsd  (%rcx, %rax), %xmm6
    # Compute r_i * A_element (r_i is in xmm1, the low lane of ymm1)
    vmulsd  %xmm1, %xmm2, %xmm7
    # Update s
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx, %rax)

    addq    $8, %rax                # advance by 1 double (8 bytes)
    decq    %rbx
    jnz     .rem_loop

    # Add scalar dot remainder to vector accumulator (low lane)
    vextractf128 $0, %ymm0, %xmm6   # xmm6 = low 128 bits of ymm0
    vaddsd  %xmm5, %xmm6, %xmm6
    vinsertf128 $0, %xmm6, %ymm0, %ymm0

.dot_store:
    # Horizontal sum of ymm0 to get q[i]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd: xmm0[63:0] = sum of all 4 elements
    vmovsd  %xmm0, (%r8, %r15, 8)   # store q[i]

    incq    %r15                    # i++
    jmp     .row_loop

.row_done:
    popq    %r12
    popq    %rbx
    popq    %r15
    ret
.size bicg, .-bicg

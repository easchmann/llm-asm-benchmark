.globl bicg
.type bicg, @function
bicg:
    pushq   %r15                    # Save callee-saved register r15 (used for row index i)
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+16] = r (after push r15, r is at 24(%rsp))
    movq    24(%rsp), %r11          # r11 = r base address

    # Zero out s array (length m)
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    movq    %rdi, %rax              # rax = m
    shrq    $2, %rax                # rax = m/4 (number of 256-bit stores)
    xorq    %rbx, %rbx              # rbx = vector index
.zero_vec_loop:
    cmpq    %rax, %rbx
    jge     .zero_rem
    vmovupd %ymm0, (%rcx, %rbx, 32) # store 4 zeros
    incq    %rbx
    jmp     .zero_vec_loop
.zero_rem:
    movq    %rdi, %rax
    andq    $3, %rax                # rax = m % 4
    jz      .zero_done
    leaq    (%rcx, %rbx, 32), %r10  # r10 = address of first remainder element
    xorq    %rbx, %rbx
.zero_scalar_loop:
    cmpq    %rax, %rbx
    jge     .zero_done
    movq    $0, (%r10, %rbx, 8)
    incq    %rbx
    jmp     .zero_scalar_loop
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
    movq    %rdi, %rax
    shrq    $2, %rax                # rax = m/4
    xorq    %rbx, %rbx              # rbx = vector index
.col_vec_loop:
    cmpq    %rax, %rbx
    jge     .col_rem

    # Load A[i][j:j+4]
    vmovupd (%r10, %rbx, 32), %ymm2
    # Load p[j:j+4]
    vmovupd (%r9, %rbx, 32), %ymm3
    # Multiply and accumulate dot product: ymm0 += ymm2 * ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Load s[j:j+4]
    vmovupd (%rcx, %rbx, 32), %ymm4
    # Compute r_i * A_vec
    vmulpd  %ymm1, %ymm2, %ymm5
    # Update s: s_vec += r_i * A_vec
    vaddpd  %ymm5, %ymm4, %ymm4
    # Store s[j:j+4]
    vmovupd %ymm4, (%rcx, %rbx, 32)

    incq    %rbx
    jmp     .col_vec_loop

.col_rem:
    # Handle remainder elements (m % 4)
    movq    %rdi, %rax
    andq    $3, %rax                # rax = remainder count
    jz      .dot_store

    # Prepare for scalar remainder loop
    movq    %rbx, %rax              # rax = vector index
    shlq    $2, %rax                # rax = element index (vector_index * 4)
    movq    %rdi, %rbx
    andq    $3, %rbx                # rbx = remainder count
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = scalar dot accumulator

.rem_loop:
    # Load A element
    vmovsd  (%r10, %rax, 8), %xmm2
    # Load p element
    vmovsd  (%r9, %rax, 8), %xmm3
    # Scalar multiply-accumulate for dot
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    # Load s element
    vmovsd  (%rcx, %rax, 8), %xmm6
    # Compute r_i * A_element (r_i is in xmm1, the low lane of ymm1)
    vmulsd  %xmm1, %xmm2, %xmm7
    # Update s
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx, %rax, 8)

    incq    %rax
    decq    %rbx
    jnz     .rem_loop

    # Add scalar dot remainder to vector accumulator (low lane)
    vextractf128 $0, %ymm0, %xmm6   # xmm6 = low 128 bits of ymm0
    vaddsd  %xmm5, %xmm6, %xmm6
    vinsertf128 $0, %xmm6, %ymm0, %ymm0

.dot_store:
    # Horizontal sum of ymm0 to get q[i]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low + high
    vhaddpd %xmm0, %xmm0, %xmm0     # hadd: xmm0[63:0] = sum of all 4 elements
    vmovsd  %xmm0, (%r8, %r15, 8)   # store q[i]

    incq    %r15                    # i++
    jmp     .row_loop

.row_done:
    popq    %r15
    ret
.size bicg, .-bicg

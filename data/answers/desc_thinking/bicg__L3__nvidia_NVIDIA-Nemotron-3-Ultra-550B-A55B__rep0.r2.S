.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing callee-saved registers
    movq    8(%rsp), %r11           # r vector

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved registers for preservation
    movq    %rdi, %r12              # m (columns)
    movq    %rsi, %r13              # n (rows)
    movq    %rdx, %rbp              # A matrix (base)
    movq    %rcx, %r14              # s vector (output, length m)
    movq    %r8,  %r15              # q vector (output, length n)
    movq    %r9,  %r10              # p vector (input, length m)
    # r is already in %r11

    # ------------------------------------------------------------
    # Zero the s vector (length m) using vector stores
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    movq    %r12, %rax
    shrq    $2, %rax                # vec_count = m / 4
    testq   %rax, %rax
    jz      .Lzero_scalar
    xorq    %rdx, %rdx              # index = 0
.Lzero_vec:
    vmovupd %ymm0, (%r14, %rdx, 8)  # store 4 zeros
    addq    $4, %rdx
    decq    %rax
    jnz     .Lzero_vec
.Lzero_scalar:
    movq    %r12, %rax
    andq    $3, %rax                # remainder = m % 4
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero_scalar_loop:
    vmovsd  %xmm0, (%r14, %rdx, 8)  # store scalar zero
    addq    $1, %rdx
    decq    %rax
    jnz     .Lzero_scalar_loop
.Lzero_done:

    # ------------------------------------------------------------
    # Precompute constants for the row loop
    # ------------------------------------------------------------
    movq    %r12, %r8
    shrq    $2, %r8                 # %r8 = vec_count = m / 4
    leaq    (,%r8,4), %rdi          # %rdi = vec_end = vec_count * 4 (element index)
    movq    %r12, %r9
    andq    $3, %r9                 # %r9 = remainder = m % 4
    movq    %r12, %rsi
    shlq    $3, %rsi                # %rsi = row_stride = m * 8 (bytes)
    movq    %rbp, %rdx              # %rdx = current row pointer (starts at A)

    # ------------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %rbx, %rbx              # i = 0
.Lrow_loop:
    cmpq    %r13, %rbx
    jge     .Lrow_done

    # Load r[i] and broadcast to ymm5
    vmovsd  (%r11, %rbx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm5       # ymm5 = r_i

    # Initialize q_i accumulator (ymm1)
    vxorpd  %ymm1, %ymm1, %ymm1

    # --------------------------------------------------------
    # Vectorized inner loop over columns (chunks of 4)
    # --------------------------------------------------------
    xorq    %rcx, %rcx              # element index = 0
    testq   %r8, %r8
    jz      .Lvec_done
.Lvec_loop:
    vmovupd (%rdx, %rcx, 8), %ymm2          # load A chunk
    vmovupd (%r10, %rcx, 8), %ymm3          # load p chunk

    # q_acc += A * p
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # s += r_i * A
    vmovupd (%r14, %rcx, 8), %ymm6          # load s chunk
    vmulpd  %ymm2, %ymm5, %ymm4             # reuse ymm4 for product
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r14, %rcx, 8)          # store s chunk

    addq    $4, %rcx
    cmpq    %rdi, %rcx
    jne     .Lvec_loop
.Lvec_done:

    # --------------------------------------------------------
    # Horizontal sum of ymm1 (q_i vector accumulator) -> xmm1
    # --------------------------------------------------------
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # --------------------------------------------------------
    # Scalar remainder loop for columns (if m % 4 != 0)
    # --------------------------------------------------------
    testq   %r9, %r9
    jz      .Lscalar_done
    movq    %rdi, %rax              # %rax = vec_end (base index for remainder)
    movq    %r9, %rcx               # remainder count
.Lscalar_loop:
    # q_i += A * p
    vmovsd  (%rdx, %rax, 8), %xmm2          # A
    vmovsd  (%r10, %rax, 8), %xmm3          # p
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    # s += r_i * A
    vmovsd  (%r14, %rax, 8), %xmm2          # s
    vmovsd  (%rdx, %rax, 8), %xmm3          # A
    vmulsd  %xmm0, %xmm3, %xmm3             # r_i * A
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %rax, 8)          # store s

    addq    $1, %rax
    decq    %rcx
    jnz     .Lscalar_loop
.Lscalar_done:

    # Store q_i to q[i]
    vmovsd  %xmm1, (%r15, %rbx, 8)

    # Advance to next row
    addq    %rsi, %rdx              # row_ptr += row_stride
    incq    %rbx
    jmp     .Lrow_loop
.Lrow_done:

    # ------------------------------------------------------------
    # Restore callee-saved registers and return
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg

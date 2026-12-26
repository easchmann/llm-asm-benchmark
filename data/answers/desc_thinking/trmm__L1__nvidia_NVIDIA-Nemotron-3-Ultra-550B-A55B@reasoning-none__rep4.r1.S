.file   "trmm.S"
.text
.globl  trmm
.type   trmm, @function
trmm:
    # System V AMD64 ABI calling convention:
    # RDI = m (long)
    # RSI = n (long)
    # XMM0 = alpha (double)
    # RDX = A (const double *)
    # RCX = B (double *)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers for preservation across loops
    movq    %rdi, %rbp        # m
    movq    %rsi, %rbx        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B
    # alpha remains in %xmm0

    # Early exit if m <= 0 or n <= 0 (problem states m,n >= 1, but safe)
    testq   %rbp, %rbp
    jle     .Lfunc_exit
    testq   %rbx, %rbx
    jle     .Lfunc_exit

    # Precompute constant strides (in bytes)
    movq    %rbp, %r14
    imulq   $8, %r14          # %r14 = m_stride = m * 8
    movq    %rbx, %r15
    imulq   $8, %r15          # %r15 = n_stride = n * 8

    # Outer loop: i from m-1 down to 0
    movq    %rbp, %rax
    decq    %rax              # %rax = i = m - 1
    jmp     .Louter_loop_check

.Louter_loop_body:
    # %rax = i
    movq    %rax, %r8         # %r8 = i (preserve i)

    # Compute i_stride = i * 8
    movq    %r8, %r9
    shlq    $3, %r9           # %r9 = i_stride

    # Compute base pointer for B[i] = B + i * n_stride
    movq    %r8, %r10
    imulq   %r15, %r10        # %r10 = i * n_stride
    leaq    (%r13, %r10), %r10 # %r10 = &B[i][0]

    # ---------------------------------------------------------
    # Vectorized chunk: process 4 columns at a time (j = 0, 4, 8...)
    # ---------------------------------------------------------
    movq    %rbx, %r11
    shrq    $2, %r11          # %r11 = n / 4 (number of 4-column chunks)
    testq   %r11, %r11
    jz      .Lremainder_cols  # Skip if n < 4

    xorq    %rcx, %rcx        # %rcx = chunk index (0 .. n/4 - 1)

.Lvec4_loop:
    # Byte offset for this chunk: j_byte = chunk * 32
    movq    %rcx, %rdx
    shlq    $5, %rdx          # %rdx = j_byte

    # Load B[i][j..j+3] into xmm1..xmm4
    vmovsd  (%r10, %rdx), %xmm1
    vmovsd  8(%r10, %rdx), %xmm2
    vmovsd  16(%r10, %rdx), %xmm3
    vmovsd  24(%r10, %rdx), %xmm4

    # Accumulators for the 4 columns
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8

    # Inner loop: k from i+1 to m-1
    leaq    1(%r8), %rsi      # %rsi = k = i + 1
    cmpq    %rbp, %rsi
    jge     .Lvec4_store      # Skip inner loop if i == m-1

.Lk_loop_vec4:
    # Load A[k][i] (scalar, used for all 4 columns)
    # Address = A + k * m_stride + i_stride
    movq    %rsi, %rax
    imulq   %r14, %rax        # k * m_stride
    addq    %r9, %rax         # + i_stride
    vmovsd  (%r12, %rax), %xmm9   # %xmm9 = A[k][i]

    # Load B[k][j..j+3]
    # Address = B + k * n_stride + j_byte
    movq    %rsi, %rax
    imulq   %r15, %rax        # k * n_stride
    leaq    (%r13, %rax), %rax # %rax = &B[k][0]

    vmovsd  (%rax, %rdx), %xmm10
    vmovsd  8(%rax, %rdx), %xmm11
    vmovsd  16(%rax, %rdx), %xmm12
    vmovsd  24(%rax, %rdx), %xmm13

    # Accumulate: acc += A[k][i] * B[k][j]
    vmulsd  %xmm10, %xmm9, %xmm10
    vaddsd  %xmm10, %xmm5, %xmm5
    vmulsd  %xmm11, %xmm9, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm9, %xmm12
    vaddsd  %xmm12, %xmm7, %xmm7
    vmulsd  %xmm13, %xmm9, %xmm13
    vaddsd  %xmm13, %xmm8, %xmm8

    incq    %rsi
    cmpq    %rbp, %rsi
    jl      .Lk_loop_vec4

.Lvec4_store:
    # Finalize: B[i][j] = alpha * (B[i][j] + sum)
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm8, %xmm4, %xmm4

    vmulsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm4, %xmm4

    vmovsd  %xmm1, (%r10, %rdx)
    vmovsd  %xmm2, 8(%r10, %rdx)
    vmovsd  %xmm3, 16(%r10, %rdx)
    vmovsd  %xmm4, 24(%r10, %rdx)

    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Lvec4_loop

    # ---------------------------------------------------------
    # Remainder columns: process remaining 1, 2, or 3 columns
    # ---------------------------------------------------------
.Lremainder_cols:
    movq    %rbx, %rcx
    andq    $3, %rcx          # %rcx = n % 4
    testq   %rcx, %rcx
    jz      .Lnext_i          # No remainder

    # Start byte offset for remainder columns
    movq    %rbx, %r11
    subq    %rcx, %r11        # %r11 = n - rem
    shlq    $3, %r11          # %r11 = j_byte_start

    movq    %rcx, %rdx        # %rdx = remainder counter (1..3)

.Lrem_loop:
    # Load B[i][j]
    vmovsd  (%r10, %r11), %xmm1

    vxorpd  %xmm5, %xmm5, %xmm5   # Accumulator

    # Inner loop k = i+1 .. m-1
    leaq    1(%r8), %rsi
    cmpq    %rbp, %rsi
    jge     .Lrem_store

.Lk_loop_rem:
    # Load A[k][i]
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    vmovsd  (%r12, %rax), %xmm9

    # Load B[k][j]
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r13, %rax), %rax
    vmovsd  (%rax, %r11), %xmm10

    # Accumulate
    vmulsd  %xmm10, %xmm9, %xmm10
    vaddsd  %xmm10, %xmm5, %xmm5

    incq    %rsi
    cmpq    %rbp, %rsi
    jl      .Lk_loop_rem

.Lrem_store:
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %r11)

    addq    $8, %r11
    decq    %rdx
    jnz     .Lrem_loop

.Lnext_i:
    # Decrement i and loop
    decq    %rax
    jns     .Louter_loop_body

.Louter_loop_check:
    # Entry point for outer loop (handles m=1 case where rax=0 initially)
    testq   %rax, %rax
    jns     .Louter_loop_body

.Lfunc_exit:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   trmm, .-trmm

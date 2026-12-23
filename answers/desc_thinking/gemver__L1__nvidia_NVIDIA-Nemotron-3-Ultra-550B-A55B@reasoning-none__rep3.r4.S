.text
.globl gemver
.type gemver, @function
gemver:
    # void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
    # Registers on entry (System V AMD64 ABI):
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    # Stack (relative to RSP on entry): [RSP+8]=w, [RSP+16]=x, [RSP+24]=y, [RSP+32]=z

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- Register Assignment (Callee Saved) ---
    # R15 = n
    # R14 = A
    # R13 = u1
    # R12 = v1
    # RBX = u2
    # RBP = v2 (overwrite frame pointer, saved on stack)
    # XMM13 = alpha
    # XMM14 = beta
    # Stack args (relative to RBP):
    # 16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z

    movq    %rdi, %r15          # n
    vmovsd  %xmm0, %xmm13       # alpha
    vmovsd  %xmm1, %xmm14       # beta
    movq    %rsi, %r14          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r12          # v1
    movq    %r8,  %rbx          # u2
    movq    %r9,  %rbp          # v2 (RBP used as GP register)

    movq    16(%rbp), %r8       # w
    movq    24(%rbp), %r9       # x
    movq    32(%rbp), %r10      # y
    movq    40(%rbp), %r11      # z

    testq   %r15, %r15
    jle     .Lend

    # Precompute row_stride = n * 8 (bytes per row)
    movq    %r15, %rdi
    salq    $3, %rdi                  # rdi = n * 8 (row_stride in bytes)

    # ================================================================
    # Kernel 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # A is row-major: A[i*n + j]
    # Vectorized over j (columns) with AVX2 (4 doubles per iter)
    # ================================================================
    xorq    %rax, %rax                  # i = 0
.Li_loop_k1:
    vmovsd  (%r13,%rax,8), %xmm0        # u1[i]
    vmovsd  (%rbx,%rax,8), %xmm1        # u2[i]
    vbroadcastsd %xmm0, %ymm2           # Broadcast u1[i] to 4 lanes
    vbroadcastsd %xmm1, %ymm3           # Broadcast u2[i] to 4 lanes

    xorq    %rcx, %rcx                  # j = 0
.Lj_loop_k1_vec:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k1_scalar

    # Check remaining elements for vector loop (need 4)
    movq    %r15, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lj_loop_k1_scalar

    # Address for A[i][j]: A + i*row_stride + j*8
    # r14 = A, rdi = row_stride, rax = i, rcx = j
    leaq    (%r14,%rax,8), %rdx         # %rdx = A + i*8
    imulq   %rdi, %rdx                  # %rdx = (A + i*8) * row_stride? NO.
    # Correct addressing: A + i*row_stride + j*8
    # Use lea with base A, index i, scale row_stride? Scale must be 1,2,4,8.
    # row_stride is arbitrary (n*8). Cannot use as scale factor.
    # Compute base_row = A + i * row_stride using MUL or shift/add.
    # Since row_stride = n*8, and n in r15.
    # leaq (%r14, %rax, 8) -> A + i*8. Not row_stride.
    # We need A + i * (n*8).
    # Use imul: movq %r15, %rdx; imulq %rax, %rdx; salq $3, %rdx; addq %r14, %rdx.
    # But inside inner loop (over i), we can compute base_row once per i.
    # Move base_row calc outside j loop.
    jmp .Lj_loop_k1_vec_check # Placeholder, will restructure

.Lj_loop_k1_scalar:
    cmpq    %r15, %rcx
    jge     .Li_loop_k1_next
    # Scalar fallback addressing
    movq    %r15, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    addq    %r14, %rdx                  # %rdx = A + i*row_stride
    vmovsd  (%r12,%rcx,8), %xmm0        # v1[j]
    vmovsd  (%rbp,%rcx,8), %xmm1        # v2[j]
    vmulsd  %xmm2, %xmm0, %xmm0         # u1[i]*v1[j] (xmm2 has u1[i] broadcast low)
    vmulsd  %xmm3, %xmm1, %xmm1         # u2[i]*v2[j] (xmm3 has u2[i] broadcast low)
    vaddsd  %xmm1, %xmm0, %xmm0         # sum
    vaddsd  (%rdx,%rcx,8), %xmm0, %xmm0 # + A[i][j]
    vmovsd  %xmm0, (%rdx,%rcx,8)        # Store
    incq    %rcx
    jmp     .Lj_loop_k1_scalar

.Li_loop_k1_next:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Li_loop_k1

    # --- Restructured Kernel 1 with correct addressing ---
    # Move base_row calculation outside j loop.
    jmp .Lk1_restart

.Lk1_restart:
    xorq    %rax, %rax                  # i = 0
.Li_loop_k1_fixed:
    vmovsd  (%r13,%rax,8), %xmm0        # u1[i]
    vmovsd  (%rbx,%rax,8), %xmm1        # u2[i]
    vbroadcastsd %xmm0, %ymm2           # Broadcast u1[i] to 4 lanes
    vbroadcastsd %xmm1, %ymm3           # Broadcast u2[i] to 4 lanes

    # Compute base_row = A + i * row_stride
    movq    %r15, %rdx                  # n
    imulq   %rax, %rdx                  # i * n
    salq    $3, %rdx                    # i * n * 8 = i * row_stride
    addq    %r14, %rdx                  # %rdx = base_row = A + i*row_stride

    xorq    %rcx, %rcx                  # j = 0
.Lj_loop_k1_vec_fixed:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k1_scalar_fixed

    movq    %r15, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jl      .Lj_loop_k1_scalar_fixed

    vmovupd (%r12,%rcx,8), %ymm0        # v1[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm1        # v2[j..j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm4     # ymm4 = u1[i]*v1
    vfmadd231pd %ymm3, %ymm1, %ymm4     # ymm4 += u2[i]*v2
    vaddpd  (%rdx,%rcx,8), %ymm4, %ymm4 # ymm4 += A[i][j..j+3]
    vmovupd %ymm4, (%rdx,%rcx,8)        # Store A[i][j..j+3]

    addq    $4, %rcx
    jmp     .Lj_loop_k1_vec_fixed

.Lj_loop_k1_scalar_fixed:
    cmpq    %r15, %rcx
    jge     .Li_loop_k1_next_fixed
    vmovsd  (%r12,%rcx,8), %xmm0        # v1[j]
    vmovsd  (%rbp,%rcx,8), %xmm1        # v2[j]
    vmulsd  %xmm2, %xmm0, %xmm0         # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm1, %xmm1         # u2[i]*v2[j]
    vaddsd  %xmm1, %xmm0, %xmm0         # sum
    vaddsd  (%rdx,%rcx,8), %xmm0, %xmm0 # + A[i][j]
    vmovsd  %xmm0, (%rdx,%rcx,8)        # Store
    incq    %rcx
    jmp     .Lj_loop_k1_scalar_fixed

.Li_loop_k1_next_fixed:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Li_loop_k1_fixed

    # ================================================================
    # Kernel 2: x[i] += beta * sum_j (A[j][i] * y[j])
    # Access A column-wise (strided). Vectorize over j (rows) with AVX2.
    # Accumulate 4 partial sums for x[i], x[i+1], x[i+2], x[i+3] (SIMD width).
    # ================================================================
    xorq    %rax, %rax                  # i = 0
.Li_loop_k2:
    cmpq    %r15, %rax
    jge     .Lk2_done

    vxorpd  %ymm0, %ymm0, %ymm0         # Accumulator for 4 x elements
    xorq    %rcx, %rcx                  # j = 0

.Lj_loop_k2_vec:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k2_scalar

    movq    %r15, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lj_loop_k2_scalar

    # Load y[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm1        # y[j..j+3]

    # Load A[j][i..i+3] (4 consecutive columns in row j)
    # Address: A + j*row_stride + i*8
    movq    %r15, %rsi                  # n
    imulq   %rcx, %rsi                  # j * n
    salq    $3, %rsi                    # j * row_stride
    addq    %r14, %rsi                  # %rsi = A + j*row_stride
    vmovupd (%rsi,%rax,8), %ymm2        # Load A[j][i..i+3] (rax=i, scale 8)

    vmulpd  %ymm1, %ymm2, %ymm2         # ymm2 = A * y
    vaddpd  %ymm2, %ymm0, %ymm0         # Accumulate

    addq    $4, %rcx
    jmp     .Lj_loop_k2_vec

.Lj_loop_k2_scalar:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k2_end
    # Scalar remainder for j loop
    vmovsd  (%r10,%rcx,8), %xmm1        # y[j]
    movq    %r15, %rsi
    imulq   %rcx, %rsi
    salq    $3, %rsi
    addq    %r14, %rsi                  # %rsi = A + j*row_stride
    vmovsd  (%rsi,%rax,8), %xmm2        # A[j][i]
    vmulsd  %xmm1, %xmm2, %xmm2         # A * y
    vaddsd  %xmm2, %xmm0, %xmm0         # Accumulate to low lane of ymm0
    incq    %rcx
    jmp     .Lj_loop_k2_scalar

.Lj_loop_k2_end:
    # Multiply sum by beta
    vbroadcastsd %xmm14, %ymm1          # Broadcast beta
    vmulpd  %ymm1, %ymm0, %ymm0         # ymm0 *= beta

    # Add to x[i..i+3]
    vaddpd  (%r9,%rax,8), %ymm0, %ymm0  # ymm0 += x[i..i+3]
    vmovupd %ymm0, (%r9,%rax,8)         # Store x[i..i+3]

    addq    $4, %rax
    jmp     .Li_loop_k2

.Lk2_done:
    # Handle remainder i (if n % 4 != 0) for Kernel 2
    movq    %r15, %rax
    andq    $-4, %rax                   # Align down to multiple of 4
    cmpq    %r15, %rax
    jge     .Lk3_start                  # If n multiple of 4, done

.Lk2_scalar_loop:
    # Scalar version of Kernel 2 for single i
    vxorpd  %xmm0, %xmm0, %xmm0         # Accumulator
    xorq    %rcx, %rcx                  # j = 0
.Lk2_scalar_j:
    cmpq    %r15, %rcx
    jge     .Lk2_scalar_j_end
    vmovsd  (%r10,%rcx,8), %xmm1        # y[j]
    movq    %r15, %rsi
    imulq   %rcx, %rsi
    salq    $3, %rsi
    addq    %r14, %rsi                  # %rsi = A + j*row_stride
    vmovsd  (%rsi,%rax,8), %xmm2        # A[j][i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lk2_scalar_j
.Lk2_scalar_j_end:
    vmulsd  %xmm14, %xmm0, %xmm0        # * beta
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0  # + x[i]
    vmovsd  %xmm0, (%r9,%rax,8)         # Store x[i]
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lk2_scalar_loop

    # ================================================================
    # Kernel 3: x[i] += z[i]
    # ================================================================
.Lk3_start:
    xorq    %rax, %rax
.Lk3_loop:
    cmpq    %r15, %rax
    jge     .Lk3_done
    vmovsd  (%r11,%rax,8), %xmm0        # z[i]
    vaddsd  (%r9,%rax,8), %xmm0, %xmm0  # x[i] + z[i]
    vmovsd  %xmm0, (%r9,%rax,8)         # Store x[i]
    incq    %rax
    jmp     .Lk3_loop
.Lk3_done:

    # ================================================================
    # Kernel 4: w[i] += alpha * sum_j (A[i][j] * x[j])
    # A is row-major. Vectorize over j (columns).
    # ================================================================
    xorq    %rax, %rax                  # i = 0
.Li_loop_k4:
    cmpq    %r15, %rax
    jge     .Lk4_done

    vxorpd  %ymm0, %ymm0, %ymm0         # Accumulator
    xorq    %rcx, %rcx                  # j = 0

    # Compute base_row = A + i * row_stride
    movq    %r15, %rsi                  # n
    imulq   %rax, %rsi                  # i * n
    salq    $3, %rsi                    # i * row_stride
    addq    %r14, %rsi                  # %rsi = base_row

.Lj_loop_k4_vec:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k4_scalar

    movq    %r15, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lj_loop_k4_scalar

    vmovupd (%rsi,%rcx,8), %ymm1        # A[i][j..j+3]
    vmovupd (%r9,%rcx,8), %ymm2         # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0     # ymm0 += A * x

    addq    $4, %rcx
    jmp     .Lj_loop_k4_vec

.Lj_loop_k4_scalar:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k4_end
    vmovsd  (%rsi,%rcx,8), %xmm1        # A[i][j]
    vmovsd  (%r9,%rcx,8), %xmm2         # x[j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         # Accumulate to low lane
    incq    %rcx
    jmp     .Lj_loop_k4_scalar

.Lj_loop_k4_end:
    # Horizontal sum of ymm0 (4 lanes)
    vhaddpd %ymm0, %ymm0, %ymm0         # [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1 # Swap 128-bit lanes
    vaddsd  %xmm1, %xmm0, %xmm0         # Sum low 64 bits of both lanes

    # Multiply by alpha
    vmulsd  %xmm13, %xmm0, %xmm0

    # Add to w[i]
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)

    incq    %rax
    jmp     .Li_loop_k4

.Lk4_done:

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver

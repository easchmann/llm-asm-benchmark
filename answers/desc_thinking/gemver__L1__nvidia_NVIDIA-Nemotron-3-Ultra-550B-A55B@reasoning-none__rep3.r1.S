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
    leaq    (%r15,%r15,4), %rdi       # rdi = n * 5
    leaq    (%rdi,%rdi), %rdi         # rdi = n * 10
    subq    %r15, %rdi                # rdi = n * 9
    leaq    (%rdi,%r15,4), %rdi       # rdi = n * 9 + n * 4 = n * 13? No.
    # Correct: n * 8 = n * (2*4) -> shl $3
    # Use shift since n in r15.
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

    vmovupd (%r12,%rcx,8), %ymm0        # v1[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm1        # v2[j..j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm4     # ymm4 = u1[i]*v1
    vfmadd231pd %ymm3, %ymm1, %ymm4     # ymm4 += u2[i]*v2
    vaddpd  (%r14,%rax,%rcx,8), %ymm4, %ymm4 # ymm4 += A[i][j..j+3] (rax=i, rcx=j, scale 8)
    vmovupd %ymm4, (%r14,%rax,%rcx,8)        # Store A[i][j..j+3]

    addq    $4, %rcx
    jmp     .Lj_loop_k1_vec

.Lj_loop_k1_scalar:
    cmpq    %r15, %rcx
    jge     .Li_loop_k1_next
    vmovsd  (%r12,%rcx,8), %xmm0        # v1[j]
    vmovsd  (%rbp,%rcx,8), %xmm1        # v2[j]
    vmulsd  %xmm2, %xmm0, %xmm0         # u1[i]*v1[j] (xmm2 has u1[i] broadcast low)
    vmulsd  %xmm3, %xmm1, %xmm1         # u2[i]*v2[j] (xmm3 has u2[i] broadcast low)
    vaddsd  %xmm1, %xmm0, %xmm0         # sum
    vaddsd  (%r14,%rax,%rcx,8), %xmm0, %xmm0 # + A[i][j]
    vmovsd  %xmm0, (%r14,%rax,%rcx,8)        # Store
    incq    %rcx
    jmp     .Lj_loop_k1_scalar

.Li_loop_k1_next:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Li_loop_k1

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

    # Load y[j..j+3] and broadcast each to 4 lanes
    vmovupd (%r10,%rcx,8), %ymm1        # y[j..j+3]

    # Load A[j][i..i+3] (4 consecutive columns in row j)
    # Address: A + j*row_stride + i*8
    leaq    (%r14,%rcx,8), %rdx         # %rdx = A + j*8 (tmp, will scale by n? No, row_stride is n*8)
    # We need A + j*(n*8) + i*8. We have row_stride in rdi (n*8).
    leaq    (%r14,%rdi,%rcx), %rdx      # %rdx = A + j*row_stride
    addq    %rax, %rdx                  # %rdx += i (index)
    # Now %rdx = A + j*row_stride + i. But we need byte address.
    # A is double*, so index k corresponds to byte k*8.
    # rax holds i (element index). rcx holds j (element index).
    # Byte offset = (j*n + i)*8 = j*(n*8) + i*8 = j*row_stride + i*8.
    # So we need %rdx = r14 + rcx*row_stride + rax*8.
    # Correct addressing:
    leaq    (%r14,%rdi,%rcx), %rdx      # r14 + j * row_stride
    vmovupd (%rdx,%rax,8), %ymm2        # Load A[j][i..i+3] (rax=i, scale 8)

    # Multiply A * y: ymm1 has y[j], y[j+1], y[j+2], y[j+3].
    # We need to multiply each lane of ymm2 (A_val) by corresponding lane of ymm1 (y_val).
    vmulpd  %ymm1, %ymm2, %ymm2         # ymm2 = A * y

    vaddpd  %ymm2, %ymm0, %ymm0         # Accumulate

    addq    $4, %rcx
    jmp     .Lj_loop_k2_vec

.Lj_loop_k2_scalar:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k2_end
    # Scalar remainder for j loop
    vmovsd  (%r10,%rcx,8), %xmm1        # y[j]
    leaq    (%r14,%rdi,%rcx), %rdx      # A + j*row_stride
    vmovsd  (%rdx,%rax,8), %xmm2        # A[j][i]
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
    # The loop above processes i in steps of 4. If n not multiple of 4, last few i missed.
    # Simple scalar cleanup for remaining i.
    # We can just run a scalar version for all i, or fix the vector loop to handle partial vectors.
    # Given complexity, let's do a scalar cleanup loop for i from (n & ~3) to n.
    movq    %r15, %rax
    andq    $-4, %rax                   # Align down to multiple of 4
    testq   %rax, %rax
    jz      .Lk2_scalar_start           # If n < 4, rax=0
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
    leaq    (%r14,%rdi,%rcx), %rdx      # A + j*row_stride
    vmovsd  (%rdx,%rax,8), %xmm2        # A[j][i]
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

.Lj_loop_k4_vec:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k4_scalar

    movq    %r15, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lj_loop_k4_scalar

    # Load A[i][j..j+3] (row i, contiguous)
    vmovupd (%r14,%rax,%rcx,8), %ymm1   # A[i][j..j+3]
    # Load x[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm2         # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0     # ymm0 += A * x

    addq    $4, %rcx
    jmp     .Lj_loop_k4_vec

.Lj_loop_k4_scalar:
    cmpq    %r15, %rcx
    jge     .Lj_loop_k4_end
    vmovsd  (%r14,%rax,%rcx,8), %xmm1   # A[i][j]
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

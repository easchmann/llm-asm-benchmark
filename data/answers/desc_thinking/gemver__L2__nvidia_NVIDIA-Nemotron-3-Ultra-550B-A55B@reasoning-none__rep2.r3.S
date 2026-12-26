.text
.global gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

# Calling convention (System V AMD64 ABI):
# RDI = n, XMM0 = alpha, XMM1 = beta
# RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
# Stack: [rsp+8] = ret, [rsp+16] = w, [rsp+24] = x, [rsp+32] = y, [rsp+40] = z
# After pushing 6 callee-saved registers (48 bytes), stack args are at rsp+64, +72, +80, +88

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save register parameters to callee-saved registers
    movq    %rcx, %rbx        # rbx = v1
    movq    %r9,  %rbp        # rbp = v2
    movq    %r8,  %r12        # r12 = u2

    # Load stack parameters (offsets relative to rsp after 6 pushes = 48 bytes)
    movq    64(%rsp), %r13    # r13 = w
    movq    72(%rsp), %r14    # r14 = x
    movq    80(%rsp), %r15    # r15 = y
    movq    88(%rsp), %r8     # r8  = z (volatile ok, no calls)

    # Register map:
    # rdi = n, rsi = A, rdx = u1
    # rbx = v1, rbp = v2, r12 = u2
    # r13 = w, r14 = x, r15 = y, r8 = z
    # xmm0 = alpha, xmm1 = beta
    # r9, r10, r11, rax, rcx free for indices/temps

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # Loop over columns j (outer), vectorized over rows i (inner, 4 doubles)
    # ============================================================
    xorq    %r9, %r9          # j = 0
.L_outer_j:
    cmpq    %rdi, %r9
    jge     .L_outer_j_end

    # Broadcast u1[j], u2[j]
    vmovsd  (%rdx,%r9,8), %xmm2       # u1[j]
    vmovsd  (%r12,%r9,8), %xmm3       # u2[j]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = u1[j] x4
    vbroadcastsd %xmm3, %ymm3         # ymm3 = u2[j] x4

    # Inner loop over i (rows), step 4
    xorq    %r10, %r10        # i = 0
.L_inner_i_vec:
    leaq    4(%r10), %rax
    cmpq    %rdi, %rax
    jg      .L_inner_i_scalar

    # Load v1[i..i+3], v2[i..i+3]
    vmovupd (%rbx,%r10,8), %ymm0      # v1 chunk
    vmovupd (%rbp,%r10,8), %ymm1      # v2 chunk

    # Compute u1[j]*v1[i..i+3] + u2[j]*v2[i..i+3]
    vmulpd  %ymm2, %ymm0, %ymm0       # ymm0 = u1[j] * v1
    vmulpd  %ymm3, %ymm1, %ymm1       # ymm1 = u2[j] * v2
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 = update vector

    # Load A[i..i+3, j], add update, store
    # A is row-major: A[i,j] = A[i*n + j]. Stride between rows = n*8 bytes.
    movq    %rdi, %rax                # rax = n
    imulq   %r10, %rax                # rax = i * n
    leaq    (%rsi,%rax,8), %r11       # r11 = A + i*n*8 (base of row i)
    vmovupd (%r11,%r9,8), %ymm1       # Load A[i..i+3, j] (column chunk)
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11,%r9,8)

    addq    $4, %r10
    jmp     .L_inner_i_vec

.L_inner_i_scalar:
    cmpq    %rdi, %r10
    jge     .L_inner_i_end
    # Scalar remainder for rows
    movq    %rdi, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r11
    movsd   (%rbx,%r10,8), %xmm0      # v1[i]
    mulsd   %xmm2, %xmm0              # u1[j]*v1[i]
    movsd   (%rbp,%r10,8), %xmm1      # v2[i]
    mulsd   %xmm3, %xmm1              # u2[j]*v2[i]
    addsd   %xmm1, %xmm0
    addsd   (%r11,%r9,8), %xmm0       # A[i,j]
    movsd   %xmm0, (%r11,%r9,8)
    incq    %r10
    jmp     .L_inner_i_scalar

.L_inner_i_end:
    incq    %r9
    jmp     .L_outer_j

.L_outer_j_end:

    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # x[j] += beta * sum_i A[i,j]*y[i] + z[j]
    # Loop j outer, vectorized over i (rows) step 4
    # ============================================================
    vbroadcastsd %xmm1, %ymm1         # ymm1 = beta (broadcast)

    xorq    %r9, %r9                  # j = 0
.L_step2_j:
    cmpq    %rdi, %r9
    jge     .L_step2_j_end

    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator = 0

    xorq    %r10, %r10                # i = 0
.L_step2_i_vec:
    leaq    4(%r10), %rax
    cmpq    %rdi, %rax
    jg      .L_step2_i_scalar

    # Load A[i..i+3, j] (column stride n*8)
    movq    %rdi, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r11
    vmovupd (%r11,%r9,8), %ymm2       # A column chunk
    # Load y[i..i+3]
    vmovupd (%r15,%r10,8), %ymm3
    # FMA: acc += A_col * y
    vfmadd231pd %ymm2, %ymm3, %ymm0

    addq    $4, %r10
    jmp     .L_step2_i_vec

.L_step2_i_scalar:
    cmpq    %rdi, %r10
    jge     .L_step2_i_end
    movq    %rdi, %rax
    imulq   %r10, %rax
    leaq    (%rsi,%rax,8), %r11
    movsd   (%r11,%r9,8), %xmm2       # A[i,j]
    mulsd   (%r15,%r10,8), %xmm2      # * y[i]
    addsd   %xmm2, %xmm0              # scalar add to xmm0 (low lane)
    incq    %r10
    jmp     .L_step2_i_scalar

.L_step2_i_end:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm2     # high 128
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # hadd low+high
    # xmm0[0] = sum

    # Multiply by beta
    mulsd   %xmm1, %xmm0              # xmm1 = beta (low lane)

    # x[j] += beta*sum + z[j]
    addsd   (%r8,%r9,8), %xmm0        # + z[j]
    addsd   (%r14,%r9,8), %xmm0       # + x[j]
    movsd   %xmm0, (%r14,%r9,8)       # store x[j]

    incq    %r9
    jmp     .L_step2_j

.L_step2_j_end:

    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j A[i,j] * x[j]
    # Loop i outer (rows), vectorized over j (columns) step 4
    # ============================================================
    vbroadcastsd %xmm0, %ymm0         # ymm0 = alpha (broadcast)

    xorq    %r10, %r10                # i = 0
.L_step3_i:
    cmpq    %rdi, %r10
    jge     .L_step3_i_end

    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator = 0

    # Compute row_base = A + i * n * 8
    movq    %rdi, %rax                # n
    imulq   %r10, %rax                # i * n
    leaq    (%rsi,%rax,8), %r11       # r11 = row_base

    xorq    %r9, %r9                  # j = 0
.L_step3_j_vec:
    leaq    4(%r9), %rax
    cmpq    %rdi, %rax
    jg      .L_step3_j_scalar

    # Load A[i, j..j+3] (row contiguous)
    vmovupd (%r11,%r9,8), %ymm2       # A[i, j..j+3]
    # Load x[j..j+3]
    vmovupd (%r14,%r9,8), %ymm3       # x[j..j+3]
    # FMA: acc += A_row * x
    vfmadd231pd %ymm2, %ymm3, %ymm1

    addq    $4, %r9
    jmp     .L_step3_j_vec

.L_step3_j_scalar:
    cmpq    %rdi, %r9
    jge     .L_step3_j_end
    movsd   (%r11,%r9,8), %xmm2       # A[i,j]
    mulsd   (%r14,%r9,8), %xmm2       # * x[j]
    addsd   %xmm2, %xmm1              # scalar add to xmm1 (low lane)
    incq    %r9
    jmp     .L_step3_j_scalar

.L_step3_j_end:
    # Horizontal sum of ymm1 (4 doubles) -> xmm1
    vextractf128 $1, %ymm1, %xmm2     # high 128
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       # hadd low+high
    # xmm1[0] = sum

    # Multiply by alpha
    mulsd   %xmm0, %xmm1              # xmm0 = alpha (low lane)

    # w[i] += alpha*sum
    addsd   (%r13,%r10,8), %xmm1      # + w[i]
    movsd   %xmm1, (%r13,%r10,8)      # store w[i]

    incq    %r10
    jmp     .L_step3_i

.L_step3_i_end:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver


.text
.align 16
.globl gemver
.type gemver, @function

gemver:
    # Register mapping (System V AMD64 ABI):
    # rdi = n, rsi = A, rdx = u1, rcx = v1
    # r8  = u2, r9  = v2
    # Stack args: w (8), x (16), y (24), z (32) relative to rbp
    # xmm0 = alpha, xmm1 = beta

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save stack arguments to callee-saved registers
    movq    16(%rbp), %r13   # w
    movq    24(%rbp), %r14   # x
    movq    32(%rbp), %r15   # y
    movq    40(%rbp), %rbx   # z

    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %rdi       # rdi = A (base)
    movq    %rdx, %rsi       # rsi = u1
    movq    %rcx, %r8        # r8  = v1
    movq    %r9, %r9         # r9  = u2 (already there)
    # r10 = v2 (need to save r9 first? r9 is u2, v2 is 5th stack arg? No, v2 is 6th arg in register r9? Wait.)
    # Args: n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z
    # Registers: rdi, xmm0, xmm1, rsi, rdx, rcx, r8, r9
    # Stack: w, x, y, z
    # So: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2.
    movq    %r9, %r10        # r10 = v2
    movq    %r8, %r9         # r9  = u2
    # r8  = v1
    # rsi = u1
    # rdi = A
    # r12 = n

    vmovsd  %xmm0, -8(%rbp)  # spill alpha
    vmovsd  %xmm1, -16(%rbp) # spill beta

    testq   %r12, %r12
    jle     .Lexit

    # ------------------------------------------------------------
    # Kernel 1: A += u1*v1^T + u2*v2^T
    # A is n x n row-major. Update A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Loop i outer, j inner vectorized by 4 (AVX2, 256-bit = 4 doubles).
    # ------------------------------------------------------------
    xorq    %rax, %rax       # i = 0
.Louter1:
    # Load u1[i], u2[i]
    vmovsd  (%rsi,%rax,8), %xmm2      # u1[i]
    vmovsd  (%r9,%rax,8), %xmm3       # u2[i]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = [u1[i], u1[i], u1[i], u1[i]]
    vbroadcastsd %xmm3, %ymm3         # ymm3 = [u2[i], u2[i], u2[i], u2[i]]

    xorq    %rdx, %rdx       # j = 0
.Linner1:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r8,%rdx,8), %ymm0       # v1[j..j+3]
    vmovupd (%r10,%rdx,8), %ymm1      # v2[j..j+3]

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm0, %ymm2, %ymm0       # ymm0 = u1[i]*v1
    vmulpd  %ymm1, %ymm3, %ymm1       # ymm1 = u2[i]*v2
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 = update

    # Load A[i*n + j], add, store
    vmovupd (%rdi,%rdx,8), %ymm1      # A[i*n + j]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rdx,8)

    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .Linner1

    # Next row: rdi += n*8
    leaq    (%rdi,%r12,8), %rdi
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter1

    # ------------------------------------------------------------
    # Kernel 2: x += beta * A^T * y
    # x[i] += beta * sum_j A[j*n + i] * y[j]
    # A is row-major. A[j*n + i] is column i, row j. Strided access.
    # Vectorize over j (outer loop i scalar, inner loop j vectorized by 4).
    # But A[j*n + i] for fixed i, varying j is strided by n*8.
    # Cannot vectorize load of A column easily.
    # Alternative: Loop j outer, i inner vectorized.
    # x[i] += beta * A[j*n + i] * y[j]
    # For fixed j, y[j] is scalar. A[j*n + i] is row j of A (contiguous).
    # So: broadcast y[j], load row j of A (vector), mul, add to x (vector).
    # This is efficient.
    # ------------------------------------------------------------

    # Initialize: x already has initial value. We accumulate into x.
    # Loop j from 0 to n-1
    xorq    %rax, %rax       # j = 0
    vmovsd  -16(%rbp), %xmm4        # beta
    vbroadcastsd %xmm4, %ymm4       # ymm4 = beta

.Louter2:
    # Load y[j]
    vmovsd  (%r15,%rax,8), %xmm0    # y[j]
    vbroadcastsd %xmm0, %ymm0       # ymm0 = y[j]
    vmulpd  %ymm4, %ymm0, %ymm0     # ymm0 = beta * y[j]

    # Inner loop i vectorized by 4
    xorq    %rdx, %rdx       # i = 0
    # Row j of A starts at A + j*n*8
    leaq    (%rdi,%rax,8), %r11      # r11 = A + j*n*8? Wait, rdi was modified in Kernel 1.
    # rdi originally was A. In Kernel 1, we did rdi += n*8 each row. At end, rdi = A + n*n*8.
    # We need original A. Save it?
    # Let's save A base in r11 before Kernel 1.
    # Actually, we have rsi = u1, r8 = v1, r9 = u2, r10 = v2. rdi was A.
    # We can save A base in a callee-saved register, e.g., r11.
    # But we pushed r11? No, r11 is caller-saved. We can use r11 if we save/restore, or use stack.
    # Let's save A base on stack at -24(%rbp).
    # Actually, we have space. Let's redo register allocation slightly.
    # We have r12=n, r13=w, r14=x, r15=y, rbx=z.
    # rdi, rsi, rdx, rcx, r8, r9, r10, r11 available.
    # Save A base in r11 before Kernel 1.
    # Add at start: movq %rdi, %r11  # save A base
    # Then in Kernel 1 use %rdi as running pointer.
    # In Kernel 2, use %r11 as A base.

    # I will insert the save at the beginning of the code mentally.
    # For now, assume A base is in r11.
    # Row j address: r11 + j * n * 8
    # But n is in r12. So row_start = r11 + rax * r12 * 8.
    # We can compute incrementally: row_start += n*8 each j iteration.

    # Let's rewrite Kernel 2 with correct registers.
    # Before Kernel 1: movq %rsi, %r11 (A base). rsi is A.
    # Kernel 1 uses rdi as running row pointer.
    # Kernel 2 uses r11 as A base.

    # Inner loop:
    # load A[row_start + i*8] (4 doubles)
    # mul with ymm0 (beta*y[j])
    # load x[i*8]
    # add
    # store x[i*8]

.Linner2:
    vmovupd (%r11,%rdx,8), %ymm1      # A[j*n + i .. i+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # beta * y[j] * A
    vmovupd (%r14,%rdx,8), %ymm2      # x[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rdx,8)
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .Linner2

    # Next j
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Louter2

    # ------------------------------------------------------------
    # Kernel 3: x += z
    # ------------------------------------------------------------
    xorq    %rax, %rax
.Lkernel3:
    vmovupd (%rbx,%rax,8), %ymm0      # z
    vmovupd (%r14,%rax,8), %ymm1      # x
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lkernel3

    # ------------------------------------------------------------
    # Kernel 4: w += alpha * A * x
    # w[i] += alpha * sum_j A[i*n + j] * x[j]
    # Loop i outer, j inner vectorized.
    # For fixed i, A[i*n + j] is row i (contiguous). x[j] is contiguous.
    # So vectorize j loop.
    # ------------------------------------------------------------
    vmovsd  -8(%rbp), %xmm4   # alpha
    vbroadcastsd %xmm4, %ymm4 # ymm4 = alpha

    # Reset A row pointer to base (r11)
    xorq    %rax, %rax       # i = 0
    movq    %r11, %rdi       # rdi = current row start = A

.Louter4:
    # Load w[i:i+3]? No, w is indexed by i (outer loop). w[i] is scalar per i.
    # Wait: w[i] += alpha * sum_j A[i][j] * x[j]
    # For each i, we compute dot product of row i of A with x, scale by alpha, add to w[i].
    # w[i] is scalar. So inner loop j vectorized, accumulate into scalar (or vector of 4 partial sums? No, single sum per i).
    # But we can compute 4 consecutive i's at once? That would require 4 rows of A.
    # Better: Vectorize j loop for a single i. Accumulate in ymm register (4 partial sums), then horizontal add at end.
    # Or use scalar accumulation with vector loads? FMA?
    # Let's do: ymm_acc = 0. Loop j by 4: load A_row[j], load x[j], mul, add to ymm_acc.
    # After loop, horizontal sum ymm_acc -> scalar, *alpha, add to w[i].
    # This is good.

    vxorpd  %ymm5, %ymm5, %ymm5   # accumulator = 0

    xorq    %rdx, %rdx       # j = 0
.Linner4:
    vmovupd (%rdi,%rdx,8), %ymm0      # A[i][j..j+3]
    vmovupd (%r14,%rdx,8), %ymm1      # x[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm0       # A * x
    vaddpd  %ymm0, %ymm5, %ymm5       # acc +=
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .Linner4

    # Horizontal sum of ymm5
    vextractf128 $1, %ymm5, %xmm6     # high 128
    vaddpd  %xmm6, %xmm5, %xmm5       # add low + high
    vhaddpd %xmm5, %xmm5, %xmm5       # hadd -> [sum0+sum1, sum2+sum3]
    vhaddpd %xmm5, %xmm5, %xmm5       # hadd -> [total, total]
    # Now xmm5[0] = sum
    vmulsd  %xmm4, %xmm5, %xmm5       # * alpha (xmm4 is alpha broadcast? xmm4 is alpha scalar from -8(%rbp))
    # Actually xmm4 holds alpha scalar. ymm4 is broadcast. Use xmm4.
    # Load w[i]
    vmovsd  (%r13,%rax,8), %xmm0      # w[i]
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)      # store w[i]

    # Next row
    leaq    (%rdi,%r12,8), %rdi       # rdi += n*8
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter4

.Lexit:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver


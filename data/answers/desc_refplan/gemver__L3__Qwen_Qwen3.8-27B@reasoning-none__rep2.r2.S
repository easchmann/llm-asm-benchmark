/*
 * gemver: void gemver(long n, double alpha, double beta,
 *                     double *A, const double *u1, const double *v1,
 *                     const double *u2, const double *v2,
 *                     double *w, double *x, const double *y, const double *z)
 *
 * x86-64, GNU as, AT&T syntax, System V.
 * Uses AVX (256-bit). No AVX-512. No external calls.
 */

.text
.globl gemver
.type gemver, @function

gemver:
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # After 5 pushes:
    #   40(%rsp) = return address
    #   48(%rsp) = w
    #   56(%rsp) = x
    #   64(%rsp) = y
    #   72(%rsp) = z

    movq   48(%rsp), %r10      # r10 = w
    movq   56(%rsp), %r11      # r11 = x
    movq   64(%rsp), %rbx      # rbx = y
    movq   72(%rsp), %r12      # r12 = z

    movq   %rdi, %r13          # r13 = n
    movq   %rsi, %r14          # r14 = A
    movq   %rdx, %r15          # r15 = u1
    movq   %r8,  %r16          # r16 = u2
    movq   %rcx, %r17          # r17 = v1
    movq   %r9,  %r18          # r18 = v2

    # xmm0 = alpha, xmm1 = beta (preserved in XMM registers)
    # We will clobber YMM2-YMM7, so we need to be careful.
    # Since we use VEX encoding, we can mix. But to be safe, let's just use YMM registers
    # for 256-bit ops and XMM for 128-bit ops where needed, or broadcast.

    # ------------------------------------------------------------------
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # ------------------------------------------------------------------
    testq  %r13, %r13
    je     .Lstep1_done

    movq   $0, %rax            # row index i

.Lstep1_row:
    # Row pointer: A + i * n * 8
    movq   %r13, %rcx
    imulq  %rax, %rcx
    leaq   (%r14, %rcx, 8), %r8  # r8 = &A[i*n]

    # Load u1[i] and u2[i], broadcast
    vbroadcastsd (%r15, %rax, 8), %ymm2  # ymm2 = u1[i]
    vbroadcastsd (%r16, %rax, 8), %ymm3  # ymm3 = u2[i]

    # Vector part
    movq   %r13, %rcx
    andq   $-4, %rcx           # number of vector elements (multiples of 4)
    movq   $0, %rdx            # column offset j

.Lstep1_vec:
    vmovupd (%r17, %rdx, 8), %ymm4  # v1[j..j+3]
    vmovupd (%r18, %rdx, 8), %ymm5  # v2[j..j+3]
    vmovupd (%r8,  %rdx, 8), %ymm6  # A[i*n+j..j+3]

    vmulpd   %ymm2, %ymm4, %ymm4  # a * v1
    vmulpd   %ymm3, %ymm5, %ymm5  # b * v2
    vaddpd   %ymm4, %ymm5, %ymm4  # (a*v1) + (b*v2)
    vaddpd   %ymm6, %ymm4, %ymm6  # A + ...
    vmovupd  %ymm6, (%r8, %rdx, 8)

    addq   $4, %rdx
    cmpq   %rcx, %rdx
    jb     .Lstep1_vec

    # Scalar tail
    movq   %r13, %rcx
    andq   $3, %rcx
    je     .Lstep1_row_done

.Lstep1_tail:
    movsd  (%r17, %rdx, 8), %xmm4
    movsd  (%r18, %rdx, 8), %xmm5
    movsd  (%r8,  %rdx, 8), %xmm6

    vmulsd   %xmm2, %xmm4, %xmm4
    vmulsd   %xmm3, %xmm5, %xmm5
    vaddsd   %xmm4, %xmm5, %xmm4
    vaddsd   %xmm6, %xmm4, %xmm6
    movsd    %xmm6, (%r8, %rdx, 8)

    addq   $1, %rdx
    loop   .Lstep1_tail

.Lstep1_row_done:
    addq   $1, %rax
    cmpq   %r13, %rax
    jb     .Lstep1_row

.Lstep1_done:

    # ------------------------------------------------------------------
    # Step 2: x += beta * (A^T * y)
    # x[c] += beta * sum_r A[r][c] * y[r]
    # We iterate by row r, and for each row, update all x[c] by A[r][c]*y[r]
    # This is better for cache locality (row-major access for A).
    # x[c] is updated in place.
    #
    # For each row r:
    #   val = y[r] * beta
    #   for each c: x[c] += val * A[r][c]
    #
    # Wait, the formula is x += beta * A^T y.
    # (A^T y)[c] = sum_r A^T[c][r] y[r] = sum_r A[r][c] y[r].
    # So x[c] += beta * sum_r A[r][c] y[r].
    #
    # Algorithm:
    #   # First, x must be unchanged until step 2 starts.
    #   # We can do: for r in 0..n-1:
    #   #   temp = y[r] * beta
    #   #   for c in 0..n-1:
    #   #     x[c] += temp * A[r][c]
    #
    # This modifies x in place. That's fine because the next row r+1
    # uses A[r+1][c], not x. And A is already updated in Step 1.
    # ------------------------------------------------------------------
    testq  %r13, %r13
    je     .Lstep2_done

    movq   $0, %rax            # row index r

.Lstep2_row:
    # Load y[r] and multiply by beta
    movsd  (%rbx, %rax, 8), %xmm2   # y[r]
    vmulsd %xmm1, %xmm2, %xmm2      # beta * y[r]
    vbroadcastsd %xmm2, %ymm2       # broadcast to ymm2

    # Row pointer for A
    movq   %r13, %rcx
    imulq  %rax, %rcx
    leaq   (%r14, %rcx, 8), %r8     # &A[r*n]

    # Vector part: update x[c] for c in 0..n-1
    movq   %r13, %rcx
    andq   $-4, %rcx
    movq   $0, %rdx

.Lstep2_vec:
    vmovupd (%r11, %rdx, 8), %ymm3  # x[c..c+3]
    vmovupd (%r8,  %rdx, 8), %ymm4  # A[r*n+c..c+3]
    vmulpd  %ymm2, %ymm4, %ymm4     # (beta*y[r]) * A[r][c..]
    vaddpd  %ymm3, %ymm4, %ymm3     # x += ...
    vmovupd %ymm3, (%r11, %rdx, 8)

    addq   $4, %rdx
    cmpq   %rcx, %rdx
    jb     .Lstep2_vec

    # Scalar tail
    movq   %r13, %rcx
    andq   $3, %rcx
    je     .Lstep2_row_done

.Lstep2_tail:
    movsd  (%r11, %rdx, 8), %xmm3
    movsd  (%r8,  %rdx, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm3
    movsd  %xmm3, (%r11, %rdx, 8)

    addq   $1, %rdx
    loop   .Lstep2_tail

.Lstep2_row_done:
    addq   $1, %rax
    cmpq   %r13, %rax
    jb     .Lstep2_row

.Lstep2_done:

    # ------------------------------------------------------------------
    # Step 3: x += z
    # ------------------------------------------------------------------
    testq  %r13, %r13
    je     .Lstep3_done

    movq   $0, %rax
    movq   %r13, %rcx
    andq   $-4, %rcx

.Lstep3_vec:
    vmovupd (%r11, %rax, 8), %ymm2
    vmovupd (%r12, %rax, 8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lstep3_vec

    movq   %r13, %rcx
    andq   $3, %rcx
    je     .Lstep3_done

.Lstep3_tail:
    movsd  (%r11, %rax, 8), %xmm2
    movsd  (%r12, %rax, 8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    movsd  %xmm2, (%r11, %rax, 8)
    addq   $1, %rax
    loop   .Lstep3_tail

.Lstep3_done:

    # ------------------------------------------------------------------
    # Step 4: w += alpha * (A * x)
    # w[i] += alpha * dot(A[i], x)
    # ------------------------------------------------------------------
    testq  %r13, %r13
    je     .Lstep4_done

    movq   $0, %rax            # row index i

.Lstep4_row:
    # Row pointer
    movq   %r13, %rcx
    imulq  %rax, %rcx
    leaq   (%r14, %rcx, 8), %r8  # &A[i*n]

    # Dot product of A[i] and x
    # Use 256-bit accumulators, then reduce.
    vxorpd %ymm2, %ymm2, %ymm2   # acc1
    vxorpd %ymm3, %ymm3, %ymm3   # acc2 (for tail or second half? No, just one accumulator with reduction)

    # Let's use one ymm accumulator and reduce at the end.
    # Actually, to avoid repeated reduction, we can sum in 4 lanes.
    # For simplicity, let's do:
    #   acc0 = sum of first 4 (if n>=4)
    #   ...
    # Simpler: use one ymm acc, multiply, add, then reduce the ymm at the end.

    vxorpd %ymm2, %ymm2, %ymm2   # ymm2 = 0

    movq   %r13, %rcx
    andq   $-4, %rcx
    movq   $0, %rdx

.Lstep4_vec:
    vmovupd (%r8,  %rdx, 8), %ymm4
    vmovupd (%r11, %rdx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm2

    addq   $4, %rdx
    cmpq   %rcx, %rdx
    jb     .Lstep4_vec

    # Reduce ymm2 to scalar
    # ymm2 = [a0, a1, a2, a3, a0, a1, a2, a3] (upper half is lower in AVX2? No, vmovupd is unaligned, but vaddpd/vmulpd work element-wise.
    # In AVX, ymm2 lane 4-7 are independent. We need to add lane 4-7 to 0-3.
    vmovhpd %ymm2, %xmm3       # xmm3 = [a2, a3, a2, a3]
    vaddpd  %xmm3, %ymm2, %ymm2  # ymm2 = [a0+a2, a1+a3, ...]
    # Now low 128 bits of ymm2 have [a0+a2, a1+a3, ...]
    vmovapd %ymm2, %xmm4       # xmm4 = [a0+a2, a1+a3, ...]
    # Wait, vmovapd from ymm to xmm takes low 128.
    # xmm4 = [a0+a2, a1+a3, ...]
    # We need (a0+a2) + (a1+a3).
    # unpackhpd xmm4 -> [a1+a3, a1+a3, a0+a2, a0+a2]
    unpckhpd %xmm4, %xmm4
    # xmm4 = [a1+a3, a1+a3, a0+a2, a0+a2]
    # Move high double to low: use movhpd or shufps?
    # Use: extract high double to xmm5, add to low.
    movhpd %xmm4, %xmm5        # xmm5 = [a1+a3, ...] (low 64 bits)
    # Actually, movhpd xmm5, xmm4 moves high 64 bits of xmm4 to low 64 of xmm5.
    addsd  %xmm5, %xmm4, %xmm4 # xmm4[0] = (a0+a2) + (a1+a3)

    # Now handle scalar tail for dot product
    movq   %r13, %rcx
    andq   $3, %rcx
    je     .Lstep4_update

.Lstep4_tail:
    movsd  (%r8,  %rdx, 8), %xmm6
    movsd  (%r11, %rdx, 8), %xmm7
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm4

    addq   $1, %rdx
    loop   .Lstep4_tail

.Lstep4_update:
    # w[i] += alpha * dot
    # alpha is in xmm0
    vmulsd %xmm0, %xmm4, %xmm5   # alpha * dot
    leaq   (%r10, %rax, 8), %r8  # &w[i]
    movsd  (%r8), %xmm6
    vaddsd %xmm6, %xmm5, %xmm6
    movsd  %xmm6, (%r8)

    addq   $1, %rax
    cmpq   %r13, %rax
    jb     .Lstep4_row

.Lstep4_done:
    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret

.size gemver, .-gemver

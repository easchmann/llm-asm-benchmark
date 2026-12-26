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

    # xmm0 = alpha, xmm1 = beta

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
    # ymm2 has 4 double lanes: [a0, a1, a2, a3]
    # Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [a2, a3]
    vaddpd  %xmm3, %ymm2, %ymm2     # low 128: [a0+a2, a1+a3]
    
    # Now extract low 128 bits of ymm2
    vmovlpd %ymm2, %xmm4            # xmm4 = [a0+a2, a1+a3]
    
    # Add the two doubles in xmm4
    unpckhpd %xmm4, %xmm4           # xmm4 = [a1+a3, a1+a3, a0+a2, a0+a2]
    # Now we have [a1+a3] in low, [a0+a2] in high (of the 128-bit reg, but after unpack they're interleaved)
    # Actually after unpckhpd: [a1+a3, a1+a3, a0+a2, a0+a2]
    # We want (a0+a2) + (a1+a3). They are at positions 0 and 2 (low and high double of the first 128 bits)
    # Let's just extract high double and add
    movhpd %xmm4, %xmm5              # xmm5 low = a0+a2 (high 64 bits of xmm4's first 128)
    addsd  %xmm4, %xmm5, %xmm5       # xmm5 = (a0+a2) + (a1+a3)

    # Now handle scalar tail for dot product
    movq   %r13, %rcx
    andq   $3, %rcx
    je     .Lstep4_update

.Lstep4_tail:
    movsd  (%r8,  %rdx, 8), %xmm6
    movsd  (%r11, %rdx, 8), %xmm7
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm5, %xmm7, %xmm5

    addq   $1, %rdx
    loop   .Lstep4_tail

.Lstep4_update:
    # w[i] += alpha * dot
    vmulsd %xmm0, %xmm5, %xmm6   # alpha * dot
    leaq   (%r10, %rax, 8), %r8  # &w[i]
    movsd  (%r8), %xmm7
    vaddsd %xmm7, %xmm6, %xmm7
    movsd  %xmm7, (%r8)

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

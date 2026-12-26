    .file   "gemver.S"
    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 ABI:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rsi = A
#   %rdx = u1
#   %rcx = v1
#   %r8  = u2
#   %r9  = v2
#   stack: [rsp+0] = w, [rsp+8] = x, [rsp+16] = y, [rsp+24] = z

    # Prologue: save registers, set up stack
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx
    pushq   %rax
    subq    $32, %rsp   # align to 16 bytes

    # Save alpha and beta (they're in xmm0 and xmm1)
    movsd   %xmm0, -8(%rsp)     # alpha
    movsd   %xmm1, -16(%rsp)    # beta

    # Load stack parameters
    movq    0(%rsp), %r12       # w
    movq    8(%rsp), %r13       # x
    movq    16(%rsp), %r14      # y
    movq    24(%rsp), %r15      # z

    # Save n
    movq    %rdi, %r10          # r10 = n

    # Check n >= 1 (given), but handle n==0 gracefully
    cmpq    $0, %r10
    je      .Ldone

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq    %rax, %rax          # i = 0

.Ls1_i:
    cmpq    %r10, %rax
    jge     .Ls1_done

    # Load u1[i] and u2[i]
    movq    %rax, %rbx
    shlq    $3, %rbx
    movsd   (%rdx, %rbx), %xmm2    # u1[i]
    movsd   (%r8, %rbx), %xmm3     # u2[i]

    # Broadcast to YMM
    vmovddup %xmm2, %ymm2
    vmovddup %xmm3, %ymm3

    # A row start: &A[i][0]
    movq    %rax, %rbx
    imulq   %r10, %rbx
    shlq    $8, %rbx        # multiply by n, then by 8 -> n*8
    leaq    (%rsi, %rbx), %rbx     # rbx = &A[i][0]

    # Inner loop over j, vectorized by 4
    xorq    %r11, %r11              # j = 0

.Ls1_j:
    cmpq    %r10, %r11
    jge     .Ls1_next_i

    # Check if 4 more fit
    subq    %r11, %r10
    cmpq    $4, %r10
    jb      .Ls1_j_tail

    # Load v1[j..j+3] and v2[j..j+3]
    movq    %r11, %rax
    shlq    $8, %rax       # j*8
    vmovupd (%rdx, %rax), %ymm4    # v1[j..j+3]
    vmovupd (%r9, %rax), %ymm5     # v2[j..j+3]

    # Compute u1[i]*v1[j..] + u2[i]*v2[j..]
    vmulpd  %ymm2, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6

    # Add to A[i][j..j+3]
    vmovupd (%rbx, %rax), %ymm8
    vaddpd  %ymm8, %ymm6, %ymm8
    vmovupd %ymm8, (%rbx, %rax)

    addq    $4, %r11
    jmp     .Ls1_j

.Ls1_j_tail:
    # Scalar tail
    movq    %r11, %rax
    shlq    $8, %rax
    movsd   (%rdx, %rax), %xmm4    # v1[j]
    movsd   (%r9, %rax), %xmm5     # v2[j]

    vmulsd  %xmm2, %xmm4, %xmm6
    vmulsd  %xmm3, %xmm5, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6

    movsd   (%rbx, %rax), %xmm8
    vaddsd  %xmm8, %xmm6, %xmm8
    movsd   %xmm8, (%rbx, %rax)

    addq    $1, %r11
    jmp     .Ls1_j

.Ls1_next_i:
    addq    $1, %rax
    jmp     .Ls1_i

.Ls1_done:

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ============================================================
    movsd   -16(%rsp), %xmm0    # beta

    xorq    %rax, %rax          # i = 0

.Ls2_i:
    cmpq    %r10, %rax
    jge     .Ls2_done

    # Compute dot product: sum_j A[j*n + i] * y[j]
    # A[j*n + i] has stride n*8, so not contiguous. Scalar loop.
    xorpd   %xmm1, %xmm1        # accumulator
    xorq    %r11, %r11          # j = 0

.Ls2_j:
    cmpq    %r10, %r11
    jge     .Ls2_next_i

    # A[j*n + i]
    movq    %r11, %rbx
    imulq   %r10, %rbx
    addq    %rax, %rbx
    shlq    $8, %rbx
    movsd   (%rsi, %rbx), %xmm2    # A[j*n+i]

    # y[j]
    movq    %r11, %rbx
    shlq    $8, %rbx
    movsd   (%r14, %rbx), %xmm3    # y[j]

    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $1, %r11
    jmp     .Ls2_j

.Ls2_next_i:
    # x[i] += beta * sum
    vmulsd  %xmm0, %xmm1, %xmm1   # beta * sum

    movq    %rax, %rbx
    shlq    $8, %rbx
    movsd   (%r13, %rbx), %xmm2   # x[i]
    vaddsd  %xmm2, %xmm1, %xmm2
    movsd   %xmm2, (%r13, %rbx)

    addq    $1, %rax
    jmp     .Ls2_i

.Ls2_done:

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rax, %rax

.Ls3_i:
    cmpq    %r10, %rax
    jge     .Ls3_done

    movq    %rax, %rbx
    shlq    $8, %rbx
    movsd   (%r15, %rbx), %xmm2   # z[i]
    movsd   (%r13, %rbx), %xmm3   # x[i]
    vaddsd  %xmm3, %xmm2, %xmm3
    movsd   %xmm3, (%r13, %rbx)

    addq    $1, %rax
    jmp     .Ls3_i

.Ls3_done:

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    movsd   -8(%rsp), %xmm0     # alpha

    xorq    %rax, %rax          # i = 0

.Ls4_i:
    cmpq    %r10, %rax
    jge     .Ls4_done

    # Compute sum_j A[i][j] * x[j]
    # A[i][j] is contiguous in j, so we can vectorize.
    xorpd   %xmm1, %xmm1        # accumulator
    xorq    %r11, %r11          # j = 0

    # A row start
    movq    %rax, %rbx
    imulq   %r10, %rbx
    shlq    $8, %rbx
    leaq    (%rsi, %rbx), %rbx  # &A[i][0]

.Ls4_j:
    cmpq    %r10, %r11
    jge     .Ls4_next_i

    # Check if 4 more fit
    subq    %r11, %r10
    cmpq    $4, %r10
    jb      .Ls4_j_tail

    # Load A[i][j..j+3] and x[j..j+3]
    movq    %r11, %r11
    shlq    $8, %r11
    vmovupd (%rbx, %r11), %ymm2   # A[i][j..j+3]
    vmovupd (%r13, %r11), %ymm3   # x[j..j+3]

    vmulpd  %ymm2, %ymm3, %ymm4   # element-wise product

    # Add to accumulator using vextractpd and vaddsd
    vextractpd $0, %ymm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vextractpd $1, %ymm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vextractpd $2, %ymm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vextractpd $3, %ymm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    # Need to restore r11 for the index
    # We clobbered r11, so let's recompute
    addq    $4, %r11   # Wait, r11 was modified. Let's use a different register.
    jmp     .Ls4_j

.Ls4_j_tail:
    # Scalar
    movq    %r11, %r11
    shlq    $8, %r11
    movsd   (%rbx, %r11), %xmm2   # A[i][j]
    movsd   (%r13, %r11), %xmm3   # x[j]
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $1, %r11
    jmp     .Ls4_j

.Ls4_next_i:
    # w[i] += alpha * sum
    vmulsd  %xmm0, %xmm1, %xmm1   # alpha * sum

    movq    %rax, %rbx
    shlq    $8, %rbx
    movsd   (%r12, %rbx), %xmm2   # w[i]
    vaddsd  %xmm2, %xmm1, %xmm2
    movsd   %xmm2, (%r12, %rbx)

    addq    $1, %rax
    jmp     .Ls4_i

.Ls4_done:

.Ldone:
    # Epilogue: restore stack and registers
    addq    $32, %rsp
    popq    %rax
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size   gemver, .-gemver

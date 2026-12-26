    # gemver - x86-64 AVX implementation
    #
    # void gemver(long n, double alpha, double beta, double *A,
    #             const double *u1, const double *v1,
    #             const double *u2, const double *v2,
    #             double *w, double *x,
    #             const double *y, const double *z);
    #
    # System V AMD64 ABI:
    #   n = rdi, alpha = xmm0, beta = xmm1, A = rsi,
    #   u1 = rdx, v1 = rcx, u2 = r8, v2 = r9,
    #   w, x, y, z on the stack (8/16/24/32(%rsp) at entry).
    #
    # Register usage (after prologue):
    #   rbx = n
    #   rsi = A
    #   rdi = outer loop index
    #   r10 = current row pointer
    #   r11 = inner loop index j
    #   rax = vectorised element count
    #   r12 = w, r13 = x, r14 = y, r15 = z   (loaded when needed)
    #   (%rsp) = alpha, 8(%rsp) = beta

    .text
    .globl  gemver
    .type   gemver, @function
    .p2align 4
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    vmovsd  %xmm0, (%rsp)                 # alpha
    vmovsd  %xmm1, 8(%rsp)                # beta
    movq    %rdi, %rbx                    # n

    # ---------------------------------------------------------------
    # Kernel 1:
    #   A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------------
    xorq    %rdi, %rdi                    # i = 0
    movq    %rsi, %r10                    # row pointer = A
.L1i:
    cmpq    %rbx, %rdi
    jge     .L2

    vbroadcastsd (%rdx,%rdi,8), %ymm1     # u1[i]
    vbroadcastsd (%r8,%rdi,8), %ymm2      # u2[i]

    movq    %rbx, %rax
    andq    $-4, %rax                     # n4 = n & ~3
    xorq    %r11, %r11                    # j = 0
    cmpq    %rax, %r11
    jae     .L1tail
.L1j:
    vmovupd (%rcx,%r11,8), %ymm3          # v1[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm3           # u1[i]*v1[j..]
    vaddpd  (%r10,%r11,8), %ymm3, %ymm3   # A + u1*v1
    vmovupd (%r9,%r11,8), %ymm4           # v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4           # u2[i]*v2[j..]
    vaddpd  %ymm4, %ymm3, %ymm3           # (A + u1*v1) + u2*v2
    vmovupd %ymm3, (%r10,%r11,8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .L1j

.L1tail:                                  # 0..3 remaining elements
    cmpq    %rbx, %r11
    jae     .L1next
.L1t:
    vmovsd  (%r10,%r11,8), %xmm3          # A
    vmovsd  (%rcx,%r11,8), %xmm4          # v1[j]
    vmulsd  (%rdx,%rdi,8), %xmm4, %xmm4   # u1[i]*v1[j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  (%r9,%r11,8), %xmm4          # v2[j]
    vmulsd  (%r8,%rdi,8), %xmm4, %xmm4   # u2[i]*v2[j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r11,8)
    addq    $1, %r11
    cmpq    %rbx, %r11
    jb      .L1t

.L1next:
    leaq    (%r10,%rbx,8), %r10           # next row of A
    addq    $1, %rdi
    jmp     .L1i

    # ---------------------------------------------------------------
    # Kernel 2:
    #   x[i] += beta * A[j*n+i] * y[j]
    # Transposed to (j outer, i inner) so the inner loop is contiguous.
    # ---------------------------------------------------------------
.L2:
    movq    72(%rsp), %r13                # x
    movq    80(%rsp), %r14                # y
    vbroadcastsd 8(%rsp), %ymm5           # beta
    xorq    %rdi, %rdi                    # j = 0
    movq    %rsi, %r10                    # row pointer = A
.L2j:
    cmpq    %rbx, %rdi
    jge     .L3

    vbroadcastsd (%r14,%rdi,8), %ymm3     # y[j]
    movq    %rbx, %rax
    andq    $-4, %rax                     # n4
    xorq    %r11, %r11                    # i = 0
    cmpq    %rax, %r11
    jae     .L2tail
.L2i:
    vmovupd (%r10,%r11,8), %ymm0          # A[j*n+i..]
    vmulpd  %ymm5, %ymm0, %ymm0           # beta * A
    vmulpd  %ymm3, %ymm0, %ymm0           # (beta * A) * y[j]
    vaddpd  (%r13,%r11,8), %ymm0, %ymm0   # + x[i..]
    vmovupd %ymm0, (%r13,%r11,8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .L2i

.L2tail:
    cmpq    %rbx, %r11
    jae     .L2next
.L2t:
    vmovsd  (%r10,%r11,8), %xmm0
    vmulsd  8(%rsp), %xmm0, %xmm0         # beta * A
    vmulsd  (%r14,%rdi,8), %xmm0, %xmm0   # * y[j]
    vaddsd  (%r13,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r11,8)
    addq    $1, %r11
    cmpq    %rbx, %r11
    jb      .L2t

.L2next:
    leaq    (%r10,%rbx,8), %r10           # next row of A
    addq    $1, %rdi
    jmp     .L2j

    # ---------------------------------------------------------------
    # Kernel 3:  x[i] += z[i]
    # ---------------------------------------------------------------
.L3:
    movq    88(%rsp), %r15                # z
    xorq    %r11, %r11
    movq    %rbx, %rax
    andq    $-4, %rax
    cmpq    %rax, %r11
    jae     .L3tail
.L3v:
    vmovupd (%r15,%r11,8), %ymm0
    vaddpd  (%r13,%r11,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r11,8)
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .L3v

.L3tail:
    cmpq    %rbx, %r11
    jae     .L4
.L3t:
    vmovsd  (%r15,%r11,8), %xmm0
    vaddsd  (%r13,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r11,8)
    addq    $1, %r11
    cmpq    %rbx, %r11
    jb      .L3t

    # ---------------------------------------------------------------
    # Kernel 4:
    #   w[i] += alpha * sum_j ( A[i*n+j] * x[j] )
    # ---------------------------------------------------------------
.L4:
    movq    64(%rsp), %r12                # w
    xorq    %rdi, %rdi                    # i = 0
    movq    %rsi, %r10                    # row pointer = A
.L4i:
    cmpq    %rbx, %rdi
    jge     .Ldone

    vpxor   %ymm4, %ymm4, %ymm4           # accumulator 0
    vpxor   %ymm6, %ymm6, %ymm6           # accumulator 1
    vpxor   %ymm2, %ymm2, %ymm2           # scalar tail accumulator

    movq    %rbx, %rax
    andq    $-8, %rax                     # n8 = n & ~7
    xorq    %r11, %r11                    # j = 0
    cmpq    %rax, %r11
    jae     .L4tail
.L4j:
    vmovupd (%r10,%r11,8), %ymm0          # A[i*n+j..j+3]
    vmulpd  (%r13,%r11,8), %ymm0, %ymm0   # * x[j..j+3]
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%r10,%r11,8), %ymm1        # A[i*n+j+4..j+7]
    vmulpd  32(%r13,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm6, %ymm6
    addq    $8, %r11
    cmpq    %rax, %r11
    jb      .L4j

.L4tail:                                  # 0..7 remaining elements
    cmpq    %rbx, %r11
    jae     .L4acc
.L4t:
    vmovsd  (%r10,%r11,8), %xmm0
    vmulsd  (%r13,%r11,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $1, %r11
    cmpq    %rbx, %r11
    jb      .L4t

.L4acc:                                   # horizontal reduction
    vaddpd  %ymm6, %ymm4, %ymm4           # 4 partials
    vextractf128 $1, %ymm4, %xmm5         # high two
    vaddpd  %xmm4, %xmm5, %xmm5           # 2 partials
    vpermilpd $1, %xmm5, %xmm4            # swap
    vaddsd  %xmm4, %xmm5, %xmm5           # full sum
    vaddsd  %xmm2, %xmm5, %xmm5           # + scalar tail
    vmulsd  (%rsp), %xmm5, %xmm5          # alpha * sum
    vaddsd  (%r12,%rdi,8), %xmm5, %xmm5   # + w[i]
    vmovsd  %xmm5, (%r12,%rdi,8)

    leaq    (%r10,%rbx,8), %r10           # next row of A
    addq    $1, %rdi
    jmp     .L4i

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits

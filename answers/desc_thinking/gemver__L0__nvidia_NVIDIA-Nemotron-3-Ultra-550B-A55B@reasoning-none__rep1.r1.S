.section .text
.global gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    # --- Prologue ---
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- Register mapping ---
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # Stack args: w, x, y, z

    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r14        # r14 = A
    movq    %rdx, %r13        # r13 = u1
    movq    %rcx, %r12        # r12 = v1
    movq    %r8,  %r11        # r11 = u2
    movq    %r9,  %r10        # r10 = v2

    movq    16(%rbp), %r9     # r9 = w
    movq    24(%rbp), %r8     # r8 = x
    movq    32(%rbp), %rcx    # rcx = y
    movq    40(%rbp), %rdx    # rdx = z

    vmovsd  %xmm0, %xmm6      # xmm6 = alpha
    vmovsd  %xmm1, %xmm7      # xmm7 = beta

    testq   %r15, %r15
    jle     .Lexit

    # ============================================================
    # Kernel 1: A = A + u1*v1^T + u2*v2^T
    # ============================================================
    xorq    %rax, %rax        # i = 0
.Louter1:
    # Load u1[i], u2[i]
    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r11,%rax,8), %xmm1
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [u1[i], u1[i], u1[i], u1[i]]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = [u2[i], u2[i], u2[i], u2[i]]

    leaq    (%r14,%rax,8), %rdi   # rdi = A + i*n (base for row i)
    xorq    %rbx, %rbx            # j = 0
.Linner1:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r12,%rbx,8), %ymm2
    vmovupd (%r10,%rbx,8), %ymm3

    # Load A[i, j:j+3]
    vmovupd (%rdi,%rbx,8), %ymm4

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm2, %ymm0, %ymm5
    vfmadd231pd %ymm3, %ymm1, %ymm5

    # Add to A
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rbx,8)

    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .Linner1

    # Remainder loop for n % 4
    cmpq    %r15, %rbx
    jge     .Lnext_i1
.Lrem1:
    vmovsd  (%r12,%rbx,8), %xmm2
    vmovsd  (%r10,%rbx,8), %xmm3
    vmovsd  (%rdi,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm0, %xmm5
    vfmadd231sd %xmm3, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lrem1

.Lnext_i1:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Louter1

    # ============================================================
    # Kernel 2: x = x + beta * A^T * y
    # ============================================================
    # Initialize xmm5 = beta
    vmovsd  %xmm7, %xmm5

    xorq    %rax, %rax        # j = 0
.Louter2:
    # Load y[j]
    vmovsd  (%rcx,%rax,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0     # xmm0 = beta * y[j]

    vbroadcastsd %xmm0, %ymm0       # ymm0 = [beta*y[j]] x4

    leaq    (%r14,%rax,8), %rdi     # rdi = A + j*n (row j)
    xorq    %rbx, %rbx              # i = 0
.Linner2:
    # Load x[i:i+3]
    vmovupd (%r8,%rbx,8), %ymm1
    # Load A[j, i:i+3] (row j, columns i)
    vmovupd (%rdi,%rbx,8), %ymm2

    vfmadd231pd %ymm2, %ymm0, %ymm1
    vmovupd %ymm1, (%r8,%rbx,8)

    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .Linner2

    # Remainder
    cmpq    %r15, %rbx
    jge     .Lnext_j2
.Lrem2:
    vmovsd  (%r8,%rbx,8), %xmm1
    vmovsd  (%rdi,%rbx,8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lrem2

.Lnext_j2:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Louter2

    # ============================================================
    # Kernel 3: x = x + z
    # ============================================================
    xorq    %rax, %rax
.Lloop3:
    vmovupd (%r8,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lloop3

    cmpq    %r15, %rax
    jge     .Lkernel4
.Lrem3:
    vmovsd  (%r8,%rax,8), %xmm0
    vmovsd  (%rdx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lrem3

    # ============================================================
    # Kernel 4: w = w + alpha * A * x
    # ============================================================
.Lkernel4:
    vmovsd  %xmm6, %xmm5      # xmm5 = alpha

    xorq    %rax, %rax        # i = 0
.Louter4:
    vxorpd  %ymm0, %ymm0, %ymm0   # acc = 0
    leaq    (%r14,%rax,8), %rdi   # rdi = A + i*n
    xorq    %rbx, %rbx            # j = 0
.Linner4:
    vmovupd (%rdi,%rbx,8), %ymm1  # A[i, j:j+3]
    vmovupd (%r8,%rbx,8),  %ymm2  # x[j:j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rbx
    cmpq    %r15, %rbx
    jl      .Linner4

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0   # * alpha

    # Add to w[i]
    vmovsd  (%r9,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)

    # Remainder for n % 4
    vxorpd  %xmm0, %xmm0, %xmm0
    cmpq    %r15, %rbx
    jge     .Lnext_i4
.Lrem4:
    vmovsd  (%rdi,%rbx,8), %xmm1
    vmovsd  (%r8,%rbx,8),  %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lrem4
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r9,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)

.Lnext_i4:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Louter4

.Lexit:
    # --- Epilogue ---
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver

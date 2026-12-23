.text
.globl mvt
.type mvt, @function
mvt:
    # ------------------------------------------------------------
    # System V AMD64 ABI register mapping:
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A (row-major, n x n)
    # ------------------------------------------------------------
    # Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
    # ------------------------------------------------------------

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r12          # r12 = y_1
    movq    %r8,  %rbp          # rbp  = y_2
    movq    %r9,  %rbx          # rbx  = A

    testq   %r15, %r15
    jle     .Ldone              # n <= 0 (safe guard)

    # ------------------------------------------------------------
    # Loop 1: x1 += A * y_1  (row-wise, vectorized with AVX2)
    # ------------------------------------------------------------
    xorl    %eax, %eax            # i = 0
.Lrow_loop:
    movq    %rax, %rcx
    imulq   %r15, %rcx            # rcx = i * n
    leaq    (%rbx,%rcx,8), %rsi   # rsi = &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)
    xorl    %edx, %edx            # k = 0
.Lrow_inner:
    vmovupd (%rsi,%rdx,8), %ymm1      # A[i*n + k .. k+3]
    vmovupd (%r12,%rdx,8), %ymm2      # y_1[k .. k+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0   # acc += A * y_1
    addq    $4, %rdx
    cmpq    %r15, %rdx
    jb      .Lrow_inner

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add x1[i] and store
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)

    incq    %rax
    cmpq    %r15, %rax
    jne     .Lrow_loop

    # ------------------------------------------------------------
    # Loop 2: x2 += A^T * y_2  (column-wise, scalar)
    # ------------------------------------------------------------
    xorl    %eax, %eax            # i = 0
.Lcol_loop:
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator
    vmovsd  (%r13,%rax,8), %xmm0  # load x2[i]

    xorl    %ecx, %ecx            # k = 0
.Lcol_inner:
    # Load A[k*n + i]
    movq    %rcx, %rdx
    imulq   %r15, %rdx            # rdx = k * n
    addq    %rax, %rdx            # rdx = k*n + i
    movsd   (%rbx,%rdx,8), %xmm1  # A[k*n + i]
    mulsd   (%rbp,%rcx,8), %xmm1  # * y_2[k]
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Lcol_inner

    vmovsd  %xmm0, (%r13,%rax,8)  # store x2[i]

    incq    %rax
    cmpq    %r15, %rax
    jne     .Lcol_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt

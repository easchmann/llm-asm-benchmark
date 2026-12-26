    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # args: %rdi=m, %rsi=n, %rdx=A, %rcx=x, %r8=y, %r9=tmp

    # Zero y[0..n-1]
    xorl    %eax, %eax
    movq    %rsi, %rcx           # n
    testq   %rcx, %rcx
    jz      .Lzero_done
    pxor    %xmm0, %xmm0
    movq    %r8, %rbx
    movq    %rcx, %r10
    shrq    $3, %r10              # 8 elements per batch
    jz      .Lzero_head
.Lzero_loop:
    vmovups %ymm0, (%rbx)
    addq    $32, %rbx
    decq    %r10
    jnz     .Lzero_loop
.Lzero_head:
    movq    %rcx, %r10
    andq    $7, %r10
.Lzero_tail:
    testq   %r10, %r10
    jz      .Lzero_done
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %r10
    jmp     .Lzero_tail
.Lzero_done:

    # Preserve m and n in callee-saved registers
    movq    %rdi, %r12           # r12 = m
    movq    %rsi, %r13           # r13 = n

    # Main loop over rows
    xorl    %r14d, %r14d         # r14 = i = 0
.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Ldone

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    # A row base = A + i*n*8
    movq    %rdx, %rbx           # base A
    imulq   %r13, %r14, %r10     # i*n
    leaq    (%rbx,%r10,8), %rbx  # A + i*n*8

    pxor    %xmm0, %xmm0         # accumulator
    xorl    %r15d, %r15d         # j = 0

.Ltmp_inner:
    cmpq    %r13, %r15
    jge     .Ltmp_done
    vmovsd  (%rbx,%r15,8), %xmm1
    vmovsd  (%rcx,%r15,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r15
    jmp     .Ltmp_inner

.Ltmp_done:
    vmovsd  %xmm0, (%r9,%r14,8)   # tmp[i] stored

    # Now update y[j] += A[i][j] * tmp[i] for all j
    # tmp_i already in xmm0; broadcast to ymm0
    vbroadcastsd %xmm0, %ymm0

    xorl    %r15d, %r15d         # j = 0
    movq    %r13, %r10
    shrq    $2, %r10              # number of 4-element chunks
    jz      .Ly_scalar

.Ly_vector:
    vmovupd (%rbx,%r15,8), %ymm1       # A[i][j..j+3]
    vmovupd (%r8,%r15,8), %ymm2        # y[j..j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2    # y += A*tmp
    vmovupd %ymm2, (%r8,%r15,8)
    addq    $4, %r15
    decq    %r10
    jnz     .Ly_vector

.Ly_scalar:
    cmpq    %r13, %r15
    jge     .Ly_done
.Ly_scalar_loop:
    vmovsd  (%rbx,%r15,8), %xmm1
    vmovsd  (%r8,%r15,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%r8,%r15,8)
    incq    %r15
    cmpq    %r13, %r15
    jl      .Ly_scalar_loop

.Ly_done:
    incq    %r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size atax, .-atax

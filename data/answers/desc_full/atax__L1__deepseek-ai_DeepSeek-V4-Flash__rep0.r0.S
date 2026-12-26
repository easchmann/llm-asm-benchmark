    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # args: %rdi=m, %rsi=n, %rdx=A, %rcx=x, %r8=y, %r9=tmp

    # zero y[0..n-1]
    xorl    %eax, %eax
.Lzero_y:
    movq    %r8, %rbx
    movq    %rsi, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_done
    pxor    %xmm0, %xmm0
    movq    %rcx, %r10
    shrq    $2, %r10
    jz      .Lzero_head
.Lzero_loop:
    movups  %xmm0, (%rbx)
    addq    $16, %rbx
    decq    %r10
    jnz     .Lzero_loop
.Lzero_head:
    movq    %rcx, %r10
    andq    $3, %r10
.Lzero_tail:
    testq   %r10, %r10
    jz      .Lzero_done
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %r10
    jmp     .Lzero_tail
.Lzero_done:

    # m in rdi, n in rsi
    # prepare for row loop: i = 0
    xorl    %r14d, %r14d      # r14 = i
    movq    %rdi, %r12         # r12 = m
    movq    %rsi, %r13         # r13 = n
.Lrow_loop:
    cmpq    %r12, %r14
    jge     .Ldone

    # compute tmp[i] = sum_j A[i][j] * x[j]
    pxor    %xmm0, %xmm0       # accumulator
    movq    %rdx, %rbx         # base A
    imulq   %r13, %r14, %r10   # i*n
    leaq    (%rbx,%r10,8), %rbx # A + i*n*8
    xorl    %r15d, %r15d       # j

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

    # now update y[j] += A[i][j] * tmp[i] for all j
    # tmp_i already in xmm0
    vbroadcastsd %xmm0, %ymm0
    xorl    %r15d, %r15d
.Ly_inner:
    cmpq    %r13, %r15
    jge     .Ly_done
    leaq    (%rbx,%r15,8), %r10
    vmovupd (%r10), %ymm1                    # load 4 A[i][j].. (unrolled maybe)
    vmovupd (%r8,%r15,8), %ymm2              # load y[j]..
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r8,%r15,8)
    addq    $4, %r15
    # handle tail manually if needed
    cmpq    %r13, %r15
    jge     .Ly_done
    # scalar tail for remaining elements
.Ly_tail:
    vmovsd  (%rbx,%r15,8), %xmm1
    vmovsd  (%r8,%r15,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%r8,%r15,8)
    incq    %r15
    cmpq    %r13, %r15
    jl      .Ly_tail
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

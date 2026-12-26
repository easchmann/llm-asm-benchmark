    .text
    .globl atax
    .type atax, @function
    .section .note.GNU-stack,"",@progbits

    .p2align 4
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Parameters: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %rbx      # A
    movq    %rcx, %r14      # x
    movq    %r8,  %r15      # y
    # r9 = tmp

    # ============================================================
    # Step 1: tmp = A * x
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # ============================================================
    movq    $0, %r10        # i = 0

.Ls1_outer:
    cmpq    %r12, %r10
    je      .Ls1_done

    # rax = &A[i*n]
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax

    movq    %r14, %rcx      # pointer into x
    movq    %r13, %rdx      # count = n

    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector main loop (4 doubles per iteration)
    shrq    $2, %rdx

.Ls1_vec:
    testq   %rdx, %rdx
    jz      .Ls1_scalar
    vmovupd %ymm1, (%rax)
    vmovupd %ymm2, (%rcx)
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jmp     .Ls1_vec

    # Scalar tail (n mod 4 remaining elements)
.Ls1_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx

.Ls1_scalar_loop:
    testq   %rdx, %rdx
    jz      .Ls1_reduce
    vmovsd  %xmm1, (%rax)
    vmovsd  %xmm2, (%rcx)
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jmp     .Ls1_scalar_loop

.Ls1_reduce:
    # Reduce ymm0 (4 lanes) to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd    %xmm4, %xmm0, %xmm0
    vhaddpd   %xmm0, %xmm0, %xmm0
    vmovsd    %xmm0, (%r9, %r10, 8)

    incq    %r10
    jmp     .Ls1_outer

.Ls1_done:

    # ============================================================
    # Step 2: y = A^T * tmp
    #   Zero y, then for each row i: y[j] += A[i,j]*tmp[i]
    # ============================================================

    # Zero y[0..n-1]
    movq    %r15, %rcx
    movq    %r13, %rdx
    shrq    $2, %rdx
    vxorpd  %ymm1, %ymm1, %ymm1

.Lzero_vec:
    testq   %rdx, %rdx
    jz      .Lzero_scalar
    vmovupd %ymm1, (%rcx)
    addq    $32, %rcx
    decq    %rdx
    jmp     .Lzero_vec

.Lzero_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx
    vxorpd  %xmm1, %xmm1, %xmm1

.Lzero_scalar_loop:
    testq   %rdx, %rdx
    jz      .Ls2_start
    vmovsd  %xmm1, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lzero_scalar_loop

.Ls2_start:
    movq    $0, %r10        # i = 0

.Ls2_outer:
    cmpq    %r12, %r10
    je      .Ls2_done

    # Broadcast tmp[i] into ymm1
    vmovsd  %xmm1, (%r9, %r10, 8)
    vbroadcastsd %xmm1, %ymm1

    # rax = &A[i*n]
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %rbx, %rax

    movq    %r15, %rcx      # pointer into y
    movq    %r13, %rdx      # count = n
    shrq    $2, %rdx

    # Vector main loop
.Ls2_vec:
    testq   %rdx, %rdx
    jz      .Ls2_scalar
    vmovupd %ymm2, (%rax)
    vmulpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm3, (%rcx)
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jmp     .Ls2_vec

    # Scalar tail
.Ls2_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx

.Ls2_scalar_loop:
    testq   %rdx, %rdx
    jz      .Ls2_next_i
    vmovsd  %xmm2, (%rax)
    vmovsd  %xmm3, (%rcx)
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jmp     .Ls2_scalar_loop

.Ls2_next_i:
    incq    %r10
    jmp     .Ls2_outer

.Ls2_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax

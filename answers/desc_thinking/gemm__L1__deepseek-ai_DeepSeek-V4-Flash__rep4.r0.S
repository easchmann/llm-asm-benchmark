    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp                 # alignment

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Store constants
    movsd   %xmm0, -8(%rbp)           # alpha
    movsd   %xmm1, -16(%rbp)          # beta

    # Register map:
    # r10 = C, r11 = A, r12 = B
    # r13 = ni, r14 = nj, r15 = nk
    movq    %rdi, %r13
    movq    %rsi, %r14
    movq    %rdx, %r15
    movq    %rcx, %r10
    movq    %r8,  %r11
    movq    %r9,  %r12

    # Loop over rows i = 0 .. ni-1
    xorl    %ebx, %ebx                # i = 0
.Lrow_loop:
    cmpq    %r13, %rbx
    jge     .Ldone

    # Row offset for C and A: i * nj and i * nk
    movq    %rbx, %rax
    imulq   %r14, %rax                # i * nj
    leaq    (%r10, %rax, 8), %rsi     # C_row = C + i*nj

    imulq   %r15, %rbx                # i * nk (careful: overwrite? We'll use separate)

    # We clobber rbx? Keep it across loops: need to save.
    # Let's use rbx as i-pointer, but need i*nk separately.
    # Just recompute: rbx is i, but we optimized poorly above. Let's redo.
    # Actually fix: recompute row pointers properly.

    # At this point rbx = i (but we just changed it). Fix by restoring.
    xorl    %ebx, %ebx                # i = 0
.Lrow_loop2:
    cmpq    %r13, %rbx
    jge     .Ldone

    # Row offset for C: i * nj
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r10, %rax, 8), %rsi     # C_row = C + i*nj

    # Row offset for A: i * nk
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r11, %rax, 8), %rdi     # A_row = A + i*nk

    # First: C[i][j] *= beta for all j
    movq    %rsi, %r12                # C_row pointer (save)
    movq    %r14, %r8                 # nj count
    movsd   -16(%rbp), %xmm1          # beta

    # If nj is small, handle scalar; else vectorized
    cmpq    $8, %r8
    jl      .Lbeta_scalar

    # Vectorized: process 8 doubles at a time
    vbroadcastsd %xmm1, %ymm2         # broadcast beta
    movq    %r8, %rax
    shrq    $3, %rax                  # count of 8-blocks
    movq    %r8, %rcx
    andq    $7, %rcx                  # remainder

    .Lbeta_vec_loop:
        testq   %rax, %rax
        jz      .Lbeta_vec_done
        vmovupd (%r12), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r12)
        addq    $64, %r12
        decq    %rax
        jmp     .Lbeta_vec_loop
    .Lbeta_vec_done:
        # scalar remainder
        testq   %rcx, %rcx
        jz      .Lbeta_done
    .Lbeta_scalar:
        movsd   -16(%rbp), %xmm1
    .Lbeta_scalar_loop:
        movsd   (%r12), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, (%r12)
        addq    $8, %r12
        decq    %r8
        jnz     .Lbeta_scalar_loop
    .Lbeta_done:

    # Now perform C[i][j] += alpha * sum_k A[i][k] * B[k][j]
    # For each k = 0 .. nk-1:
    xorl    %r8d, %r8d                # k = 0
    movq    %rsi, %r12                # reset C_row pointer

.Lk_loop:
    cmpq    %r15, %r8
    jge     .Lk_done

    # Load scalar A[i][k] * alpha
    movsd   (%rdi), %xmm0             # A[i][k]
    mulsd   -8(%rbp), %xmm0           # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm3         # broadcast to all elements

    # B_row = B + k*nj
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r12, %rax, 8), %r9      # B[k] = B + k*nj

    # Now add alpha*A[i][k] * B[k][j] to each C[i][j]
    movq    %r14, %rdx                # nj
    cmpq    $8, %rdx
    jl      .Ladd_scalar

    movq    %rdx, %rax
    shrq    $3, %rax                  # 8-blocks
    andq    $7, %rdx                  # remainder

    .Ladd_vec_loop:
        testq   %rax, %rax
        jz      .Ladd_vec_done
        vmovupd (%r9), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r12), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r12)
        addq    $64, %r9
        addq    $64, %r12
        decq    %rax
        jmp     .Ladd_vec_loop
    .Ladd_vec_done:
        testq   %rdx, %rdx
        jz      .Ladd_done
    .Ladd_scalar:
        movq    %r14, %rdx
    .Ladd_scalar_loop:
        movsd   (%r9), %xmm0
        mulsd   %xmm3, %xmm0          # note: xmm3 is broadcast alpha*A
        addsd   (%r12), %xmm0
        movsd   %xmm0, (%r12)
        addq    $8, %r9
        addq    $8, %r12
        decq    %rdx
        jnz     .Ladd_scalar_loop
    .Ladd_done:

    # Advance k and A row pointer
    incq    %r8
    addq    $8, %rdi                  # next A element
    movq    %rsi, %r12                # reset C row pointer for next k
    jmp     .Lk_loop

.Lk_done:
    # Next i
    incq    %rbx
    jmp     .Lrow_loop2

.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm

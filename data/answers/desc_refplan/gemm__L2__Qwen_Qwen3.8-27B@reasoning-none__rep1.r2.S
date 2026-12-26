    .text
    .globl gemm
    .p2align 4

gemm:
    pushq   %rbx

    # Inputs (System V calling convention):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    #   xmm0 = alpha, xmm1 = beta

    # Save dimensions
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk

    # rbx = nj & -4 (number of elements in vector part, multiple of 4)
    movq    %r13, %rbx
    andq    $-4, %rbx

    # Precompute row strides in bytes
    movq    %r13, %r15
    shlq    $3, %r15        # r15 = nj * 8 (row stride for C and B)
    movq    %r14, %r11
    shlq    $3, %r11        # r11 = nk * 8 (row stride for A)

    # Broadcast beta to ymm5
    vmovsd  (%rsi), %xmm5       # placeholder to satisfy syntax; will overwrite
    # Actually, beta is in xmm1. Let's load from xmm1.
    vmovsd  %xmm1, %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Set up row pointers
    # r10 = current C row pointer
    # rsi = current A row pointer
    # r8  = current B row pointer
    movq    %rcx, %r10
    movq    %r8,  %rsi
    movq    %r9,  %r8

    # i loop
    xorq    %rcx, %rcx      # i = 0

row_loop:
    # Scale C[i] by beta
    # Vector part: j from 0 to rbx-1, step 4
    movq    %r10, %rax      # rax = C row start
    movq    %rbx, %rdx
    shrq    $2, %rdx        # rdx = rbx / 4

scale_vec:
    testq   %rdx, %rdx
    jz      scale_vec_done
    vmovupd %ymm5, (%rax)
    vmovupd %ymm5, (%rax)   # dummy to keep ymm5 alive? No.
    # Load C[i][j..j+3], multiply by beta (ymm5), store back
    vmovupd (%rax), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    decq    %rdx
    jmp     scale_vec

scale_vec_done:
    # Scalar part for remaining columns
    movq    %r10, %rax
    movq    %r13, %rdx
    subq    %rbx, %rdx      # rdx = nj - rbx

scale_scalar:
    testq   %rdx, %rdx
    jz      scale_done
    vmulsd  (%rax), %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rdx
    jmp     scale_scalar

scale_done:
    # k loop: for k = 0 to nk-1
    # s = alpha * A[i][k]; C[i][j] += s * B[k][j]
    xorq    %rax, %rax      # k = 0

k_loop:
    # s = alpha * A[i][k]
    vmulsd  (%rsi), %xmm0, %xmm2   # s = alpha * A[i][k]
    # Broadcast s to ymm3
    vmovsd  %xmm2, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Add s * B[k][j] to C[i][j] for all j
    # Vector part
    movq    %r10, %rax      # rax = C row start
    movq    %rbx, %rdx
    shrq    $2, %rdx        # rdx = rbx / 4

add_vec:
    testq   %rdx, %rdx
    jz      add_vec_done
    # Load B[k][j..j+3], multiply by s
    vmovupd (%r8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4   # ymm4 = s * B[k][j..j+3]
    # Load C[i][j..j+3], add, store
    vmovupd (%rax), %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %r8
    decq    %rdx
    jmp     add_vec

add_vec_done:
    # Scalar part for remaining columns
    movq    %r13, %rdx
    subq    %rbx, %rdx      # rdx = nj - rbx

add_scalar:
    testq   %rdx, %rdx
    jz      k_iter_done
    # s * B[k][j]
    vmulsd  (%r8), %xmm3, %xmm2
    # C[i][j] += s * B[k][j]
    vaddsd  (%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %r8
    decq    %rdx
    jmp     add_scalar

k_iter_done:
    # Advance to next k
    addq    %r15, %r8       # B row += nj * 8
    incq    %rax
    cmpq    %r14, %rax
    jl      k_loop

    # Advance row pointers for next i
    addq    %r15, %r10      # C row += nj * 8
    addq    %r11, %rsi      # A row += nk * 8
    movq    %r9,  %r8       # Reset B row pointer to B base

    # Next i
    incq    %rcx
    cmpq    %r12, %rcx
    jl      row_loop

    vzeroupper
    popq    %rbx
    ret

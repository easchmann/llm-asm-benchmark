    .text
    .globl gemm
    .p2align 4

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Inputs (System V calling convention):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    #   xmm0 = alpha, xmm1 = beta

    # Save dimensions to callee-saved registers
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk

    # rbx = nj & -4 (number of elements in vector part, multiple of 4)
    movq    %r13, %rbx
    andq    $-4, %rbx

    # r15 = nj - rbx (number of elements in scalar part)
    movq    %r13, %r15
    subq    %rbx, %r15

    # Precompute row strides in bytes
    movq    %r13, %rax
    shlq    $3, %rax        # rax = nj * 8 (row stride for C and B)
    movq    %rax, %r15      # r15 = stride for C/B (we'll recompute below if needed, but let's use a different reg)
    
    # Actually, let's use r11 for nk*8 and r15 for nj*8
    # Wait, I used r15 for the scalar count. Let me re-organize.
    
    # Let's use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nj * 8 (stride for C and B)
    # rbx = nj & -4
    
    # Recompute r15 as stride
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r15      # r15 = nj * 8

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Set up row pointers
    # r10 = current C row pointer
    # rsi = current A row pointer (will advance)
    # r8  = current B row pointer (resets each i loop)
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
    vbroadcastsd %xmm2, %ymm3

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
    # A row advances by nk * 8
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %rsi      # A row += nk * 8
    movq    %r9,  %r8       # Reset B row pointer to B base

    # Next i
    incq    %rcx
    cmpq    %r12, %rcx
    jl      row_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

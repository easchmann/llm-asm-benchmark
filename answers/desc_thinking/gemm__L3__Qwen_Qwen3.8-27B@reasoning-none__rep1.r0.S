    .globl gemm
    .text
    .p2align 4

gemm:
    # Arguments (System V AMD64 ABI):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B

    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp

    movq    %rdi, %rbx      # rbx = ni
    movq    %rsi, %r14      # r14 = nj
    movq    %rdx, %r13      # r13 = nk
    movq    %rcx, %r12      # r12 = C
    movq    %r8,  %r15      # r15 = A

    # Allocate stack space for B pointer
    subq    $16, %rsp
    movq    %r9, 0(%rsp)    # [rsp] = B pointer

    # i = 0
    xorl    %ecx, %ecx      # rcx = i = 0

    .Louter_i:
        cmpq    %rbx, %rcx
        jge     .Ldone

        # Precompute row pointers for this i
        # A_row = A + i * nk
        # C_row = C + i * nj
        # B is accessed by column j, so no simple row pointer

        # i * nk
        movq    %rcx, %rax
        imulq   %r13, %rax          # rax = i * nk
        leaq    (%r15, %rax, 8), %r8  # r8 = A_row (A + i*nk)
        
        # i * nj
        movq    %rcx, %rax
        imulq   %r14, %rax          # rax = i * nj
        leaq    (%r12, %rax, 8), %r9  # r9 = C_row (C + i*nj)

        # j = 0
        xorl    %edi, %edi          # rdi = j = 0

        .Lmid_j:
            cmpq    %r14, %rdi
            jge     .Lnext_i

            # For this (i, j), compute dot product over k
            xorl    %edx, %edx      # rdx = k = 0
            xorps   %xmm2, %xmm2    # xmm2 = acc = 0.0

            # Load B pointer
            movq    0(%rsp), %rsi   # rsi = B pointer

            .Linner_k:
                cmpq    %r13, %rdx
                jge     .Lend_k

                # Load A[i][k] = A_row + k * 8
                movsd   (%r8, %rdx, 8), %xmm3   # xmm3 = A[i][k]

                # Load B[k][j] = B + (k * nj + j) * 8
                # Compute k * nj + j
                movq    %rdx, %rax
                imulq   %r14, %rax          # rax = k * nj
                addq    %rdi, %rax          # rax = k * nj + j
                movsd   (%rsi, %rax, 8), %xmm4   # xmm4 = B[k][j]

                # acc += A[i][k] * B[k][j]
                mulsd   %xmm3, %xmm4        # xmm4 = A[i][k] * B[k][j]
                addsd   %xmm4, %xmm2        # xmm2 += product

                incq    %rdx
                jmp     .Linner_k

            .Lend_k:
                # xmm2 = sum_{k} A[i][k] * B[k][j]
                # C[i][j] = beta * C[i][j] + alpha * acc
                # Load C[i][j] = C_row + j * 8
                movsd   (%r9, %rdi, 8), %xmm3   # xmm3 = C[i][j]
                
                mulsd   %xmm1, %xmm3            # xmm3 = beta * C[i][j]
                mulsd   %xmm0, %xmm2            # xmm2 = alpha * acc
                addsd   %xmm3, %xmm2            # xmm2 = beta*C[i][j] + alpha*acc
                
                movsd   %xmm2, (%r9, %rdi, 8)   # C[i][j] = xmm2

                # Next j
                incq    %rdi
                jmp     .Lmid_j

        .Lnext_i:
            incq    %rcx
            jmp     .Louter_i

    .Ldone:
        addq    $16, %rsp
        popq    %rbx
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        popq    %rbp
        ret

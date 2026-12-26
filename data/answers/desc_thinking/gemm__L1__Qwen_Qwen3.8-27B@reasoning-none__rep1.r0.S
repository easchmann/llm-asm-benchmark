/*
 * gemm: C = beta*C + alpha*A*B
 * A: ni x nk, B: nk x nj, C: ni x nj (all row-major)
 *
 * System V calling convention:
 *   %rdi = ni
 *   %rsi = nj
 *   %rdx = nk
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %rcx = C
 *   %r8  = A
 *   %r9  = B
 */

    .globl gemm
    .text
    .p2align 4

gemm:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # Save alpha and beta in callee-saved registers
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)

    # Arguments on stack (after the pushed registers):
    # rsp+0  = saved rax
    # rsp+8  = saved rbx
    # rsp+16 = saved r12
    # rsp+24 = saved r13
    # rsp+32 = saved r14
    # rsp+40 = saved r15
    # rsp+48 = saved rbp
    # rsp+56 = alpha (xmm)
    # rsp+64 = beta (xmm)
    # rsp+72 = ni  (%rdi)
    # rsp+80 = nj  (%rsi)
    # rsp+88 = nk  (%rdx)
    # rsp+96 = C   (%rcx)
    # rsp+104 = A  (%r8)
    # rsp+112 = B  (%r9)

    movq    72(%rsp),  %r11    # ni
    movq    80(%rsp),  %r10    # nj
    movq    88(%rsp),  %r12    # nk
    movq    96(%rsp),  %r13    # C
    movq    104(%rsp), %r14    # A
    movq    112(%rsp), %r15    # B
    movsd   56(%rsp),  %xmm2   # alpha
    movsd   64(%rsp),  %xmm3   # beta

    # r11 = ni, r10 = nj, r12 = nk, r13 = C, r14 = A, r15 = B
    # xmm2 = alpha, xmm3 = beta

    # We'll iterate over i (rows of C), k (columns of A / rows of B), j (columns of C)
    # For each (i,k): accumulate alpha * A[i,k] * B[k,j] into C[i,j] for all j
    # Before starting, multiply C by beta

    # First: C[i,j] *= beta for all i, j
    # Loop over i, then j

    # i = 0
    xorl    %eax, %eax         # i = 0
    je      .L_beta_done       # if ni == 0 skip, but ni >= 1 so always do
    .L_beta_i_loop:
        # j = 0
        xorl    %ecx, %ecx     # j = 0
        .L_beta_j_loop:
            # C[i][j] is at C + i*nj*8 + j*8
            # Compute offset: rax * r10 + rcx, then * 8
            movq    %rax, %rbx
            imulq   %r10, %rbx    # i * nj
            addq    %rcx, %rbx    # + j
            movsd   (%r13,%rbx,8), %xmm4
            mulsd   %xmm3, %xmm4  # * beta
            movsd   %xmm4, (%r13,%rbx,8)

            incq    %rcx
            cmpq    %r10, %rcx
            jne     .L_beta_j_loop
        # i++
        incq    %rax
        cmpq    %r11, %rax
        jne     .L_beta_i_loop
    .L_beta_done:

    # Now do the GEMM: for i, for k, for j:
    #   C[i,j] += alpha * A[i,k] * B[k,j]

    # i = 0
    xorl    %eax, %eax         # i = 0
    .L_i_loop:
        # k = 0
        xorl    %ecx, %ecx     # k = 0
        .L_k_loop:
            # Load A[i][k]
            # A is ni x nk, element (i,k) at i*nk + k
            movq    %rax, %rbx
            imulq   %r12, %rbx    # i * nk
            addq    %rcx, %rbx    # + k
            movsd   (%r14,%rbx,8), %xmm4   # A[i][k]
            mulsd   %xmm2, %xmm4  # alpha * A[i][k]

            # Now for each j: C[i,j] += xmm4 * B[k,j]
            # B is nk x nj, element (k,j) at k*nj + j
            # C[i,j] at i*nj + j
            xorl    %edx, %edx   # j = 0
            .L_j_loop:
                # B[k][j] at k*nj + j
                movq    %rcx, %r8
                imulq   %r10, %r8     # k * nj
                addq    %rdx, %r8     # + j
                movsd   (%r15,%r8,8), %xmm5   # B[k][j]
                mulsd   %xmm4, %xmm5  # (alpha*A[i][k]) * B[k][j]

                # C[i][j] at i*nj + j
                movq    %rax, %r9
                imulq   %r10, %r9     # i * nj
                addq    %rdx, %r9     # + j
                movsd   (%r13,%r9,8), %xmm6
                addsd   %xmm5, %xmm6  # C[i][j] += ...
                movsd   %xmm6, (%r13,%r9,8)

                incq    %rdx
                cmpq    %r10, %rdx
                jne     .L_j_loop

            incq    %rcx
            cmpq    %r12, %rcx
            jne     .L_k_loop

        incq    %rax
        cmpq    %r11, %rax
        jne     .L_i_loop

    # Cleanup
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits

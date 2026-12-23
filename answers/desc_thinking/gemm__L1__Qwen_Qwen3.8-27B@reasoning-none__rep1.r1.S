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
    # Stack after pushes:
    # rsp+0  = saved rax
    # rsp+8  = saved rbx
    # rsp+16 = saved r12
    # rsp+24 = saved r13
    # rsp+32 = saved r14
    # rsp+40 = saved r15
    # rsp+48 = saved rbp
    # rsp+56 = alpha (xmm)
    # rsp+64 = beta (xmm)
    movsd   %xmm0, 56(%rsp)
    movsd   %xmm1, 64(%rsp)

    # Arguments on stack (after the pushed registers):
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
    .L_beta_i_loop:
        # j = 0
        xorl    %ecx, %ecx     # j = 0
        # Precompute C row base: i * nj * 8
        movq    %rax, %rbx
        imulq   %r10, %rbx     # i * nj
        # rbx = i * nj (index offset)
        .L_beta_j_loop:
            # C[i][j] is at C + (i*nj + j)*8 = C + rbx*8 + rcx*8
            # Use: C + rbx*8 + rcx*8
            # But we need to compute address: r13 + rbx*8 + rcx*8
            # Actually: movsd (r13, rbx, 8) doesn't work with 3 operands like that
            # Address = r13 + rbx*8 + rcx*8
            # We can do: movq r13, rax; lea (rbx*8 + rcx*8)(r13), ...
            # Simpler: compute offset = (rbx + rcx) * 8
            # Or: use two-level: base = r13 + rbx*8, then add rcx*8
            # Let's just compute: offset = (rbx + rcx) << 3
            addq    %rcx, %rbx    # rbx = i*nj + j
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

    # Now do the GEMM: for i, for k, for j:
    #   C[i,j] += alpha * A[i,k] * B[k,j]

    xorl    %eax, %eax         # i = 0
    .L_i_loop:
        # Precompute C row base: i * nj
        movq    %rax, %rbx
        imulq   %r10, %rbx     # rbx = i * nj

        # k = 0
        xorl    %ecx, %ecx     # k = 0
        # Precompute A row base: i * nk
        movq    %rax, %rdx
        imulq   %r12, %rdx     # rdx = i * nk

        .L_k_loop:
            # Load A[i][k] at A + (i*nk + k) * 8 = A + (rdx + rcx) * 8
            addq    %rcx, %rdx    # rdx = i*nk + k
            movsd   (%r14,%rdx,8), %xmm4   # A[i][k]
            # Restore rdx for next iteration? No, we'll recompute.
            # Actually, we can't reuse rdx like that. Let's use a temp.
            # Let me redo: use rbx for C row, and compute A and B offsets carefully.

            # Let's restart this section more carefully.

            # A[i][k]: index = i*nk + k
            # B[k][j]: index = k*nj + j
            # C[i][j]: index = i*nj + j

            # We have: rax = i, rcx = k
            # Precomputed: rbx = i*nj (C row base)
            # A row base: i*nk
            # B row base: k*nj

            # For A[i][k]:
            movq    %rax, %rdx
            imulq   %r12, %rdx     # rdx = i * nk
            addq    %rcx, %rdx     # rdx = i*nk + k
            movsd   (%r14,%rdx,8), %xmm4   # A[i][k]
            mulsd   %xmm2, %xmm4  # alpha * A[i][k]

            # Now for each j: C[i,j] += xmm4 * B[k,j]
            # B[k][j] at k*nj + j
            # Precompute B row base: k * nj
            imulq   %r10, %rdx     # rdx = k * nj  (reusing rdx)

            xorl    %esi, %esi     # j = 0
            .L_j_loop:
                # B[k][j] at B + (rdx + rsi)*8
                addq    %rsi, %rdx    # rdx = k*nj + j
                movsd   (%r15,%rdx,8), %xmm5   # B[k][j]
                # Restore rdx
                subq    %rsi, %rdx    # rdx = k*nj again

                mulsd   %xmm4, %xmm5  # (alpha*A[i,k]) * B[k,j]

                # C[i][j] at C + (rbx + rsi)*8
                # rbx = i*nj
                addq    %rsi, %rbx    # rbx = i*nj + j
                movsd   (%r13,%rbx,8), %xmm6
                addsd   %xmm5, %xmm6  # C[i,j] += ...
                movsd   %xmm6, (%r13,%rbx,8)
                # Restore rbx
                subq    %rsi, %rbx    # rbx = i*nj again

                incq    %rsi
                cmpq    %r10, %rsi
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

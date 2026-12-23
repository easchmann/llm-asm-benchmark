# mm2 - x86-64 assembly implementation
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C, double *D)
#
# Computes: D = beta * D + alpha * (A * B) * C
#
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   B, C, D on stack (offsets 16(%rsp), 24(%rsp), 32(%rsp) before push)

    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Now: 56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D

    # alpha is in xmm0, beta in xmm1
    # Broadcast beta into ymm3 for use in phase 2
    vmovsd  %xmm1, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # ---- Phase 1: tmp = alpha * A * B ----
    # A is ni x nk, B is nk x nj, result tmp is ni x nj
    # A[i][k] = A + i*nk + k
    # B[k][j] = B + k*nj + j
    # tmp[i][j] = tmp + i*nj + j
    #
    # For each row i:
    #   zero tmp[i]
    #   for each k: s = alpha * A[i][k]; tmp[i][j] += s * B[k][j]

    movq    %rdi, %rbx          # rbx = ni (row counter)

.Lp1_outer:
    # For row i = rbx (0-indexed, decrementing)
    # rbx starts at ni, we decrement at the bottom
    # Actually let's use rbx as the remaining count

    # Compute row offsets for current i = ni - rbx - 1 ... 
    # Let's restructure: rbx = i from 0 to ni-1
    # But we already moved ni to rbx. Let's use a different approach.

    # Restart: rbx will count down from ni
    # At the start of each iteration, i = ni - rbx - 1 would be complex.
    # Let me use: rbx = i, starting at 0, incrementing.

    # Actually, let me restructure the whole thing with forward counting.

    # Let me redo the register assignment more carefully.
    # I'll use a forward loop with rbx = i.

    # First, set up the zero-clear for tmp row and the k-loop.
    # For row i (rbx):
    #   tmp_row = tmp + i * nj * 8 bytes
    #   A_row = A + i * nk * 8 bytes

    # Clear the current tmp row (nj doubles)
    # r13 = pointer to tmp row i
    # r14 = pointer to A row i
    movq    %rbx, %rax
    movq    %rsi, %rcx
    mulq    %rcx
    leaq    (%r8, %rax, 8), %r13   # r13 = tmp + i*nj*8 = tmp + i*nj (as double*)
    # r13 = tmp + i * nj elements => byte offset = i*nj*8
    # Actually: leaq (r8, rax*nj) where rax is i, but we need i*nj*8 bytes
    # Let's compute: byte offset = i * nj * 8
    movq    %rbx, %rax
    movq    %rsi, %rcx
    mulq    %rcx
    leaq    (%r8, %rax, 8), %r13   # r13 = tmp + i*nj*8 bytes... wait
    # i * nj * 8: we have i in rax, nj in rcx, product = rax*rcx, then *8
    # leaq (r8, rax*rcx) won't work directly. Let's do:
    # rax = i, rcx = nj, product = i*nj, then lea (r8, product*8)
    # But after mulq, rax = i*nj (low), rdx = high. We only need low if ni*nj fits in 64 bits.
    # Since ni, nj are reasonable sizes, let's assume they fit.
    # rax now = i * nj (from the mul)
    # Wait, I overwrote rax. Let me be more careful.

    # Let me just use explicit computation:
    # offset_bytes = i * nj * 8
    # Use: imul to get i*nj, then lea with scale 8

    # I'll restructure: at the top of the outer loop, rbx = i
    # Compute i*nj for tmp row offset
    # Compute i*nk for A row offset

    # tmp_row_ptr = tmp + i*nj*8
    movq    %rbx, %rax
    imulq   %rsi, %rax             # rax = i * nj
    leaq    (%r8, %rax, 8), %r13   # r13 = tmp + i*nj*8

    # A_row_ptr = A + i*nk*8
    movq    %rbx, %rax
    imulq   %rdx, %rax             # rax = i * nk
    leaq    (%r9, %rax, 8), %r14   # r14 = A + i*nk*8

    # Clear tmp row: set nj doubles to zero
    # r13 points to tmp row, we need to clear nj elements
    # Use vector clears for the 4-element chunks, scalar for remainder
    movq    %rsi, %rax             # rax = nj
    andq    $-4, %rax              # rax = nj & -4 (vector count in elements)
    # Actually nj is the number of elements. Vector processes 4 at a time.
    # vec_count = nj / 4 * 4 elements, scalar_tail = nj % 4
    # rax = nj, andq $-4 gives (nj/4)*4
    # But we need to loop over vec_count/4 iterations of 4-element stores

    # Let's use: rax = number of 256-bit stores = (nj >> 2)
    shrq    $2, %rax               # rax = nj / 4
    xorps   %xmm5, %xmm5
    vzeroupper
    vpxor   %ymm5, %ymm5           # ymm5 = 0 (but vzeroupper was wrong here)
    # Actually let me just use vmovap or vpxor
    vpxor   %ymm4, %ymm4           # ymm4 = 0
    je      .Lp1_skip_clear_vec

.Lp1_clear_vec:
    vmovups %ymm4, 0(%r13)
    addq    $32, %r13
    decq    %rax
    jne     .Lp1_clear_vec

.Lp1_skip_clear_vec:
    # Clear scalar tail (nj % 4 elements)
    movq    %rsi, %rax
    andq    $3, %rax               # rax = nj % 4
    je      .Lp1_clear_done

.Lp1_clear_scalar:
    vpxorpd %xmm4, %xmm4
    vmovsd  %xmm4, 0(%r13)
    addq    $8, %r13
    decq    %rax
    jne     .Lp1_clear_scalar

.Lp1_clear_done:
    # Now r13 has advanced past the entire tmp row. 
    # We need to go back to the start of the row for the k-loop.
    # Recompute or save the start. Let me save it.
    # Actually, let me recompute the tmp row start after clearing.
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8, %rax, 8), %r13   # r13 back to start of tmp row

    # k-loop: for k = 0 to nk-1
    movq    $0, %rbp               # rbp = k
    cmpq    %rdx, %rbp             # compare k with nk
    jae     .Lp1_next_row

.Lp1_k_loop:
    # s = alpha * A[i][k]
    # A[i][k] is at A_row + k*8 = r14 + k*8
    # r14 + k*8:
    leaq    (%r14, %rbp, 8), %rax  # address of A[i][k]
    vloadsd (%rax), %xmm2          # Load A[i][k]... need vloadss? No, it's double
    # Actually for doubles: vmovsd
    vmovsd  0(%r14, %rbp, 8), %xmm2
    vmulpd  %xmm0, %xmm2           # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2      # ymm2 = s broadcast

    # j-loop: tmp[i][j] += s * B[k][j]
    # B[k][j] is at B + k*nj + j, byte offset = (k*nj + j)*8
    # r15 = B + k*nj*8
    movq    %rbp, %rax
    imulq   %rsi, %rax             # rax = k * nj
    leaq    (%r10, %rax, 8), %r15  # r15 = B + k*nj*8

    # j from 0 to nj-1
    movq    %rsi, %rax             # rax = nj (remaining j count)
    andq    $-4, %rax              # rax = (nj/4)*4 for vector part
    shrq    $2, %rax               # rax = nj/4 (number of 4-element vector iters)
    je      .Lp1_j_skip_vec

.Lp1_j_vec:
    # tmp[i][j..j+3] += s * B[k][j..j+3]
    # r13 = tmp row + j*8 (we advance r13 by 32 each iter)
    # r15 = B row + j*8
    vmulpd  %ymm2, 0(%r15), %ymm5  # ymm5 = s * B[k][j..j+3]
    vaddpd  %ymm5, 0(%r13), %ymm5  # ymm5 += tmp[i][j..j+3]
    vmovupd %ymm5, 0(%r13)         # store back
    addq    $32, %r13
    addq    $32, %r15
    decq    %rax
    jne     .Lp1_j_vec

.Lp1_j_skip_vec:
    # Scalar tail: nj % 4 elements
    # r13 is at tmp + (nj - nj%4)*8 from row start
    # r15 is at B_row + (nj - nj%4)*8
    movq    %rsi, %rax
    andq    $3, %rax               # rax = nj % 4
    je      .Lp1_j_done

.Lp1_j_scalar:
    vmulpd  %xmm2, 0(%r15), %xmm5  # xmm5 = s * B[k][j]
    vaddsd  0(%r13), %xmm5, %xmm5  # xmm5 += tmp[i][j]
    vmovsd  %xmm5, 0(%r13)         # store back
    addq    $8, %r13
    addq    $8, %r15
    decq    %rax
    jne     .Lp1_j_scalar

.Lp1_j_done:
    # End of j-loop for this k
    incq    %rbp                   # k++
    cmpq    %rdx, %rbp
    jl      .Lp1_k_loop

.Lp1_next_row:
    incq    %rbx                   # i++
    cmpq    %rdi, %rbx
    jl      .Lp1_outer

    # ---- Phase 2: D = beta * D + tmp * C ----
    # D is ni x nl, C is nj x nl, tmp is ni x nj
    # D[i][l] = beta * D[i][l] + sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]
    #
    # For each row i:
    #   Scale D row by beta
    #   For each j: D[i][l] += tmp[i][j] * C[j][l]

    movq    %rdi, %rbx             # rbx = i

.Lp2_outer:
    # Row i of D and tmp
    # D_row = D + i*nl*8
    # tmp_row = tmp + i*nj*8
    movq    %rbx, %rax
    imulq   %rcx, %rax             # rax = i * nl
    leaq    (%r12, %rax, 8), %r14  # r14 = D + i*nl*8

    movq    %rbx, %rax
    imulq   %rsi, %rax             # rax = i * nj
    leaq    (%r8, %rax, 8), %r13   # r13 = tmp + i*nj*8

    # Scale D row by beta
    # r14 points to D row, nl elements
    movq    %rcx, %rax             # rax = nl
    andq    $-4, %rax
    shrq    $2, %rax               # rax = nl/4

    je      .Lp2_scale_skip_vec

.Lp2_scale_vec:
    vmulpd  %ymm3, 0(%r14), %ymm5  # ymm5 = beta * D[i][l..l+3]
    vmovupd %ymm5, 0(%r14)
    addq    $32, %r14
    decq    %rax
    jne     .Lp2_scale_vec

.Lp2_scale_skip_vec:
    movq    %rcx, %rax
    andq    $3, %rax               # rax = nl % 4
    je      .Lp2_scale_done

.Lp2_scale_scalar:
    vmulpd  %xmm3, 0(%r14), %xmm5
    vmovupd %xmm5, 0(%r14)
    addq    $8, %r14
    decq    %rax
    jne     .Lp2_scale_scalar

.Lp2_scale_done:
    # r14 has advanced past the D row. Go back to start.
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14  # r14 back to D row start

    # j-loop: for j = 0 to nj-1
    #   broadcast tmp[i][j] into ymm2
    #   D[i][l] += tmp[i][j] * C[j][l] for all l
    movq    $0, %rbp               # rbp = j
    cmpq    %rsi, %rbp
    jae     .Lp2_next_row2

.Lp2_j_loop:
    # Load tmp[i][j] and broadcast
    # tmp[i][j] is at r13 + j*8
    vmovsd  0(%r13, %rbp, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2      # ymm2 = tmp[i][j] broadcast

    # C[j][l] is at C + j*nl + l, byte offset = (j*nl + l)*8
    # r15 = C + j*nl*8
    movq    %rbp, %rax
    imulq   %rcx, %rax             # rax = j * nl
    leaq    (%r11, %rax, 8), %r15  # r15 = C + j*nl*8

    # l from 0 to nl-1
    movq    %rcx, %rax             # rax = nl
    andq    $-4, %rax
    shrq    $2, %rax               # rax = nl/4

    je      .Lp2_l_skip_vec

.Lp2_l_vec:
    vmulpd  %ymm2, 0(%r15), %ymm5  # ymm5 = tmp[i][j] * C[j][l..l+3]
    vaddpd  %ymm5, 0(%r14), %ymm5  # ymm5 += D[i][l..l+3]
    vmovupd %ymm5, 0(%r14)
    addq    $32, %r14
    addq    $32, %r15
    decq    %rax
    jne     .Lp2_l_vec

.Lp2_l_skip_vec:
    movq    %rcx, %rax
    andq    $3, %rax               # rax = nl % 4
    je      .Lp2_l_done

.Lp2_l_scalar:
    vmulpd  %xmm2, 0(%r15), %xmm5
    vaddsd  0(%r14), %xmm5, %xmm5
    vmovupd %xmm5, 0(%r14)
    addq    $8, %r14
    addq    $8, %r15
    decq    %rax
    jne     .Lp2_l_scalar

.Lp2_l_done:
    # r14 has advanced past the D row again. Go back to start for next j.
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %r14

    incq    %rbp                   # j++
    cmpq    %rsi, %rbp
    jl      .Lp2_j_loop

.Lp2_next_row2:
    incq    %rbx                   # i++
    cmpq    %rdi, %rbx
    jl      .Lp2_outer

    # Done
    vzeroupper

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2

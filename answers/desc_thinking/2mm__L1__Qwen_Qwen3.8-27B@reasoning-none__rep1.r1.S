.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = alpha (actually in xmm0)
    # %r9  = beta (actually in xmm1)
    # %stack[0] = tmp (double*)
    # %stack[8] = A (const double*)
    # %stack[16] = B (const double*)
    # %stack[24] = C (const double*)
    # %stack[32] = D (double*)

    # Load pointer arguments from stack
    # After saving rbp and 5 registers, the stack layout:
    # rbp+0: saved rbp
    # rbp-8: saved rbx
    # rbp-16: saved r12
    # rbp-24: saved r13
    # rbp-32: saved r14
    # rbp-40: saved r15
    # rbp-48: tmp (first stack arg, 3rd after 6 int args)
    # Wait, let me think about this more carefully.

    # In System V, the first 6 integer args go in registers:
    # rdi, rsi, rdx, rcx, r8, r9
    # The next args go on the stack.
    # The 7th arg (tmp) goes at %rsp+0 at function entry (before we push anything)
    # But we've pushed rbp and 5 registers, so the stack frame has changed.

    # Let me reload from the original stack positions.
    # At function entry (before any pushes):
    #   [rsp+0] = tmp
    #   [rsp+8] = A
    #   [rsp+16] = B
    #   [rsp+24] = C
    #   [rsp+32] = D

    # After pushing rbp (1 push), rsp decreased by 8
    # After pushing rbx, r12, r13, r14, r15 (5 more pushes), rsp decreased by another 40
    # Total decrease: 48 bytes from original rsp
    # So original rsp is at rbp+8 (since rbp points to saved rbp, and original rsp was 8 bytes above that)
    # Wait: we did push rbp first, so rbp now holds the old rbp (which was the old rsp).
    # Then we did 5 more pushes. So current rsp = old_rsp - 8 - 40 = old_rsp - 48
    # old_rsp = current_rsp + 48
    # The args are at old_rsp+0, old_rsp+8, etc.
    # So tmp is at current_rsp + 48, A at current_rsp + 56, etc.
    # Or equivalently, rbp + 8 + 0, rbp + 8 + 8, etc. since rbp = old_rsp - 8? No.

    # Let me just re-derive:
    # At entry: rsp = R
    # push rbp: rsp = R-8, [R-8] = old_rbp, rbp = R-8
    # push rbx: rsp = R-16, [R-16] = rbx
    # push r12: rsp = R-24, [R-24] = r12
    # push r13: rsp = R-32, [R-32] = r13
    # push r14: rsp = R-40, [R-40] = r14
    # push r15: rsp = R-48, [R-48] = r15
    # 
    # The args were at R+0, R+8, R+16, R+24, R+32
    # In terms of rbp (which is R-8):
    # R+0 = rbp+8
    # R+8 = rbp+16
    # R+16 = rbp+24
    # R+24 = rbp+32
    # R+32 = rbp+40

    movq    8(%rbp), %r12    # tmp
    movq    16(%rbp), %r13   # A
    movq    24(%rbp), %r14   # B
    movq    32(%rbp), %r15   # C
    movq    40(%rbp), %rbx   # D

    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # alpha in xmm0, beta in xmm1

    # Phase 1: compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # for i in 0..ni-1
    #   for j in 0..nj-1
    #     s = 0
    #     for k in 0..nk-1
    #       s += A[i*nk+k] * B[k*nj+j]
    #     tmp[i*nj+j] = alpha * s

    xorq    %r8, %r8         # i = 0
.Lp1_i:
    cmpq    %rdi, %r8
    jge     .Lp2_start

    xorq    %r9, %r9         # j = 0
.Lp1_j:
    cmpq    %rsi, %r9
    jge     .Lp1_i_next

    # Compute s = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # A_row_ptr = A + i*nk (in doubles, so multiply by 8 for bytes)
    movq    %rdx, %rax
    imulq   %r8, %rax
    leaq    (%r13, %rax, 8), %rax   # rax = A + i*nk*8 = pointer to A[i][0]

    # B_col_ptr = B + j (in doubles)
    leaq    (%r14, %r9, 8), %r10     # r10 = B + j*8 = pointer to B[0][j]

    # k loop
    xorq    %r11, %r11              # k = 0

    # s = 0
    xorps   %xmm2, %xmm2            # s = 0.0

.Lp1_k:
    cmpq    %rdx, %r11
    jge     .Lp1_k_end

    # Load A[i*nk+k] from rax
    movsd   (%rax), %xmm3
    addq    $8, %rax

    # Load B[k*nj+j] from r10
    movsd   (%r10), %xmm4

    # Increment r10 by nj*8
    leaq    (%r10, %rsi, 8), %r10

    # s += A[i*nk+k] * B[k*nj+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r11
    jmp     .Lp1_k

.Lp1_k_end:
    # tmp[i*nj+j] = alpha * s
    mulsd   %xmm0, %xmm2

    # Store to tmp[i*nj+j]
    movq    %rsi, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    leaq    (%r12, %rax, 8), %rax
    movsd   %xmm2, (%rax)

    incq    %r9
    jmp     .Lp1_j

.Lp1_i_next:
    incq    %r8
    jmp     .Lp1_i

.Lp2_start:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # for i in 0..ni-1
    #   for j in 0..nl-1
    #     s = 0
    #     for k in 0..nj-1
    #       s += tmp[i*nj+k] * C[k*nl+j]
    #     D[i*nl+j] = beta * D[i*nl+j] + s

    xorq    %r8, %r8         # i = 0
.Lp2_i:
    cmpq    %rdi, %r8
    jge     .Lend

    xorq    %r9, %r9         # j = 0
.Lp2_j:
    cmpq    %rcx, %r9
    jge     .Lp2_i_next

    # Compute s = sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
    # tmp_row_ptr = tmp + i*nj (in doubles)
    movq    %rsi, %rax
    imulq   %r8, %rax
    leaq    (%r12, %rax, 8), %rax   # rax = tmp + i*nj*8 = pointer to tmp[i][0]

    # C_col_ptr = C + j (in doubles)
    leaq    (%r15, %r9, 8), %r10     # r10 = C + j*8 = pointer to C[0][j]

    # k loop
    xorq    %r11, %r11              # k = 0

    # s = 0
    xorps   %xmm2, %xmm2

.Lp2_k:
    cmpq    %rsi, %r11
    jge     .Lp2_k_end

    # Load tmp[i*nj+k] from rax
    movsd   (%rax), %xmm3
    addq    $8, %rax

    # Load C[k*nl+j] from r10
    movsd   (%r10), %xmm4

    # Increment r10 by nl*8
    leaq    (%r10, %rcx, 8), %r10

    # s += tmp[i*nj+k] * C[k*nl+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r11
    jmp     .Lp2_k

.Lp2_k_end:
    # D[i*nl+j] = beta * D[i*nl+j] + s
    # Load D[i*nl+j]
    movq    %rcx, %rax
    imulq   %r8, %rax
    addq    %r9, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm3

    # beta * D[i*nl+j]
    mulsd   %xmm1, %xmm3

    # + s
    addsd   %xmm2, %xmm3

    # Store back
    movsd   %xmm3, (%rax)

    incq    %r9
    jmp     .Lp2_j

.Lp2_i_next:
    incq    %r8
    jmp     .Lp2_i

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2

    .text
    .globl mm2

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %rbp          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # nl

    # Load alpha and beta into xmm14, xmm15 (they are callee-saved in XMM*)
    vmovapd %xmm0, %xmm14       # alpha
    vmovapd %xmm1, %xmm15       # beta

    # Load B, C, D pointers from stack
    movq    8(%rsp), %r14       # B
    movq    16(%rsp), %r15      # C
    movq    24(%rsp), %r11      # D   (used as scratch later)

    # Save original stack pointer offset for later? Not needed.
    # Save r11 (D) somewhere safe – we'll store in a callee-saved reg later.
    # We'll keep D in a callee-saved register. We have used all 6 callee-saved:
    # rbx, rbp, r12, r13, r14, r15. We need to use stack or reuse a register.
    # We'll use r11 as D and ensure we don't clobber it until we need it.
    # But r11 is caller-saved so it's safe to use. We'll keep D in r11.
    # The plan listed using r15 for C, but we have that. We'll manage.

    # At this point:
    #   rbx = ni, rbp = nj, r12 = nk, r13 = nl
    #   xmm14 = alpha, xmm15 = beta
    #   r8 = tmp, r9 = A, r14 = B, r15 = C, r11 = D

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    #   tmp is ni x nj
    #   A is ni x nk, B is nk x nj
    # ------------------------------------------------------------------
    # Outer loop over i (rows of A and tmp)
    xorq    %rdi, %rdi          # i = 0
.Lp1_outer_i:
    cmpq    %rbx, %rdi          # i < ni?
    jge     .Lp1_done

    # Compute A_row = A + i*nk*8
    movq    %r9, %rax           # A
    imulq   %r12, %rdi          # i * nk
    leaq    (%rax,%rdi,8), %rsi # A_row = A + (i*nk)*8
    # tmp_row = tmp + i*nj*8
    movq    %r8, %rax           # tmp
    movq    %rdi, %rcx          # i*nk (save for later? not needed)
    # We need i*nj for tmp row; we destroyed i in rdi. Recompute i from rbx? use a separate reg.
    # Save i in another register. Let's use r10 as loop counter.
    # Actually, let's restructure: use r10 as i, keep rdi for other.
    # We'll do a quick fix: reset i = current value (we have in rdi but we overwrote).
    # Let's use a different approach: use r10 as loop index.

    # Let me restart the i-loop with r10.
    # Reset i to 0 by jumping back to a label.
    jmp     .Lp1_start

    .align 16
.Lp1_start:
    xorq    %r10, %r10          # i = 0
.Lp1_i_loop:
    cmpq    %rbx, %r10
    jge     .Lp1_done

    # A_row = A + i*nk*8
    movq    %r9, %rax
    movq    %r10, %rdx          # i
    imulq   %r12, %rdx          # i*nk
    leaq    (%rax,%rdx,8), %rsi # rsi = A_row

    # tmp_row = tmp + i*nj*8
    movq    %r8, %rax
    movq    %r10, %rdx
    imulq   %rbp, %rdx          # i*nj
    leaq    (%rax,%rdx,8), %rdi # rdi = tmp_row

    # Middle loop over j (columns of B / tmp)
    xorq    %r9d, %r9d          # j = 0 (use r9 as j, but r9 holds A – save A elsewhere)
    # Save A pointer in a callee-saved? We have none left. We'll load it from stack? No.
    # Actually, we can keep A in a caller-saved register but we need it across inner loops.
    # We'll put A into rsi? but rsi is used for A_row.
    # Let's save A pointer in a different slot: we can use the stack.
    # But we need stack space – we can push/pop.
    # Simpler: keep A in a caller-saved register and not touch it in inner loops.
    # We'll use rbx for ni, rbp for nj, r12 for nk, r13 for nl – all fixed.
    # We'll use r14 for B, r15 for C, r11 for D. That leaves r10 for i, r9 for j,
    # rdi for tmp_row, rsi for A_row, rax/rcx/rdx for temps.
    # So we'll keep A in a local variable on stack? Let's just reload it from stack later if needed,
    # but we already have it in r9 and we can't change that. We'll save A to the stack if we need r9.
    # Actually, we need r9 for nothing else in phase1 – we can use it as j.
    # So: r9 = j (loop counter), but we need to remember A pointer.

    # Save A pointer somewhere – we can use the stack (allocate 8 bytes).
    # We'll push A on the stack now and pop later.
    pushq   %r9                 # save A pointer (original) on stack
    # Now r9 is free.

    xorq    %r9, %r9            # j = 0
.Lp1_j_loop:
    cmpq    %rbp, %r9           # j < nj?
    jge     .Lp1_j_done

    # Compute dot product for (i,j)
    # acc = 0.0 in xmm0
    vxorpd  %xmm0, %xmm0, %xmm0  # scalar accumulator

    # Inner loop over k
    xorq    %rcx, %rcx          # k = 0
    # Also vector accumulator in xmm2 (for 4 doubles)
    vxorpd  %xmm2, %xmm2, %xmm2

    # Main vector loop: iterate while k+4 <= nk
    movq    %r12, %rdx
    andq    $-4, %rdx           # k_vec_end = nk - (nk%4)
    movq    %rdx, %rax          # rax = k_vec_end (used as limit)

.Lp1_k_vec:
    cmpq    %rax, %rcx          # k < k_vec_end?
    jge     .Lp1_k_rem

    # Load A_row[k..k+3] (4 doubles) into ymm3
    vmovupd (%rsi,%rcx,8), %ymm3

    # Load B[k][j..j+3]? No – B is nk x nj, B[k][j] is at B + (k*nj + j)*8.
    # For k loop, address = B + (k*nj + j)*8. We need stride = nj*8.
    # So address = B + (k*nj + j)*8 = B + j*8 + k*(nj*8).
    # Let's compute base = B + j*8, then stride = nj*8.
    # We'll use r14 = B, and compute address each iteration.
    movq    %r14, %rdx          # B
    imulq   %rbp, %rcx          # k*nj
    addq    %r9, %rcx           # k*nj + j
    leaq    (%rdx,%rcx,8), %rax # address of B[k][j]
    # Note: we modified rcx (k) – need to recover k for increment.
    # Better: compute address in separate register without destroying k.
    # We'll do it differently: precompute increment.

    # Let's restructure inner loop with explicit k increment.
    # We'll keep rcx = k, and compute address using another register.
    # Save rcx? We'll use rdx for address.

    movq    %r14, %rdx          # B base
    movq    %rcx, %rax          # k
    imulq   %rbp, %rax          # k*nj
    addq    %r9, %rax           # k*nj + j
    leaq    (%rdx,%rax,8), %rdx # address of B[k][j]
    vmovupd (%rdx), %ymm4

    # Multiply and accumulate: ymm2 += ymm3 * ymm4
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Increment k by 4
    addq    $4, %rcx

    jmp     .Lp1_k_vec

.Lp1_k_rem:
    # Scalar remainder: while k < nk
    cmpq    %r12, %rcx
    jge     .Lp1_k_done

    # Compute A_row[k]
    movsd   (%rsi,%rcx,8), %xmm3
    # Compute B[k][j]
    movq    %r14, %rdx
    movq    %rcx, %rax
    imulq   %rbp, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm4

    # acc += a*b
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lp1_k_rem

.Lp1_k_done:
    # Combine vector accumulator and scalar: sum of 4 lanes in ymm2
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vpshufd $0x4e, %xmm2, %xmm1   # swap lanes (1,0)
    vaddsd  %xmm1, %xmm2, %xmm2   # now lower 64-bit of xmm2 has sum
    # Actually, better: vhaddpd twice? Easier: vpermilpd? Let's do:
    # xmm2 = [s0,s1,s2,s3] (4 doubles)
    # We want scalar sum.
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2 = [s0+s1, s2+s3, ?, ?]
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2 = [ (s0+s1)+(s2+s3), ... ]
    # Now low scalar is sum in xmm2, but we also have scalar acc in xmm0.
    # Add them:
    vaddsd  %xmm0, %xmm2, %xmm0   # acc_total

    # tmp_row[j] = alpha * acc_total
    vmulsd  %xmm14, %xmm0, %xmm0
    movsd   %xmm0, (%rdi,%r9,8)   # tmp_row[j]

    # Increment j
    incq    %r9
    jmp     .Lp1_j_loop

.Lp1_j_done:
    # Restore A pointer
    popq    %r9                 # r9 = A

    # Increment i
    incq    %r10
    jmp     .Lp1_i_loop

.Lp1_done:

    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + (tmp * C)
    #   tmp: ni x nj, C: nj x nl, D: ni x nl
    # ------------------------------------------------------------------
    # Outer loop over i (rows of tmp and D)
    xorq    %r10, %r10          # i = 0
.Lp2_i_loop:
    cmpq    %rbx, %r10
    jge     .Lp2_done

    # tmp_row = tmp + i*nj*8
    movq    %r8, %rax
    movq    %r10, %rdx
    imulq   %rbp, %rdx          # i*nj
    leaq    (%rax,%rdx,8), %rdi  # rdi = tmp_row

    # D_row = D + i*nl*8
    movq    %r11, %rax          # D
    movq    %r10, %rdx
    imulq   %r13, %rdx          # i*nl
    leaq    (%rax,%rdx,8), %rsi  # rsi = D_row

    # Middle loop over l (columns of C / D) in blocks of 4
    xorq    %rcx, %rcx          # l = 0
    movq    %r13, %rdx
    andq    $-4, %rdx           # l_vec_end = nl - (nl%4)

.Lp2_l_vec:
    cmpq    %rdx, %rcx          # l < l_vec_end?
    jge     .Lp2_l_rem

    # Accumulator vector: ymm0 = {0,0,0,0}
    vxorpd  %ymm0, %ymm0, %ymm0

    # Inner loop over j
    xorq    %r9, %r9            # j = 0
.Lp2_j_loop:
    cmpq    %rbp, %r9
    jge     .Lp2_j_done

    # Load tmp_row[j] (scalar) and broadcast to 4 lanes
    vmovsd  (%rdi,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = {t,t,t,t}

    # Load C[j][l..l+3] (4 doubles) – C is nj x nl, row-major
    # C + (j*nl + l)*8
    movq    %r15, %rax
    movq    %r9, %rdx
    imulq   %r13, %rdx          # j*nl
    addq    %rcx, %rdx          # j*nl + l
    leaq    (%rax,%rdx,8), %rax  # address of C[j][l]
    vmovupd (%rax), %ymm2

    # acc += t * C
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %r9
    jmp     .Lp2_j_loop

.Lp2_j_done:
    # Now D_row[l..l+3] = beta * D_row[l..l+3] + acc
    vmovupd (%rsi,%rcx,8), %ymm2   # load D
    vbroadcastsd %xmm15, %ymm3     # beta in 4 lanes
    vmulpd  %ymm2, %ymm3, %ymm2    # beta * D
    vaddpd  %ymm0, %ymm2, %ymm2    # + acc
    vmovupd %ymm2, (%rsi,%rcx,8)   # store back

    addq    $4, %rcx            # l += 4
    jmp     .Lp2_l_vec

.Lp2_l_rem:
    # Remainder: l from current to nl-1
    cmpq    %r13, %rcx
    jge     .Lp2_l_done

    # scalar dot product for column l
    vxorpd  %xmm0, %xmm0, %xmm0   # acc = 0
    xorq    %r9, %r9            # j = 0
.Lp2_j_rem:
    cmpq    %rbp, %r9
    jge     .Lp2_j_rem_done

    # tmp_row[j]
    vmovsd  (%rdi,%r9,8), %xmm1
    # C[j][l]
    movq    %r15, %rax
    movq    %r9, %rdx
    imulq   %r13, %rdx
    addq    %rcx, %rdx
    leaq    (%rax,%rdx,8), %rax
    vmovsd  (%rax), %xmm2

    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %r9
    jmp     .Lp2_j_rem

.Lp2_j_rem_done:
    # D_row[l] = beta * D_row[l] + acc
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lp2_l_rem

.Lp2_l_done:
    # Increment i
    incq    %r10
    jmp     .Lp2_i_loop

.Lp2_done:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

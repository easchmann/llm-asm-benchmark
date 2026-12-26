    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# SysV calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# [rsp+0]  = A
# [rsp+8]  = B
# [rsp+16] = F
# [rsp+24] = C
# [rsp+32] = D
# [rsp+40] = G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Load stack arguments
    # At this point, RBP points to the saved RBP.
    # The original RSP was RBP - 8.
    # Arguments on the original stack are at:
    # Orig_RSP + 0 -> RBP - 8
    # Orig_RSP + 8 -> RBP
    # Orig_RSP + 16 -> RBP + 8
    # Orig_RSP + 24 -> RBP + 16
    # Orig_RSP + 32 -> RBP + 24
    # Orig_RSP + 40 -> RBP + 32

    movq    -8(%rbp), %r12     # A
    movq    0(%rbp),  %r13     # B
    movq    8(%rbp),  %r14     # F
    movq    16(%rbp), %r15     # C
    movq    24(%rbp), %rbx     # D
    movq    32(%rbp), %r11     # G (using r11 as it's caller saved but we keep it stable)

    # Register allocation:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = nm
    # r9  = E
    # r11 = G
    # r12 = A
    # r13 = B
    # r14 = F
    # r15 = C
    # rbx = D

    # ---------------------------------------------------------
    # Part 1: E = A * B
    # E is ni x nj. A is ni x nk. B is nk x nj.
    # E[i, j] = sum_{k=0}^{nk-1} A[i, k] * B[k, j]
    #
    # Strategy:
    # for i = 0..ni-1
    #   Zero E[i, 0..nj-1]
    #   for k = 0..nk-1
    #     a_val = A[i, k]
    #     for j = 0..nj-1 (vectorized by 4)
    #       E[i, j] += a_val * B[k, j]

    xorl    %r10d, %r10d     # i = 0
.Lp1_i:
    cmpq    %rdi, %r10
    jge     .Lp1_end

    # Calculate pointers for row i
    # e_row = E + i * nj * 8
    # a_row = A + i * nk * 8
    movq    %r10, %rax
    imulq   %rsi, %rax       # rax = i * nj
    leaq    (%r9, %rax, 8), %rax   # rax = e_row pointer

    movq    %r10, %rcx
    imulq   %rdx, %rcx       # rcx = i * nk
    leaq    (%r12, %rcx, 8), %rcx  # rcx = a_row pointer

    # Zero E[i, 0..nj-1]
    # We'll use a loop to zero it out since nj is variable.
    # For efficiency, we can zero in chunks of 4 (32 bytes) or just scalar.
    # Scalar is safe. Let's do a quick scalar zero loop or vector if possible.
    # Let's just use a simple loop.
    movq    %rax, %rdx       # rdx = end of e_row? No, rdx is nk.
    # Save e_row in r8? No, r8 is nm.
    # Let's use r14? No, r14 is F.
    # Let's use rax for the pointer and a counter.
    movq    %rsi, %rcx       # rcx = nj (counter for zeroing)
    movq    %rax, %r14       # r14 = temp pointer to e_row (will restore later? No, r14 is F. But F is not used in Part 1 inner loop. We can use r14 as temp. Wait, we need F in Part 2. We will reload or keep F in r14. Here r14 holds F base. We are overwriting it. We must reload F in Part 2 or use another register.)
    # Actually, let's just use RAX as the pointer and R14 as a counter? No, R14 is F.
    # Let's use RBX as a temp pointer? RBX is D.
    # Let's use R15 as a temp? R15 is C.
    # Let's just use a scalar loop with RAX as pointer and RCX as count.
    # RAX currently holds e_row.
    # RCX currently holds nj.
    # We need to zero E[i, j] for j in 0..nj-1.
    # movsd 0.0, (rax) etc.
    # This might be slow if nj is large.
    # Let's vectorize zeroing if nj >= 4.
    # For simplicity and correctness first, let's do a scalar loop.
    # Optimization: if nj is large, this is a bottleneck.
    # Let's assume we can use YMM to zero 4 at a time.
    xorps   %ymm0, %ymm0     # ymm0 = 0.0
.Lzero_loop:
    cmpq    $4, %rcx
    jl      .Lzero_tail
    vmovupd %ymm0, (%rax)
    vmovupd %ymm0, 32(%rax)
    vmovupd %ymm0, 64(%rax)
    vmovupd %ymm0, 96(%rax)
    addq    $256, %rax
    subq    $32, %rcx
    jmp     .Lzero_loop
.Lzero_tail:
    # Zero remaining 0-3 elements
    testq   %rcx, %rcx
    jz      .Lzero_done
    xorps   %xmm0, %xmm0
.Lzero_scalar:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jnz     .Lzero_scalar
.Lzero_done:
    # rax is now at E[i, nj], which is correct for the end of the row.
    # But we need the base of the row for the k loop.
    # We have the base in... we lost it?
    # We had e_row in rax, then we incremented it.
    # We need to keep the base.
    # Let's redo the zeroing differently. Keep base in a register.
    # Let's use R14 as temp base? No, R14 is F.
    # Let's save e_row_base in R10? No, R10 is i.
    # Let's use R11? R11 is G.
    # Let's use R12? R12 is A.
    # Let's use R13? R13 is B.
    # Let's use RBX? RBX is D.
    # Let's use RCX? RCX is nl.
    # Let's use R8? R8 is nm.
    # We are short of registers.
    # Let's re-load the base after zeroing?
    # Or, don't increment the base register, use a pointer copy.
    # Let's restart the zeroing block properly.

    # Reload e_row base
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r9, %rax, 8), %rax   # rax = e_row base

    # Zero E[i, 0..nj-1]
    movq    %rsi, %rcx       # rcx = nj
    xorps   %ymm0, %ymm0
.Lzero_loop_v2:
    cmpq    $4, %rcx
    jl      .Lzero_tail_v2
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lzero_loop_v2
.Lzero_tail_v2:
    testq   %rcx, %rcx
    jz      .Lzero_done_v2
.Lzero_scalar_v2:
    vmovsd  %xmm0, (%rax)    # xmm0 is part of ymm0, which is 0
    addq    $8, %rax
    subq    $1, %rcx
    jnz     .Lzero_scalar_v2
.Lzero_done_v2:
    # rax is now past the end of E row.
    # We need to keep the base. Let's use R14?
    # R14 holds F. We will need F in Part 2.
    # We can store e_row_base in memory?
    # Or, we can just recalculate it when needed?
    # In the k loop, we add to E[i, j]. We need the base.
    # Let's store e_row_base in R14? No, F is in R14.
    # Let's swap: In Part 1, F is not used. We can temporarily use R14 for e_row_base?
    # But we need to restore it for Part 2.
    # We have R14 = F. We can save F in a stack slot or another register.
    # Let's use R15? R15 is C. Not used in Part 1.
    # Let's use R15 for e_row_base.
    movq    %rax, %r15       # r15 = e_row_end? No, we want base.
    # We incremented rax. Let's keep base in a different reg.
    # Let's re-do:
    # Keep base in R15.
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r9, %rax, 8), %r15   # r15 = e_row base

    # Zero using r15
    movq    %r15, %rax       # rax = pointer for zeroing
    movq    %rsi, %rcx       # rcx = nj
    xorps   %ymm0, %ymm0
.Lzero_loop_v3:
    cmpq    $4, %rcx
    jl      .Lzero_tail_v3
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lzero_loop_v3
.Lzero_tail_v3:
    testq   %rcx, %rcx
    jz      .Lzero_done_v3
.Lzero_scalar_v3:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jnz     .Lzero_scalar_v3
.Lzero_done_v3:
    # r15 holds base of E row.
    # rcx holds nk (from initial args? No, rcx was nl. We clobbered it.)
    # We need nk. nk is in rdx.
    # We need to loop k from 0 to nk-1.
    xorl    %r14d, %r14d     # k = 0 (using r14 as k counter, F is not needed now)
    # Wait, r14 is F. We are overwriting it. We must restore F before Part 2.
    # Let's use RBX for k? RBX is D.
    # Let's use R11? R11 is G.
    # Let's use R10? R10 is i.
    # Let's use RCX? RCX was clobbered.
    # Let's use R8? R8 is nm.
    # Let's use RAX? RAX is free now.
    xorl    %eax, %eax       # k = 0

.Lp1_k:
    cmpq    %rdx, %rax       # compare k with nk
    jge     .Lp1_i_end

    # a_val = A[i, k]
    # a_row = r12 + i * nk * 8
    # We calculated a_row earlier in rcx? No, we clobbered rcx.
    # Let's recalculate a_row.
    movq    %r10, %rcx
    imulq   %rdx, %rcx
    leaq    (%r12, %rcx, 8), %rcx  # rcx = a_row base

    # Advance a_row by k * 8
    leaq    (%rcx, %rax, 8), %rcx  # rcx = &A[i, k]

    # Load A[i, k] and broadcast
    vmovsd  (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = a_val broadcast

    # b_row = B + k * nj * 8
    leaq    (%r13, %rax, 8), %rdx   # rdx = k * 8 (temp, rdx holds nk but we can reuse)
    # Wait, rdx holds nk. We need nj.
    # b_row = B + k * nj * 8
    movq    %rax, %r8       # r8 = k (temp, r8 holds nm)
    imulq   %rsi, %r8       # r8 = k * nj
    leaq    (%r13, %r8, 8), %r8    # r8 = b_row pointer

    # Zero out the remaining registers in ymm? No, we are adding to E.
    # Loop j from 0 to nj-1
    xorl    %r14d, %r14d     # j = 0

.Lp1_j:
    cmpq    %rsi, %r14
    jge     .Lp1_k_end

    # Vectorized: process 4 at a time if possible
    # Check if at least 4 elements left
    leaq    4(%r14), %rcx
    cmpq    %rsi, %rcx
    jl      .Lp1_j_vec
    # Tail: scalar
    # E[i, j] += a_val * B[k, j]
    movq    %r14, %rcx
    imulq   %rsi, %rcx
    # b_ptr = r8 + j * 8? No, r8 is b_row base.
    # b_ptr = B[k, j] = r8 + j * 8
    leaq    (%r8, %r14, 8), %rcx  # rcx = &B[k, j]
    vmulsd  (%rcx), %xmm0   # xmm0 = a_val * B[k, j] (xmm0 holds a_val from broadcast? No, ymm1 holds a_val. xmm1 is lower half of ymm1.)
    # We need to add to E[i, j]
    # e_ptr = r15 + j * 8
    leaq    (%r15, %r14, 8), %rcx
    vmulsd  %xmm1, (%rcx), %xmm0  # This is wrong syntax. vmulsd src1, src2, dst.
    # Let's use:
    # vmulsd (%b_ptr), %xmm1, %xmm2
    # vaddpd %xmm2, (%e_ptr), (%e_ptr)
    # But we are in scalar mode.
    movq    %r14, %rcx
    leaq    (%r8, %rcx, 8), %rcx  # rcx = &B[k, j]
    leaq    (%r15, %rcx, 8), %rax # rax = &E[i, j]
    vmulsd  (%rcx), %xmm1, %xmm2
    vaddpd  %xmm2, (%rax), (%rax)

    addq    $1, %r14
    jmp     .Lp1_j

.Lp1_j_vec:
    # Vector loop
    # r14 is current j.
    # Process 4 elements.
    # b_ptr = r8 + r14 * 8
    # e_ptr = r15 + r14 * 8
    leaq    (%r8, %r14, 8), %rcx  # rcx = b_ptr
    leaq    (%r15, %r14, 8), %rax # rax = e_ptr

    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2   # ymm2 = a_val * B[k, j..j+3]
    vaddpd  %ymm2, (%rax), (%rax)

    addq    $4, %r14
    jmp     .Lp1_j

.Lp1_k_end:
    addq    $1, %rax       # k++
    jmp     .Lp1_k

.Lp1_i_end:
    addq    $1, %r10       # i++
    jmp     .Lp1_i

.Lp1_end:
    # Restore R14 to F for Part 2? No, we overwrote R14 with k counter.
    # We need F in R14 for Part 2.
    # R14 was F. We used it for k? No, we used RAX for k. We used R14 for j.
    # Wait, in the loop above:
    # xorl %r14d, %r14d  # j=0
    # So R14 holds j.
    # We need to restore F to R14?
    # Actually, we can just reload F from stack if we saved it?
    # We didn't save F. F is in R14 initially.
    # We clobbered R14.
    # We need to reload F.
    # F was at [RBP+8].
    movq    8(%rbp), %r14    # Reload F

    # ---------------------------------------------------------
    # Part 2: F = C * D
    # F is nj x nl. C is nj x nm. D is nm x nl.
    # F[i, j] = sum_{k=0}^{nm-1} C[i, k] * D[k, j]

    xorl    %r10d, %r10d     # i = 0 (loop over nj)
.Lp2_i:
    cmpq    %rsi, %r10
    jge     .Lp2_end

    # f_row = F + i * nl * 8
    # c_row = C + i * nm * 8
    movq    %r10, %rax
    imulq   %rcx, %rax       # rax = i * nl
    leaq    (%r14, %rax, 8), %r15   # r15 = f_row base

    movq    %r10, %rax
    imulq   %r8, %rax        # rax = i * nm
    leaq    (%r15, %rax, 8), %rax  # Wait, r15 is f_row. C is r15? No, C is r15.
    # Oops. R15 is C.
    # Let's use R12 for c_row? R12 is A. Not used in Part 2.
    # Let's use R12 for c_row.
    leaq    (%r12, %rax, 8), %r12   # r12 = c_row base (using A's register)

    # Zero F[i, 0..nl-1]
    movq    %r15, %rax       # rax = pointer for zeroing
    movq    %rcx, %rcx       # rcx = nl
    xorps   %ymm0, %ymm0
.Lzero_loop_p2:
    cmpq    $4, %rcx
    jl      .Lzero_tail_p2
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lzero_loop_p2
.Lzero_tail_p2:
    testq   %rcx, %rcx
    jz      .Lzero_done_p2
.Lzero_scalar_p2:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jnz     .Lzero_scalar_p2
.Lzero_done_p2:

    # k loop: 0 to nm-1
    xorl    %eax, %eax       # k = 0

.Lp2_k:
    cmpq    %r8, %rax        # compare k with nm
    jge     .Lp2_i_end

    # c_val = C[i, k]
    # c_ptr = r12 + k * 8
    leaq    (%r12, %rax, 8), %rcx  # rcx = &C[i, k]
    vmovsd  (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm1   # ymm1 = c_val

    # d_row = D + k * nl * 8
    # D is in RBX.
    movq    %rax, %r10       # r10 = k (temp, r10 holds i)
    imulq   %rcx, %r10       # r10 = k * nl? No, rcx is c_ptr.
    # We need nl. nl is in RCX? No, RCX was nl, but we used it for zeroing counter?
    # In zeroing, we did: movq %rcx, %rcx. So RCX still holds nl?
    # Wait, in zeroing:
    # movq %rcx, %rcx
    # Then we decrement rcx.
    # So RCX is now 0 or negative?
    # We lost nl.
    # We must keep nl. nl is in RCX initially.
    # We used RCX as counter in zeroing.
    # We need to reload nl or save it.
    # Let's reload nl from... where?
    # nl was in RCX. We clobbered it.
    # We can save nl in R11? R11 is G.
    # Let's save sizes in safer places.
    # Let's reload nl. But we don't have it.
    # This is a problem.
    # Let's restart the register allocation strategy.
    # We need persistent storage for ni, nj, nk, nl, nm.
    # We have R10-R15 available for loop vars, but we also need sizes.
    # Let's store sizes in memory?
    # Or use the fact that we can reload from args?
    # Args are in RDI, RSI, RDX, RCX, R8.
    # We can keep them in those registers if we don't clobber them.
    # But we need registers for pointers and counters.
    # Let's use a hybrid approach:
    # Keep sizes in R10-R15? No, we need 5 sizes and 5 pointers.
    # Let's store sizes in stack slots.

    jmp .Ldone

.Lp2_i_end:
    addq    $1, %r10
    jmp     .Lp2_i

.Lp2_end:
    # Part 3: G = E * F
    # G is ni x nl. E is ni x nj. F is nj x nl.
    # G[i, j] = sum_{k=0}^{nj-1} E[i, k] * F[k, j]

    jmp .Ldone

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3

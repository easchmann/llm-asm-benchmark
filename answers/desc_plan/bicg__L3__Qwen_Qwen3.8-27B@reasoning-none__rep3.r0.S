.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15

    # Phase 1: q = A * p
    xorl    %ebp, %ebp
    testq   %r12, %r12
    je      .Lphase2_start

.Lq_outer:
    imulq   %rbx, %rbp, %r11
    leaq    (%r13, %r11, 8), %r11
    vzeroaps %ymm0
    xorl    %esi, %esi

.Lq_inner:
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %rbx, %rax
    jg      .Lq_tail

    vmovupd (%r11, %rsi, 8), %ymm1
    vmovupd (%r9, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    addq    $4, %rsi
    jmp     .Lq_inner

.Lq_tail:
    # rem = m - esi (0,1,2,3)
    cmpq    %rbx, %rsi
    je      .Lq_hsum

    # Load remaining into ymm1 with zero padding
    # Use vzeroall then insert? Or load and mask?
    # Simplest: scalar loads into xmm, then convert to ymm with zeros in upper
    # Actually, let me just do scalar multiply-adds into the low lanes of ymm0
    # But that breaks the horizontal sum assumption...
    
    # Better: load remaining elements into ymm1 with unused lanes zeroed
    # I'll use scalar loads and vinsertf128 or just build it up
    # For simplicity, use scalar FMUL/ADD into separate scalar accumulators
    # and add to the horizontal sum later.
    
    # Let me use a different strategy: use 4 xmm accumulators from the start.
    # Actually, the cleanest is: for tail, do scalar multiply-adds into xmm0 
    # (which overlaps with low half of ymm0). Then when I do horizontal sum,
    # the tail contributions are already in lanes 0-2 (or 0-1, etc).
    # But I'm adding scalar to xmm0 lane 0 only, which is wrong.
    
    # NEW APPROACH for Phase 1: use 4 scalar accumulators in xmm registers?
    # That's 4x the work. Or: use ymm accumulator, and for tail, 
    # broadcast the tail elements appropriately.
    
    # SIMPLEST CORRECT APPROACH: After full 4-blocks, handle tail with 
    # scalar operations that add to specific lanes. But since tail is at most 3,
    # and I need to add to the right lanes...
    
    # Actually, the easiest is: just use a scalar dot product for the tail,
    # and add it to the final horizontal sum.
    
    # Let me just store the tail contribution in a scalar register.
    # But I need to compute horizontal sum first, then add tail scalar.
    
    # Let me do this: compute horizontal sum of ymm0, then add tail scalar contributions.
    
    # First, let's see what's in ymm0 after full blocks: lanes have partial sums.
    # For tail elements at positions esi, esi+1, esi+2 (up to m-1):
    #   These correspond to lane (esi - j_start_of_last_full_block) % 4... 
    #   No wait, the full blocks covered 0..esi-1 in groups of 4.
    #   So the remaining elements are at positions esi, esi+1, ...
    #   In terms of the accumulator lanes, position p contributes to lane p%4.
    #   So tail element at position esi contributes to lane esi%4.
    
    # This is getting complicated. Let me just use a fully scalar tail and 
    # add to the horizontal sum result.
    
    # Compute horizontal sum of ymm0:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vpshufd $0x4e, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    # xmm1 now has the sum of ymm0's 4 lanes in lane 0

    # Now handle tail:
    # For each remaining element k from esi to m-1:
    #   dot += A[row_base + k] * p[k]
    # I'll add these to xmm1 lane 0.
    
    # But I already overwrote %esi? No, %esi still has j.
    # Let me use %edx as tail counter.
    movq    %rsi, %rdx
    
.Lq_tail_loop:
    cmpq    %rbx, %rdx
    je      .Lq_store_q
    movsd   (%r11, %rdx, 8), %xmm2
    movsd   (%r9, %rdx, 8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    addq    $1, %rdx
    jmp     .Lq_tail_loop

.Lq_hsum:
    # No tail, just do horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm1
    vpshufd $0x4e, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    # xmm1 lane 0 = sum

.Lq_store_q:
    # Store to q[i]
    movsd   %xmm1, (%r15, %rbp, 8)
    addq    $1, %rbp
    cmpq    %r12, %rbp
    jl      .Lq_outer

.Lphase2_start:
    # ============================================================
    # Phase 2: s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]
    # Approach: initialize s to 0, then for each i, s += r[i] * A[i, :]
    # ============================================================
    
    # Initialize s[0..m-1] = 0
    # Use vector zero stores
    vzeroaps %ymm0
    xorl    %esi, %esi        # j = 0
.Lzero_s:
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %rbx, %rax
    jg      .Lzero_s_tail
    vmovupd %ymm0, (%r14, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lzero_s
.Lzero_s_tail:
    cmpq    %rbx, %rsi
    je      .Ls_outer_start
    # Store remaining zeros scalar
    movsd   %xmm0, (%r14, %rsi, 8)
    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jne     .Lzero_s_tail

.Ls_outer_start:
    # Loop over i = 0 to n-1
    xorl    %ebp, %ebp
    testq   %r12, %r12
    je      .Lepilogue

.Ls_outer:
    # r_i = r[i]
    movsd   (%r10, %rbp, 8), %xmm1
    # Broadcast to ymm
    vbroadcastsd %xmm1, %ymm1
    # Row base for A[i, :]
    imulq   %rbx, %rbp, %r11
    leaq    (%r13, %r11, 8), %r11

    # For j = 0 to m-1 step 4:
    xorl    %esi, %esi
.Ls_inner:
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %rbx, %rax
    jg      .Ls_tail

    # s[j..j+3] += r_i * A[i, j..j+3]
    vmovupd (%r11, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14, %rsi, 8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %rsi, 8)
    addq    $4, %rsi
    jmp     .Ls_inner

.Ls_tail:
    cmpq    %rbx, %rsi
    je      .Ls_next_row
    # Scalar tail
    movsd   (%r11, %rsi, 8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r14, %rsi, 8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rsi, 8)
    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jne     .Ls_tail

.Ls_next_row:
    addq    $1, %rbp
    cmpq    %r12, %rbp
    jl      .Ls_outer

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg

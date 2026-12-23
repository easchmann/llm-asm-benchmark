    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n
    # rsi = a
    # rdx = out
    
    # r12 = n (keep for loop)
    # r13 = a (keep for reading)
    # r14 = out (keep for writing)
    
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    
    # Load first element and compute running sum
    # a[0]
    movq    (%r13), %rax
    movq    %rax, (%r14)
    # running_sum = a[0]
    movq    %rax, %rcx
    
    # If n == 1, we're done
    cmpq    $1, %r12
    jle     .Ldone
    
    # Now process remaining elements from index 1 to n-1
    # We'll process in chunks of 8 using AVX2 for efficiency
    
    # Save r12 = n for the main loop
    # We need to process indices 1, 2, ..., n-1
    # Let count = n - 1 remaining elements to process
    decq    %r12
    
    # r13 = a (still points to a[0])
    # We need to read from a[1] onward
    # r14 = out (still points to out[0])
    # We need to write to out[1] onward
    # rcx = running_sum (sum of a[0..0])
    
    # Advance pointers to start from index 1
    leaq    8(%r13), %r13    # r13 now points to a[1]
    leaq    8(%r14), %r14    # r14 now points to out[1]
    
    # Main loop: process 8 elements at a time using AVX2
    # For each chunk of 8 elements:
    #   Load 8 longs from a
    #   Compute prefix sum of those 8 elements
    #   Add running_sum (broadcast) to each
    #   Store to out
    #   Update running_sum = running_sum + sum of the 8 elements
    
    # Check if we have at least 8 elements remaining
.Lloop_check:
    cmpq    $8, %r12
    jl      .Ltail
    
    # Process 8 elements
    # Load 8 longs from a (64 bytes)
    vmovdqa 0(%r13), %ymm0      # a[0..7] of current chunk
    
    # We need to compute the prefix sum of ymm0 (8 lanes)
    # Then add running_sum to each element
    # running_sum is in rcx
    
    # Compute prefix sums of the 8 elements in ymm0
    # ymm0 = [e0, e1, e2, e3, e4, e5, e6, e7]
    # We want: [e0, e0+e1, e0+e1+e2, ..., sum of all 8]
    
    # This is a bit serial within the 8 lanes. Let's do it step by step.
    # We'll use temporary registers.
    
    # e0 is in lane 0
    # partial1[i] = e0 + e1 for i>=1, e0 for i=0... this is complex.
    
    # Alternative approach: compute cumulative sums
    # Let's denote the 8 elements as a0, a1, a2, a3, a4, a5, a6, a7
    # prefix[0] = a0
    # prefix[1] = a0 + a1
    # prefix[2] = a0 + a1 + a2
    # ...
    # prefix[7] = a0 + a1 + ... + a7
    
    # We can do this with a few steps:
    # Step 1: Compute pairwise sums to get running totals
    # Let's use this approach:
    # tmp0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    # 
    # After step 1: elements at even positions hold sum of pair
    # We'll build up the prefix sum.
    
    # Let me think of a cleaner approach.
    # 
    # We can compute:
    # s0 = a0
    # s1 = a0+a1
    # s2 = a0+a1+a2
    # s3 = a0+a1+a2+a3
    # s4 = s3+a4
    # s5 = s4+a5
    # s6 = s5+a6
    # s7 = s6+a7
    # 
    # And total = s7
    
    # In vector terms, we can do:
    # Start with v = [a0, a1, a2, a3, a4, a5, a6, a7]
    # 
    # Shift right by 1 and add: but that doesn't directly give prefix sums.
    # 
    # Actually, the standard approach for vectorized prefix sum is:
    # 1. v1 = v
    # 2. Shift v right by 1 lane, add to v1: v1[i] = v[i] + v[i-1] for i>=1
    #    This gives partial sums of pairs.
    # 3. Repeat with increasing shifts.
    # 
    # Let's do:
    # v = [a0, a1, a2, a3, a4, a5, a6, a7]
    # 
    # Shift right by 1: [0, a0, a1, a2, a3, a4, a5, a6]  (or we can use a different method)
    # Add to v: [a0, a0+a1, a1+a2, a2+a3, a3+a4, a4+a5, a5+a6, a6+a7]
    # 
    # This isn't quite right for prefix sums. Let me reconsider.
    # 
    # Better approach for 8-element prefix sum:
    # 
    # Let me just do it with a few shuffle/add operations:
    # 
    # Step 1: Add adjacent pairs
    #   [a0, a0+a1, a2, a2+a3, a4, a4+a5, a6, a6+a7]  -- no, that's not right either.
    # 
    # OK let me just do it more directly. I'll compute the prefix sum in 3 steps:
    # 
    # v0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    # 
    # Step 1: shift right by 2 and add
    #   v1 = v0 + (v0 >> 2 lanes)
    #   v1 = [a0, a1, a2+a0, a3+a1, a4+a2, a5+a3, a6+a4, a7+a5]
    #   Hmm, this is getting complicated.
    # 
    # Let me try a different strategy. Since we only have 8 elements, let me
    # just do it with a small number of serial/vector operations.
    # 
    # Actually, let me extract the elements and compute serially since it's only 8.
    # But that would lose the vectorization benefit.
    # 
    # Let me use the standard vector prefix sum algorithm:
    # 
    # For 8 elements, we need 3 steps (log2(8) = 3):
    # 
    # Start: v = [a0, a1, a2, a3, a4, a5, a6, a7]
    # 
    # Step 1 (shift=1): 
    #   v_temp = v
    #   Shift v_temp right by 1: [?, a0, a1, a2, a3, a4, a5, a6]
    #   v = v + shifted: [a0+?, a0+a1, a1+a2, a2+a3, a3+a4, a4+a5, a5+a6, a6+a7]
    #   This doesn't work cleanly.
    # 
    # I think the cleanest approach for 8 elements is:
    # 
    # Let me just compute it step by step with shuffles:
    # 
    # v0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    # 
    # After first pass (handle pairs):
    # p1[i] = sum of a[2i..2i+1] for i=0..3, and p1[2i]=a[2i], p1[2i+1]=a[2i]+a[2i+1]
    # Actually, let me just do:
    # 
    # sum_0_1 = a0 + a1
    # sum_0_3 = sum_0_1 + a2 + a3  (but we need intermediate sums)
    # 
    # OK I'll just do it the naive way with a few scalar-ish vector ops.
    # Let me extract, compute, and reassemble.
    # 
    # Actually, let me just process 4 elements at a time to keep things simpler,
    # or even 2 elements at a time.
    # 
    # Let me try processing 4 elements at a time with AVX2.
    
    # I'll restart with a 4-element approach.
    
    # Let me scrap the 8-element approach and do 4 elements at a time.
    # r12 = number of elements remaining (starting from n-1)
    # r13 points to a[1], r14 points to out[1]
    # rcx = running sum
    
.Lmain_loop_4:
    cmpq    $4, %r12
    jl      .Ltail_4
    
    # Process 4 elements
    # Load 4 longs (32 bytes) from a
    vpermq    $0x00, %ymm0, %ymm0  # just to clear, or use vmovdqu
    
    vmovdqu   0(%r13), %ymm0      # [a0, a1, a2, a3]
    
    # Compute prefix sum of these 4 elements
    # prefix[0] = a0
    # prefix[1] = a0+a1
    # prefix[2] = a0+a1+a2
    # prefix[3] = a0+a1+a2+a3
    
    # Step 1: a0+a1 in lane 1, and we'll build up
    # Let me use: 
    # v = [a0, a1, a2, a3]
    # 
    # Shift right by 1: [0, a0, a1, a2] (approximately)
    # Add: [a0, a0+a1, a1+a2, a2+a3]
    # 
    # Then we need to add the running total from previous elements.
    # 
    # Hmm, this is still tricky. Let me just do it with explicit shuffles.
    
    # Extract a0 from lane 0
    vmovq     0(%r13), %xmm0      # a0 in low 64 bits of xmm0
    movq      %xmm0, %rax         # rax = a0
    addq      %rax, %rcx          # running_sum += a0, now rcx = a0+a1... no wait
    # Actually rcx was the running sum before this chunk. Let me call it S.
    # After adding a0: S' = S + a0 = out[1] value
    movq      %rcx, 0(%r14)       # out[current] = S + a0
    
    # Now for a1:
    vmovq     8(%r13), %xmm0      # a1
    movq      %xmm0, %rax
    addq      %rax, %rcx          # S'' = S + a0 + a1
    movq      %rcx, 8(%r14)       # out[current+1] = S + a0 + a1
    
    # For a2:
    vmovq     16(%r13), %xmm0     # a2
    movq      %xmm0, %rax
    addq      %rax, %rcx
    movq      %rcx, 16(%r14)
    
    # For a3:
    vmovq     24(%r13), %xmm0     # a3
    movq      %xmm0, %rax
    addq      %rax, %rcx
    movq      %rcx, 24(%r14)
    
    # Advance pointers
    addq      $32, %r13
    addq      $32, %r14
    subq      $4, %r12
    
    # Check if more 4-element chunks
    cmpq      $4, %r12
    jge       .Lmain_loop_4
    
.Ltail_4:
    # Handle remaining 1-3 elements serially
.Ltail_loop:
    cmpq      $0, %r12
    jle       .Ldone
    
    # Load a element
    movq      (%r13), %rax
    addq      %rax, %rcx
    movq      %rcx, (%r14)
    
    addq      $8, %r13
    addq      $8, %r14
    decq      %r12
    
    jne       .Ltail_loop
    
.Ldone:
    # Nothing to clean up (YMM registers are caller-saved in SysV? Actually they are)
    # But we should be fine.
    ret
    .size prefix_sum, .-prefix_sum

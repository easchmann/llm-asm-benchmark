    .globl mvt
    .text
    .p2align 4

mvt:
    # Arguments (System V ABI):
    # %edi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %edi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # r8 = y_2, r9 = A (keep in registers)

    # ============================================================
    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ============================================================
    # Outer loop over i
    xorl    %eax, %eax      # i = 0
    movq    %r12, %rcx      # r12 = n, rcx = n (for outer loop count)
    je      .Lfirst_loop_done   # if n == 0, skip (but n >= 1 per spec)

.Lfirst_outer:
    # Load x1[i] into xmm0
    leaq    (%r13,%rax,8), %rdx   # &x1[i]
    movsd   (%rdx), %xmm0

    # Initialize vector accumulator ymm1 to 0
    vpxor   %ymm1, %ymm1, %ymm1

    # Compute base address for A row i: A + i*n*8
    movq    %r12, %r10
    imulq   %rax, %r10          # r10 = i * n
    leaq    (%r9,%r10,8), %r11  # r11 = &A[i*n] (pointer to start of row i)

    # ptr_y1 = y_1
    movq    %r15, %r10          # r10 = &y_1[j], starts at y_1
    leaq    (%r15,%rax,0), %r10 # r10 = y_1 (we'll use r10 as ptr_y1)
    # Actually: r10 = r15 (y_1 base)
    movq    %r15, %r10

    # j = 0, loop while j + 4 <= n
    # Use r12 = n for comparison
    xorl    %eax, %eax          # j = 0 (but rax is used for i... use another reg)
    # Wait, rax holds i. Let's use a different counter.
    # Let's use rbx as j counter. But rbx is callee-saved and we pushed it.
    # Actually, I need to be careful. Let me restructure.

    # Let me redo: use rax for i (outer), and for inner loop use another reg.
    # I'll use r10 for ptr_A, r11 for ptr_y1, and a counter in rcx.

    # Reset: r12 = n
    # r9 = A, r15 = y_1, r13 = x1

    # For outer loop i in rax:
    #   ptr_A = r9 + rax*r12*8
    #   ptr_y1 = r15
    #   j = 0
    #   while j + 4 <= r12:
    #       load 4 doubles from ptr_A -> ymm2
    #       load 4 doubles from ptr_y1 -> ymm3
    #       ymm2 *= ymm3
    #       ymm1 += ymm2
    #       ptr_A += 32
    #       ptr_y1 += 32
    #       j += 4
    #   Horizontal sum ymm1 into xmm0
    #   x1[i] += xmm0

    # Let me restart the first loop properly.

    # Actually, I already entered .Lfirst_outer. Let me continue from there.
    # rax = i, r12 = n
    # x1[i] loaded into xmm0
    # ymm1 = 0

    # Compute row pointer for A: A + i*n*8
    movq    %r12, %r10
    imulq   %rax, %r10
    leaq    (%r9,%r10,8), %r10  # r10 = &A[i*n]

    # r11 = y_1 base = r15
    movq    %r15, %r11

    # Inner vector loop: process 4 at a time
    # Count: n / 4 iterations in the fast path
    movq    %r12, %rcx
    shrq    $2, %rcx              # rcx = n >> 2 (number of full 4-element chunks)

    .Lfirst_inner_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .Lfirst_inner_vec

    # Now handle remainder: n % 4 elements
    # r12 = n, so remainder = r12 & 3
    movq    %r12, %rcx
    andq    $3, %rcx              # rcx = remainder count (0-3)
    jz      .Lfirst_remainder_done

    # Process remaining elements one by one
    .Lfirst_remainder:
    movsd   (%r10), %xmm2         # A element
    movsd   (%r11), %xmm3         # y_1 element
    mulsd   %xmm3, %xmm2
    # Add to the corresponding lane of ymm1... but this is tricky.
    # Instead, let's accumulate scalar remainder into xmm0 after horizontal sum.
    # Actually, let's just do scalar accumulation for remainder into a separate scalar.
    # Simpler: do all scalar for remainder, add to xmm0 later.
    # Let me use a different approach: accumulate remainder in xmm4.
    # But I want to keep it simple. Let me just add each product to xmm0 directly
    # after I compute the horizontal sum. But I haven't done horizontal sum yet.
    # 
    # Alternative: handle remainder by adding to the appropriate lane of ymm1,
    # then do horizontal sum at the end.
    # For remainder element k (0, 1, or 2), add to lane k of ymm1.
    # 
    # Let me use a loop for remainder:
    testq   %rcx, %rcx
    jz      .Lfirst_rem_done

    # Use xmm4 as temporary for scalar products, accumulate into ymm1 lanes
    # Actually, simplest: just do scalar mul/add and store into a temp scalar,
    # then add to xmm0 at the end alongside the horizontal sum result.
    # Let me use xmm4 = 0.0 for remainder accumulation.
    xorpd   %xmm4, %xmm4

    .Lfirst_rem_loop:
    movsd   (%r10), %xmm2
    movsd   (%r11), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm4
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lfirst_rem_loop

.Lfirst_rem_done:
    # Horizontal sum ymm1: lanes 0+1+2+3
    # Extract high 128 bits
    vpermilpd $5, %ymm1, %ymm2   # ymm2 = [lane1, lane0, lane3, lane2]
    vaddpd  %ymm1, %ymm2, %ymm1  # ymm1 = [lane0+lane1, lane1+lane0, lane2+lane3, lane3+lane2]
    # Now lane 0 = lane0+lane1, lane 2 = lane2+lane3
    # Extract lane 2 (high 128 bits of ymm1, lane 0 of that)
    vextractf128 $1, %ymm1, %xmm2  # xmm2 = [lane0+lane1, lane1+lane0] ... wait
    # Actually after vpermilpd 5: 
    # ymm1 was [a,b,c,d], ymm2 = [b,a,d,c]
    # ymm1 + ymm2 = [a+b, b+a, c+d, d+c] = [a+b, a+b, c+d, c+d]
    # We want a+b+c+d. Take lane 0 and lane 2.
    # Lane 0 is in low 128 bits, lane 2 is in high 128 bits.
    # vextractf128 $1, %ymm1, %xmm2 gives high 128 bits = [c+d, c+d]
    # Low 128 bits of ymm1 = [a+b, a+b]
    # Add them: (a+b) + (c+d) = a+b+c+d
    # Get low 128 bits: just use the xmm part
    # Let me redo this more carefully.

    # ymm1 = [a+b, a+b, c+d, c+d]
    # Low 128 bits: [a+b, a+b]
    # High 128 bits: [c+d, c+d]
    # Sum low[0] + high[0] = (a+b) + (c+d) = total
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 128 bits = [c+d, c+d]
    # Low 128 bits are in xmm1 (the low part of ymm1)
    # But I need to get them. Let me use a different approach.
    # Actually, I can just take lane 0 of the low and lane 0 of the high.
    # Let me extract lane 0 from ymm1 low: it's just the first double.
    # I'll use:
    #   xmm2 = [a+b, a+b] (from low, but I need to isolate)
    # This is getting complicated. Let me use a simpler horizontal sum.

    # Simpler horizontal sum:
    # vextractf128 $1, %ymm1, %xmm2   # xmm2 = upper half
    # vaddpd %xmm2, %xmm1, %xmm1      # but I need lower half in xmm1
    # 
    # Let me just do:
    # The result of the horizontal reduction should be in all lanes or at least lane 0.
    # From [a+b, a+b, c+d, c+d], I want (a+b)+(c+d).
    # Add xmm1 (low) + xmm2 (high) element-wise? No, that gives [a+b+c+d, a+b+c+d, ...] wait
    # low = [a+b, a+b], high = [c+d, c+d]
    # low + high = [a+b+c+d, a+b+c+d]
    # So just add the two 128-bit halves and take either lane.

    # I need the low 128 bits of ymm1 in an XMM register.
    # ymm1's low 128 bits can be accessed via the xmm1 register implicitly?
    # In AVX, when you use vpermilpd etc., the full YMM is available.
    # Let me extract properly:
    # vextractf128 $0, %ymm1, %xmm1   # xmm1 = low 128 bits
    # vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 128 bits  
    # vaddpd %xmm2, %xmm1, %xmm1      # xmm1 = [total, total]
    # Then use xmm1 to add to xmm0.

    # But I overwrote xmm1? No, I used ymm1 for the vector sum. Let me re-check my register usage.
    # I had: ymm1 = accumulator, ymm2, ymm3 = temporaries.
    # xmm0 = x1[i]
    # xmm4 = remainder scalar sum
    # 
    # For horizontal sum, I'll use ymm2 as temp.
    
    # Redo horizontal sum cleanly:
    # ymm1 currently holds [a+b, a+b, c+d, c+d] after the vpermilpd+vaddpd trick.
    # Wait, I need to check if I actually did that. Let me trace back.

    # In the code above, after the vector inner loop, ymm1 has 4 partial sums.
    # I haven't done the horizontal sum yet. Let me do it now.

    # Horizontal sum of ymm1 = [s0, s1, s2, s3] -> s0+s1+s2+s3
    vpermilpd $5, %ymm1, %ymm2   # ymm2 = [s1, s0, s3, s2]
    vaddpd  %ymm1, %ymm2, %ymm1  # ymm1 = [s0+s1, s0+s1, s2+s3, s2+s3]
    
    # Now extract and sum the two pairs
    vextractf128 $0, %ymm1, %xmm2  # xmm2 = [s0+s1, s0+s1]
    vextractf128 $1, %ymm1, %xmm3  # xmm3 = [s2+s3, s2+s3]
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = [s0+s1+s2+s3, s0+s1+s2+s3]

    # Add remainder (xmm4) and x1[i] (xmm0)
    addsd   %xmm4, %xmm2       # xmm2 = total_sum + x1[i]
    
    # Store back to x1[i]
    movsd   %xmm2, (%rdx)

    # Next outer iteration
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lfirst_outer

.Lfirst_loop_done:
    # ============================================================
    # Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    # ============================================================
    # Scalar loop for simplicity
    xorl    %eax, %eax      # i = 0
    cmpq    $0, %r12
    jle     .Lsecond_loop_done

.Lsecond_outer:
    # Load x2[i]
    leaq    (%r14,%rax,8), %rdx   # &x2[i]
    movsd   (%rdx), %xmm0

    # Inner loop over j
    xorl    %ecx, %ecx      # j = 0
    # r9 = A, r8 = y_2, r12 = n, rax = i

.Lsecond_inner:
    # addr_A = A + j*n*8 + i*8
    movq    %r12, %r10
    imulq   %rcx, %r10          # r10 = j * n
    leaq    (%r9,%r10,8), %r11  # r11 = &A[j*n]
    addq    %rax, %r11
    shlq    $3, %r11            # r11 *= 8 -> &A[j*n + i]
    
    movsd   (%r11), %xmm2       # A[j*n+i]
    leaq    (%r8,%rcx,8), %r10  # &y_2[j]
    movsd   (%r10), %xmm3       # y_2[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lsecond_inner

    # Store x2[i]
    movsd   %xmm0, (%rdx)

    # Next outer iteration
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lsecond_outer

.Lsecond_loop_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

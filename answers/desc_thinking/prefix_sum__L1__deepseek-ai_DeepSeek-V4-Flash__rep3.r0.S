    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Inputs:
    #   rdi = n (long)
    #   rsi = a (const long*)
    #   rdx = out (long*)
    # Uses: rax, rcx, rdx, rsi, rdi, r8, r9, xmm0, xmm1, xmm2, xmm3, xmm4, xmm5
    # We'll use vectorized loop processing 4 elements at a time (using 128-bit SSE2), 
    # but scalar for remainder. Also could use AVX2 for 256-bit, but 128-bit is fine 
    # with SSE2 and is available on all x86-64.

    # First, check if n >= 4. If not, go to scalar loop.
    mov     %rdi, %rax           # rax = n
    cmp     $4, %rax
    jl      .Lscalar_loop

    # Vectorized loop processing 4 elements at a time (SSE2, 128-bit)
    # This is a standard "scan" for prefix sum: we need carry between elements.
    # We'll use a loop unrolled by 4, with manual carry propagation.

    # Initialize carry (sum so far) in xmm0 as 0.
    pxor    %xmm0, %xmm0         # xmm0 = [0,0,0,0]  (carry vector, but we'll treat as scalar carry)
    # We'll instead keep scalar carry in a register, and use vector for the current block.
    xor     %r8, %r8             # r8 = carry (sum before this chunk)

    # Compute number of 4-element blocks: n / 4
    mov     %rdi, %rcx           # rcx = n
    shr     $2, %rcx             # rcx = n/4 (integer)

    # Process blocks
.Lvector_loop:
    test    %rcx, %rcx
    jz      .Lvector_done

    # Load 4 elements from a (aligned or unaligned, we'll use unaligned load)
    movdqu  (%rsi), %xmm1        # xmm1 = a[0..3]
    movdqu  16(%rsi), %xmm2      # xmm2 = a[4..7]  (not used in this iteration, but for next? No, we do one block at a time.)

    # Actually we only process one block of 4 per iteration. Let's correct:

    # At start, we have carry r8 (sum of all elements before this block).
    # For each element in the block, sum = carry + a[i]
    # We can do: 
    #   q0 = carry + a[0]
    #   q1 = q0   + a[1] = carry + a[0]+a[1]
    #   q2 = q1   + a[2] = carry + a[0]+a[1]+a[2]
    #   q3 = q2   + a[3] = carry + a[0]+a[1]+a[2]+a[3]
    # We can compute using SSE2 by adding a vector of offsets:
    #   Let v0 = [a[0], a[0]+a[1], a[0]+a[1]+a[2], a[0]+a[1]+a[2]+a[3]]
    #   Then add carry to each.
    # Compute v0:
    #   t1 = [a[0], a[1], a[2], a[3]]
    #   t2 = t1 shifted left by 4 bytes (i.e., qword): [0, a[0], a[1], a[2]] and add to t1 -> [a[0], a[0]+a[1], a[1]+a[2], a[2]+a[3]]
    #   t3 = t2 shifted left by 8 bytes: [0,0,a[0],a[0]+a[1]] and add -> [a[0], a[0]+a[1], a[0]+a[1]+a[2], a[0]+a[1]+a[2]+a[3]] correct.

    # Load 4 qwords into xmm1 (low to high)
    movdqu  (%rsi), %xmm1        # xmm1 = [a0, a1, a2, a3]

    # t2 = xmm1 + shift_left_1
    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2            # shift by 8 bytes = 1 qword: [0, 0, a0, a1]
    paddq   %xmm1, %xmm2         # xmm2 = [a0, a1, a1+a2, a2+a3]? No, let's check: 
    # Actually pslldq $8 on [a0,a1,a2,a3] gives [0,0,a0,a1] (since shift left, low bytes become zero). 
    # So xmm2 = [0,0,a0,a1] after shift.
    # paddq xmm1 + xmm2 = [a0+0, a1+0, a2+a0, a3+a1] = [a0, a1, a2+a0, a3+a1]
    # That's not what we want. Better to shift by 8 bytes to the right? Actually we want to accumulate from left.
    # Standard technique: use unpcklpd + shift. Simpler: do scalar prefix inside block using small loop.
    # But we can do a sequence of adds with shuffles.

    # For 4 elements, we can compute:
    #   v0 = [a0, a1, a2, a3]
    #   v1 = [0, a0, a1, a2]  (shift right by 8 bytes)
    #   v2 = [0, 0, a0, a1]   (shift right by 16 bytes)
    #   v3 = [0, 0, 0, a0]    (shift right by 24 bytes)
    # Then sum = v0 + v1 + v2 + v3 gives:
    #   [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] correct.

    # Use shifting right: pslldq shifts left (towards higher addresses) but we want to shift to lower lanes. 
    # We can use pslldq with negative? No. Better to use psrldq? That's for doublewords? Actually psrldq shifts right (towards lower addresses) in 128-bit lane, but it works on bytes.
    # Let's do:
    movdqa  %xmm1, %xmm3        # xmm3 = [a0,a1,a2,a3]
    movdqa  %xmm1, %xmm4        # xmm4 = [a0,a1,a2,a3]
    movdqa  %xmm1, %xmm5        # xmm5 = [a0,a1,a2,a3]

    # xmm4 = shift right by 8 bytes (so xmm4 = [0, a0, a1, a2])
    psrldq  $8, %xmm4

    # xmm5 = shift right by 16 bytes (so xmm5 = [0, 0, a0, a1])
    psrldq  $16, %xmm5

    # xmm3 = shift right by 24 bytes (so xmm3 = [0, 0, 0, a0])
    psrldq  $24, %xmm3

    # Now sum them all:
    paddq   %xmm1, %xmm4        # xmm4 = [a0, a1+a0, a2+a1, a3+a2]
    paddq   %xmm4, %xmm5        # xmm5 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    paddq   %xmm5, %xmm3        # xmm3 = final prefix within block

    # Now add carry from previous block to each element:
    # Move carry (r8) into a 64-bit and broadcast to lanes? Use movq to xmm and then pshufd? 
    movq    %r8, %xmm2          # xmm2 = [carry, 0, 0, 0] (but we need carry in all 4 qwords)
    pshufd  $0x00, %xmm2, %xmm2 # xmm2 = [carry, carry, carry, carry]

    paddq   %xmm2, %xmm3        # xmm3 = final sum for this block (4 elements)

    # Store to out
    movdqu  %xmm3, (%rdx)

    # Update carry: carry = sum of all elements in this block = last element after prefix = xmm3[3] (the high qword)
    # Extract the high 64-bit from xmm3
    movhlps %xmm3, %xmm0        # xmm0 = [high qword, low qword]? Actually movhlps copies high to low of another reg. Easier: movq from xmm3? 
    # We'll use pextrq (SSE4.1) but we only have SSE2? Actually we can use pshufd to get high qword into low position.
    pshufd  $0xEE, %xmm3, %xmm2 # xmm2 = [3,2,3,2]? Actually $EE = 11 10 11 10 -> choose upper two elements.
    # Let's do: movq from xmm3 to r8 via movq? But movq extracts low qword. Use pshufd to bring high to low.
    pshufd  $0xEE, %xmm3, %xmm2 # xmm2 = [xmm3[3], xmm3[2], xmm3[3], xmm3[2]]
    movq    %xmm2, %r8          # r8 = low qword of xmm2 = xmm3[3] (the last element)

    # Advance pointers
    addq    $32, %rsi           # a += 4
    addq    $32, %rdx           # out += 4
    decq    %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Now handle remaining 0..3 elements (n % 4)
    mov     %rdi, %rcx          # rcx = n
    and     $3, %rcx            # rcx = n % 4
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    # Simple scalar loop for remaining elements
    mov     (%rsi), %rax        # load a[i]
    add     %r8, %rax           # sum = carry + a[i]
    mov     %rax, (%rdx)        # store out[i]
    mov     %rax, %r8           # carry = sum
    incq    %rsi                # a++
    incq    %rdx                # out++ (actually 8 bytes each)
    # But since we are using incq on pointer, that increments by 1 byte. Need to add 8.
    # Fix: add $8 to rsi and rdx.
    # We'll fix below.

    # Since we used the wrong inc above, let's correct: use addq $8.
    # But we already did incq; we can adjust.
    # Better to rewrite properly.

    # Actually we need to careful. Let's redesign scalar loop.

    # We'll just do a separate scalar loop after vector, using proper pointer increments.

    # Let's scrap the above and start scalar correctly.

    # But to keep code simple, better to have a single scalar loop for all cases. 
    # We can just do scalar for all n if n < 4, else vectorized then scalar remainder.
    # Since we also have the vector loop, we need to handle remainder correctly.

    # I'll rewrite the function from scratch with clean implementation.

    # Because the above code has issues with pointer increments and carry handling, 
    # I'll provide a simpler but still efficient version using SSE2 with a running scalar carry.

    # Alternative: Use a vectorized loop that processes 4 elements per iteration 
    # with a carry chain using vector additions and shuffles as above, but 
    # handle the remainder separately.

    # Given time, I'll provide a straightforward implementation that processes 
    # elements one at a time in a loop, but uses SSE2 to compute 4-element blocks 
    # with a helper. But the requirement says "Do not call any other function", 
    # so we must inline.

    # Better: Use a scalar loop with unrolling by 4 to reduce overhead, but 
    # we can keep it simple.

    # I'll provide a clean implementation:

    # Clean implementation:

    # Let's restart.

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Use r8 as carry, rcx as index, rax as temp.

    xor     %r8, %r8            # carry = 0
    xor     %ecx, %ecx          # i = 0

.Lloop:
    cmp     %rdi, %rcx
    jge     .Lend
    mov     (%rsi,%rcx,8), %rax # a[i]
    add     %r8, %rax           # sum = carry + a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = sum
    mov     %rax, %r8           # carry = sum
    inc     %rcx
    jmp     .Lloop

.Lend:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits

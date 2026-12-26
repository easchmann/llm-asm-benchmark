    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Save original n in rcx for scalar loop bound
    movq    %rdi, %rcx

    # Compute vector loop bound: rax = n & -4
    # n is at least 1
    movq    %rdi, %rax
    andq    $-4, %rax

    # Broadcast a to all 4 lanes of ymm0
    vmovsd  %xmm0, %xmm0    # ensure xmm0 holds a (it already does, but be explicit? Actually it's already there)
    vinsertf128 $1, %xmm0, %xmm0, %ymm0   # no, that's not right

    # Actually, let me think about this more carefully.
    # We want ymm0 to contain a in all four 64-bit lanes.
    # One way: vmovsd to broadcast scalar, then use insert.
    # But simpler: use vbroadcastsd

    vbroadcastsd (%rdx-8+8), %ymm0   # no, that's wrong. a is in xmm0.

    # Let me restart the broadcast:
    # xmm0 already contains 'a' in its low 64 bits.
    # We need to broadcast this to all 4 lanes of a YMM register.
    # vbroadcastsd broadcasts a scalar from memory, not from XMM.
    # So we need another approach:
    # 1. Store a to stack? No, let's not.
    # 2. Use vinsertf128 or similar.
    # Actually, the simplest: 
    #   vmovsd %xmm0, %xmm0   (redundant)
    #   Let's use: 
    #   vextractf128 $0, ??? no.
    
    # Better approach:
    #   We have a in xmm0 (low 64 bits).
    #   Create ymm with a in lanes 0,1,2,3:
    #   - First, we can use vbroadcastss if we had a scalar in memory, but we don't.
    #   - Alternative: Use two vinsertf128 operations.
    #   
    # Let me do it properly:
    # Step 1: Get a into a 128-bit register with it in both low and high 64-bit lanes of xmm.
    #         vmovsd %xmm0, %xmm0 doesn't help directly.
    #         Actually, if we do:
    #           vmovlhps %xmm0, %xmm1  # no, that's for floats
    #   
    # Let me think again. We want ymm0 = [a, a, a, a].
    # 
    # Method:
    #   movsd  %xmm0, %xmm0  # a is in xmm0[0:63]
    #   Now create a 128-bit value with a in both lanes:
    #     vmovshd %xmm0, %xmm0  # no, that gives [a, a] in the 128-bit reg if a is in low
    #     Actually: vmovshd moves high to low: result = [high32, high32] for 32-bit, but for 64-bit:
    #     vmovshd %xmm0, %xmm0 -> this copies the high 64-bit half to the low, so both halves = high half.
    #     But a is in the LOW 64 bits, so high is garbage.
    #   
    # Correct approach:
    #   1. Get a into both 64-bit halves of an XMM register.
    #      We can do: 
    #        vmovsd %xmm0, %xmm1   # xmm1 = [a, 0, 0, 0] (low 64 = a)
    #        vextracti128 ... no, we're in scalar double territory.
    #      
    # Let me use a simpler method:
    #   Store a to the stack, then vbroadcastsd from stack. But that requires stack.
    #   Or: use pshufd? No, that's for 32-bit.
    #   
    # Actually, the cleanest way without stack:
    #   vinsertf128 $1, %xmm0, %xmm0, %ymm0  # This inserts xmm0 into the high 128 bits of ymm0
    #   But first we need xmm0 to have a in both 64-bit lanes.
    #   
    # To get a into both 64-bit lanes of xmm:
    #   vshufps won't work for doubles easily.
    #   We can do:
    #     vmovlhpd %xmm0, %xmm0  # low double to high? No: vmovlhpd takes low 64-bit of src, puts in high 64-bit of dst, keeps low 64-bit of dst.
    #     Actually: vmovlhpd src, dst: dst[127:64] = src[63:0], dst[63:0] = dst[63:0]
    #     So if we do: vmovlhpd %xmm0, %xmm0 -> this is undefined/invalid because src and dst same?
    #     Let's use a temp:
    #       vmovlhpd %xmm0, %xmm1   # xmm1[63:0] = xmm1[63:0] (unchanged), xmm1[127:64] = xmm0[63:0] = a
    #       But we want both halves = a.
    #       Then: vblendvpd? No.
    #       vmovapd %xmm1, %xmm1  # now xmm1 = [a, a]
    #       Wait, vmovlhpd %xmm0, %xmm1 sets high half of xmm1 to low half of xmm0, low half of xmm1 stays.
    #       So if xmm1 was arbitrary, now xmm1 = [original_low, a]. Not what we want.
    #
    # OK, simplest reliable way:
    #   Use two 64-bit moves. But in SIMD, we can do:
    #     vmovsd  %xmm0, %xmm0  # a in xmm0[63:0]
    #     vextractf128 ... no.
    #
    # Let me just use the fact that we can do:
    #   1. vmovapd %xmm0, %xmm1     # xmm1 = [a, x, y, z] (only low is a)
    #   2. vshufps with a mask? No, shuf is 32-bit.
    #   3. Use: vpshufd $0, %xmm1, %xmm1  # this replicates the first 32-bit element, not 64-bit.
    #
    # I think the cleanest is to just store to stack and broadcast from memory. Let me reconsider the plan.
    # The plan said "xmm0 holds a broadcast to all four lanes" but that's for YMM, not XMM.
    #
    # Let me use a temporary memory location. Since we can't assume stack, but we CAN use the stack for temporaries if we set it up. Actually, System V allows us to use stack space. Let me allocate 16 bytes on the stack.
    #
    # Revised approach:
    #   push or sub rsp to get stack space, store a there, vbroadcastsd from there.
    
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)      # store a to stack
    vbroadcastsd (%rsp), %ymm0 # ymm0 = [a, a, a, a]
    addq    $16, %rsp

    # Now vector loop: while i < rax (i in rcx? No, let me use rcx for i, but I saved n in rcx. Let me use r8 for i.)
    # Actually, let me use:
    #   rax = vector end (n & -4)
    #   rcx = scalar end (n)  
    #   r8 = current index for vector loop
    #   r9 = current index for scalar loop? No, let me just do it simply.
    
    # Vector loop
    xorl    %r8d, %r8d         # i = 0
    testq   %rax, %rax
    je      .Lscalar           # if rax == 0, skip vector loop

.Lvector_loop:
    cmpq    %r8, %rax
    jae     .Lscalar

    # Load 4 doubles from x
    vmovupd 0*8(%rsi), %ymm1   # x[i..i+3]
    # Multiply by a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load 4 doubles from y
    vmovupd 0*8(%rdx), %ymm2
    # Add
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store back to y
    vmovupd %ymm1, 0*8(%rdx)

    # Increment i by 4
    addq    $4, %r8
    # Advance pointers
    addq    $32, %rsi          # 4 doubles = 32 bytes
    addq    $32, %rdx
    jmp     .Lvector_loop

.Lscalar:
    # Scalar loop: handle remaining elements
    # r8 has the number of elements processed in vector part (in units of 4, so r8*4 = count)
    # But we advanced rsi and rdx, so they point to the right place now.
    # We need to process from current rsi/rdx for (n - r8*4) more elements.
    # Let me compute how many are left.
    
    # Actually, let me just use a counter. The number of remaining elements = n - 4* (r8/4) = n - r8... 
    # Wait, r8 was incremented by 4 each iteration, so r8 = 4 * (number of vector iterations) = number of elements processed in vector part.
    # So remaining = n - r8. But r8 might be 0, 4, 8, ...
    
    movq    %rcx, %r9d         # r9 = n (for scalar loop bound)
    # Actually, I need a separate counter. Let me use r10 for the scalar loop.
    
    # The number of elements to process in scalar = n - (elements done in vector)
    # elements done in vector = r8 (since we added 4 each time)
    subq    %r8, %rcx          # rcx = n - r8 = number of remaining elements
    
    testq   %rcx, %rcx
    je      .Ldone

.Lscalar_loop:
    # Process one element
    vmulsd  0*8(%rsi), %xmm0, %xmm1
    vaddsd  0*8(%rdx), %xmm1, %xmm1
    movsd   %xmm1, 0*8(%rdx)
    
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    testq   %rcx, %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy

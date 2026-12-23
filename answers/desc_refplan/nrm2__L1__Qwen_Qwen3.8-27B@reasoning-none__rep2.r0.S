    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Save n and x
    mov rax, rdi          # rax = n
    mov rcx, rsi          # rcx = x pointer

    # Initialize accumulator (ymm0 = 0)
    xorps ymm0, ymm0

    # Compute n & -4 for vector loop bound
    mov rdx, rax
    and rdx, -4           # rdx = n - (n % 4), i.e., largest multiple of 4 <= n

    # Vector loop: process 4 doubles at a time
    # Process while i < rdx
    # Use rdx as count of elements to process in vector loop (in units of 4)
    mov r8, rdx
    shr r8, 2             # r8 = number of 4-element chunks

    # We'll use rcx as pointer into x
    # Loop r8 times

    .Lvec_loop:
        cmp r8, 0
        je .Lvec_done

        # Load 4 doubles from x
        vmovupd ymm1, (rcx)

        # Square each element: ymm1 = ymm1 * ymm1
        vmulpd ymm1, ymm1, ymm1

        # Add to accumulator
        vaddpd ymm0, ymm0, ymm1

        # Advance pointer by 32 bytes
        add rcx, 32

        # Decrement counter
        dec r8

        jmp .Lvec_loop

    .Lvec_done:
        # Reduce ymm0: sum all 4 lanes into xmm0
        # ymm0 = [d0, d1, d2, d3]
        # First: xmm0 = lower 128 bits (d0, d1)
        #        xmm1 = upper 128 bits (d2, d3)
        movdqa xmm1, ymm0           # xmm1 = lower 128 bits
        # Actually, let's use a different approach:
        # Extract upper 128 bits
        # Use: vextractf128 to get upper 128 bits

        # Let me redo this more carefully
        # ymm0 has [a, b, c, d] where a is in lowest 64 bits of lower 128, etc.
        # Actually SSE stores in memory order: for 256-bit, the 4 doubles are
        # in ymm0: lane 0 (lower 128) = [x0, x1], lane 1 (upper 128) = [x2, x3]
        # So lower 128 bits of ymm0 contains x0, x1 and upper contains x2, x3

        # Reduce: sum = (x0+x1) + (x2+x3) or more precisely:
        # t0 = x0 + x2, t1 = x1 + x3, then t0 + t1

        # Method:
        # xmm0 = lower 128 of ymm0 = [x0, x1]
        # xmm1 = upper 128 of ymm0 = [x2, x3]
        # xmm1 += xmm0 => [x0+x2, x1+x3]
        # Then shuffle and add, or just add the two 64-bit halves

        movdqa xmm0, ymm0            # xmm0 = lower 128 bits of ymm0
        vextractf128 xmm1, ymm0, 1   # xmm1 = upper 128 bits of ymm0
        vaddpd xmm0, xmm0, xmm1      # xmm0 = [x0+x2, x1+x3]

        # Now sum the two 64-bit values in xmm0
        # Use unpckhpd or shuffle
        # xmm0 = [a, b] where we want a + b
        # Shuffle: move b to low position
        movdqa xmm1, xmm0
        punpckhpd xmm1, xmm1         # xmm1 = [b, b]
        # Actually: punpckhpd interleaves high 64-bit with itself
        # If xmm0 = [a, b] (a in lower 64, b in upper 64)
        # punpckhpd xmm1, xmm1 gives [b, b]
        # Then add: but we want a + b
        # Better: use shufpd to get [b, a] or just do:
        # Let's use:
        # xmm1 = shuffle xmm0 to get [b, a] or [b, b]
        # Simplest:
        # a = lower, b = upper
        # sum = a + b

        # Alternative:
        # movhps from xmm1? No.
        # Let's use:
        # vshufpd to swap, then add
        # Or:
        movdqa xmm1, xmm0
        shufpd xmm1, xmm1, 0x1      # xmm1 = [b, b] (shuffle element 1 to both positions)
        # Actually shufpd with 0x1: take element 1 from source1 for dest0, element 1 from source2 for dest1
        # Both sources are xmm1 which is copy of xmm0 = [a, b]
        # So dest0 = source1[1] = b, dest1 = source2[1] = b => [b, b]
        # Then: xmm0 = [a, b] + [b, b] = [a+b, 2b] - not quite right

        # Let me use a cleaner approach:
        # We have xmm0 = [a, b], want a + b
        # Extract b:
        # movhps won't work cleanly
        # Use:
        # t = shuffle to get [b, a]
        # then add [a,b] + [b,a] = [a+b, a+b], take either
        movdqa xmm1, xmm0
        shufpd xmm1, xmm1, 0x1      # [b, b] as computed
        # Hmm, let me just do:
        # Use punpckhpd:
        # Actually the simplest in AVX:
        # We can do:
        #   vaddpd xmm0, xmm0, <upper shifted to lower>
        # But there's no direct "add upper 128 to lower 128 within same reg" for scalar

        # Cleanest scalar reduce of 2 doubles in xmm:
        # Use:
        #   movd  rax, xmm0 (no, doubles are 64-bit)
        # Let me use:
        #   haddpd or just:
        # Extract low and high:
        #   movq rax, xmm0
        #   movq rbx, xmm0 [or use shuffle]
        #   addsd

        # Actually simplest:
        # The two 64-bit values: let's call them lo and hi
        # We can use:
        #   vshufpd to create [hi, lo]
        #   vaddpd [lo,hi] + [hi,lo] = [lo+hi, hi+lo]
        #   Then the result is in either 64-bit lane

        movdqa xmm1, xmm0
        shufpd xmm1, xmm1, 0x1      # [hi, hi]
        # This isn't [hi, lo]
        # Let me use different shuffle:
        # shufpd 0x1 means: for each destination element, use the specified index from both sources
        # Bit pattern: 01 01 => dest[0] = src1[1], dest[1] = src2[1]
        # To get [hi, lo]: we need dest[0]=src[1], dest[1]=src[0]
        # That's shufpd 0x1... wait:
        # Index 0 = lo, index 1 = hi
        # We want [hi, lo] = [elem1, elem0]
        # shufpd imm: bits 0-1 select for dest0, bits 2-3 select for dest1
        # For dest0: want elem1 => index 1 => bits 0-1 = 01
        # For dest1: want elem0 => index 0 => bits 2-3 = 00
        # So imm = 0001 = 0x1... that gives [elem1, elem0]?
        # Let me check: shufpd 0x1:
        #   bit 0: 1, bit 1: 0 => for first 64-bit: select element (1)
        #   bit 2: 0, bit 3: 0 => for second 64-bit: select element (0)
        # So dest = [src[1], src[0]] = [hi, lo]. Yes!

        # So with both sources = xmm0:
        # shufpd xmm1, xmm1, 0x1 gives [hi, lo]
        # Then add: xmm0([lo,hi]) + xmm1([hi,lo]) = [lo+hi, hi+lo]
        # Great, both lanes have the sum

        movdqa xmm1, xmm0
        shufpd xmm1, xmm1, 0x1      # xmm1 = [hi, lo]
        vaddpd xmm0, xmm0, xmm1     # xmm0 = [lo+hi, hi+lo], both same value

        # Now xmm0[0] (low 64 bits) has the sum of the 4 squared values from vector part
        # But we also need to add the scalar tail

        # Now scalar loop for remaining elements
        # rcx points to x + rdx (since we advanced rcx by 32 per chunk, r8 chunks)
        # Remaining = rax - rdx = rax % 4
        # rax still holds n
        # rcx = x + (rdx) since we added 32*r8 bytes, and rdx = 4*r8, so 8*rdx bytes = 32*r8 bytes. Correct.

        mov r8, rax
        sub r8, rdx           # r8 = n - (n & -4) = number of scalar elements remaining
        # r8 is 0, 1, 2, or 3

        # Scalar loop
        .Lscalar_loop:
            cmp r8, 0
            je .Lscalar_done

            # Load x[i]
            vmovsd xmm1, (rcx)
            # xmm1 * xmm1
            vmulsd xmm1, xmm1, xmm1
            # Add to xmm0
            vaddsd xmm0, xmm0, xmm1

            add rcx, 8
            dec r8

            jmp .Lscalar_loop

        .Lscalar_done:
            # Take square root
            vsqrtsd xmm0, xmm0, xmm0

            vzeroupper
            ret

    .size nrm2, .-nrm2

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = a
    # rdx = out

    # We will use:
    # r8 = input pointer (a)
    # r9 = output pointer (out)
    # rax = running sum (offset)
    # rcx = loop counter (vector chunks)
    # r11 = end pointer for tail loop

    movq    %rsi, %r8        # r8 = input pointer (a)
    movq    %rdx, %r9        # r9 = output pointer (out)
    xorl    %eax, %eax       # rax = running sum (offset), start at 0

    # Calculate vector loop count: n_vec = n / 4
    movq    %rdi, %rcx
    sarq    $2, %rcx         # rcx = number of 4-element chunks

    # Save end pointer for tail loop check
    # r11 = a + n
    movq    %rdi, %r11
    shlq    $3, %r11
    addq    %r8, %r11        # r11 = end of array

.Lvec_loop:
    cmpq    $0, %rcx
    jle     .Lvec_done

    # Load 4 64-bit integers from a
    vmovdqa (%r8), %ymm0

    # Compute local prefix sum for the 4 elements
    # Elements: [v0, v1, v2, v3]
    # Goal: [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Step 1: Compute pair sums [v0, v0+v1, v2, v2+v3]
    # We need to add v0 to v1, and v2 to v3.
    # Create vector P1 such that P1[1]=v0, P1[3]=v2, others 0.
    # vpermq $0x20, %ymm0, %ymm1 gives [v0, v0, v2, v2]
    # AND with mask [0, -1, 0, -1] to get [0, v0, 0, v2]
    # Add to ymm0.
    
    vpermq  $0x20, %ymm0, %ymm1
    vpand   __mask_odd64(%rip), %ymm1, %ymm1
    vpaddd  %ymm1, %ymm0, %ymm1  # ymm1 = [v0, v0+v1, v2, v2+v3]
    
    # Step 2: Add pair sum (v0+v1) to the second half
    # We need to add ymm1[1] to ymm1[2] and ymm1[3].
    # Broadcast ymm1[1] to all lanes: vpermq $0x11, %ymm1, %ymm2
    # AND with mask [0, 0, -1, -1] to get [0, 0, v0+v1, v0+v1]
    # Add to ymm1.
    
    vpermq  $0x11, %ymm1, %ymm2
    vpand   __mask_top2(%rip), %ymm2, %ymm2
    vpaddd  %ymm2, %ymm1, %ymm1  # ymm1 = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add running offset (rax) to the local prefix sum
    # Broadcast rax to ymm3
    movd    %rax, %xmm3
    vpshufd $0, %xmm3, %ymm3
    # ymm3 now has rax in all 4 lanes (upper 64 bits of each 128-bit half are zero? 
    # Wait. movd puts it in lower 32 bits of xmm3. vpshufd on xmm3 broadcasts 32-bit element 0 to all 4 elements of xmm3.
    # So xmm3 = [rax_low, rax_low, rax_low, rax_low].
    # vpshufd $0, %xmm3, %ymm3 treats %ymm3 as destination. The source is %xmm3 (128-bit).
    # The upper 128 bits of %ymm3 are zero-initialized? 
    # Intel docs: "The destination vector register is zero extended to 256 bits."
    # So ymm3 = [rax_low, rax_low, rax_low, rax_low, 0, 0, 0, 0].
    # This is WRONG. We need 64-bit lanes.
    
    # Let's use a different method to broadcast 64-bit rax to ymm.
    # Move rax to xmm.
    # Then broadcast 64-bit element 0 of xmm to ymm.
    # There is no direct "vbroadcastq %rax, %ymm" in older assemblers or syntax might be strict.
    # Let's try:
    # movq %rax, %xmm3  # xmm3 = [rax, 0, 0, 0] (64-bit rax in low, 0 in high)
    # vbroadcastf128 %xmm3, %ymm3 ? No, that broadcasts the 128-bit block.
    # We need to duplicate the 64-bit value to the upper 128 bits as well, and duplicate within the 128 bits.
    
    # Method:
    # 1. movq %rax, %xmm3  (xmm3 has rax in low 64 bits)
    # 2. vpshufd $0, %xmm3, %ymm3
    #    This takes xmm3 (128 bits), shuffles 32-bit elements, and zero extends to 256.
    #    If xmm3 = [a, b, c, d] (32-bit parts), where [a,b] = low 64, [c,d] = high 64 (which are 0).
    #    vpshufd $0 takes element 0 (a) and puts it in all 4 slots.
    #    Result ymm3 = [a, a, a, a, 0, 0, 0, 0].
    #    This is still wrong. We need the full 64-bit value.
    
    # Correct broadcast of 64-bit integer from GPR to YMM:
    # 1. movq %rax, %xmm0
    # 2. vpshufd $0x33, %xmm0, %xmm0 ? No.
    # 3. vinsertf128 $1, %xmm0, %xmm0, %ymm0 ? No, vinsertf128 inserts a 128-bit register into upper or lower.
    #    If we do vinsertf128 $1, %xmm0, %xmm0, %ymm0, it puts xmm0 in upper 128, and clears lower? No.
    #    Actually, simplest is:
    #    movq %rax, %xmm3
    #    vpshufd $0x44, %xmm3, %ymm3 ? 
    #    Let's check vpshufd behavior on 128-bit src to 256-bit dst.
    #    "Shuffle 32-bit Integer Values in Vector with Zero Extension".
    #    It shuffles the 128-bit source, and the upper 128 bits of destination are zero.
    
    # We need a 64-bit broadcast.
    # We can construct it:
    # movq %rax, %xmm3  # Low 64 bits are rax, high 64 bits are 0.
    # Now we want to copy the low 64 bits to the high 64 bits of xmm3? No, to ymm3 lanes.
    
    # Let's use two steps:
    # 1. movq %rax, %xmm3
    # 2. vpshufd $0x44, %xmm3, %ymm3
    #    Immediate 0x44:
    #    Bits [1:0] = 04? No, 0x44 is 0100 0100.
    #    Src for dst 0 is bit 1-0 = 04? No, 4 is invalid index for 0-3.
    #    0x44 means:
    #    Dst 3: Src 1 (bits 7:6 = 01)
    #    Dst 2: Src 1 (bits 5:4 = 01)
    #    Dst 1: Src 0 (bits 3:2 = 00)
    #    Dst 0: Src 0 (bits 1:0 = 00)
    #    So ymm3 = [xmm3[0], xmm3[1], xmm3[0], xmm3[1], 0, 0, 0, 0].
    #    This is also wrong.
    
    # Let's just use a scalar broadcast to 128-bit, then insert.
    # 1. movq %rax, %xmm3
    # 2. vpshufd $0x33, %xmm3, %xmm3 ?
    #    0x33 = 0011 0011.
    #    Dst 3: Src 1. Dst 2: Src 1. Dst 1: Src 0. Dst 0: Src 0.
    #    xmm3 becomes [low32, high32, low32, high32]. This is just rax.
    #    So xmm3 still has rax in low 64, 0 in high 64?
    #    Wait, movq %rax, %xmm3 sets xmm3 to [rax, 0, 0, 0] (64-bit rax, then 32-bit 0, 32-bit 0? No).
    #    xmm3 is 128-bit. Low 64 bits are rax. High 64 bits are 0.
    #    So 32-bit elements are: [rax_low, rax_high, 0, 0].
    #    vpshufd $0x33 takes element 0 and 1.
    #    Dst 0: Src 0 (rax_low)
    #    Dst 1: Src 1 (rax_high)
    #    Dst 2: Src 1 (rax_high)
    #    Dst 3: Src 1 (rax_high)
    #    This scrambles it.
    
    # Correct way to broadcast 64-bit value in GPR to YMM:
    # 1. movq %rax, %xmm3
    # 2. vinsertf128 $1, %xmm3, %xmm3, %ymm3
    #    This puts the content of xmm3 into the upper 128 bits of ymm3, and the lower 128 bits of ymm3 are... 
    #    Intel docs: "If the instruction has a three-operand form, the destination and first source operand are the same..."
    #    vinsertf128 imm8, xmm1, m128/xmm2, xmm/ymm
    #    If dst is ymm:
    #    If imm is 0: lower 128 bits of dst are taken from source, upper 128 bits are zero extended? No.
    #    Actually, simpler:
    #    1. movq %rax, %xmm3
    #    2. vpshufd $0, %xmm3, %ymm3
    #       This broadcasts the *lowest 32-bit element* of xmm3 to all 4 elements of the *lower 128 bits* of ymm3, and zeros the upper 128 bits.
    #       This is not what we want.
    
    # Let's go back to basics. We have `rax`.
    # We want `ymm3` to be `[rax, rax, rax, rax]`.
    # 
    # 1. movq %rax, %xmm3   # xmm3 = [rax, 0] (64-bit chunks)
    # 2. vpshufd $0x44, %xmm3, %xmm3 ? No.
    # 
    # How about:
    # 1. movq %rax, %xmm3
    # 2. vpshufd $0x00, %xmm3, %xmm3 ? No.
    # 
    # Let's use `vpmovzxdq`? No, that's for zero extension of 32-bit to 64-bit.
    # 
    # Let's use `vpbroadcastq`? 
    # Intel docs: VPBROADCASTQ ymm, m128. (Broadcast 64-bit integer from memory).
    # VPBROADCASTQ ymm, xmm. (Broadcast 64-bit integer from XMM register).
    # So:
    # 1. movq %rax, %xmm3
    # 2. vpbroadcastq %xmm3, %ymm3
    #    This should work if `vpbroadcastq` is available in AVX/AVX2. It is AVX2.
    #    "Broadcast 64-bit integer from memory to packed 256-bit integer register".
    #    Or "Broadcast 64-bit integer from XMM register to packed 256-bit integer register".
    #    Let's use this.
    
    movq    %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3
    
    vpaddd  %ymm1, %ymm3, %ymm4  # ymm4 = final output chunk

    # Store result
    vmovdqa %ymm4, (%r9)

    # Update running sum (rax)
    # The sum of the 4 input elements is in lane 3 of ymm1 (local prefix sum).
    # Move lane 3 to a general purpose register.
    # vpermq $0x33, %ymm1, %ymm1 -> All lanes are v0+v1+v2+v3?
    # 0x33 = 0011 0011.
    # Dst 3: Src 1. Dst 2: Src 1. Dst 1: Src 0. Dst 0: Src 0.
    # This does NOT broadcast lane 3.
    # We want to move Lane 3 to Lane 0.
    # Immediate for vpermq:
    # Bits [1:0] select src for dst 0.
    # We want dst 0 to get src 3. So bits [1:0] = 3 (011).
    # Bits [3:2] select src for dst 1.
    # We want dst 1 to get src 3? Doesn't matter, we only need lane 0 for vmovq.
    # Let's set all to 3: 0x3333? No, 8 bits.
    # 0x33 is 0011 0011.
    # Dst 0: Src 3.
    # Dst 1: Src 3.
    # Dst 2: Src 3.
    # Dst 3: Src 3.
    # Wait, 0x33 in hex is 0011 0011 in binary.
    # Bits 7:6 = 00 -> Src 0.
    # Bits 5:4 = 11 -> Src 3.
    # Bits 3:2 = 00 -> Src 0.
    # Bits 1:0 = 11 -> Src 3.
    # So:
    # Dst 3: Src 0.
    # Dst 2: Src 3.
    # Dst 1: Src 0.
    # Dst 0: Src 3.
    # Result: [v3, v0, v3, v0].
    # This puts v3 in Lane 0.
    # So `vpermq $0x33, %ymm1, %ymm1` puts the original Lane 3 into Lane 0.
    # Then `vmovq %ymm1, %rcx` moves Lane 0 (which is v3) to rcx.
    # This is correct.
    
    vpermq  $0x33, %ymm1, %ymm1
    vmovq   %ymm1, %rcx
    addq    %rcx, %rax

    # Advance pointers
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar tail loop
    # Process remaining elements (n % 4)
.Ltail_loop:
    cmpq    %r11, %r8
    jge     .Ldone

    movq    (%r8), %rcx
    addq    %rcx, %rax
    movq    %rax, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    jmp     .Ltail_loop

.Ldone:
    ret

    .section .rodata
    .align 16
__mask_odd64:
    .quad 0
    .quad -1
    .quad 0
    .quad -1
    
    .align 16
__mask_top2:
    .quad 0
    .quad 0
    .quad -1
    .quad -1

    .section .text
    .size prefix_sum, .-prefix_sum

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = a
    # rdx = out

    # Register usage:
    # r8 = input pointer (a)
    # r9 = output pointer (out)
    # rax = running sum (offset)
    # rcx = loop counter (vector chunks)
    # r11 = end pointer for tail loop
    # ymm0 = loaded data / local prefix sum
    # ymm1 = temporary for shuffles
    # ymm3 = broadcast offset
    # ymm4 = final output chunk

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
    
    vpermq  $0x11, %ymm1, %ymm1
    vpand   __mask_top2(%rip), %ymm1, %ymm1
    vpaddd  %ymm1, %ymm0, %ymm0  # ymm0 = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add running offset (rax) to the local prefix sum
    # Broadcast rax to ymm3
    movq    %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3

    vpaddd  %ymm0, %ymm3, %ymm4  # ymm4 = final output chunk

    # Store result
    vmovdqa %ymm4, (%r9)

    # Update running sum (rax)
    # The sum of the 4 input elements is in lane 3 of ymm0 (local prefix sum).
    # Move lane 3 to a general purpose register.
    # vpermq $0x33, %ymm0, %ymm1 -> All lanes are v0+v1+v2+v3?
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
    # 0x33 is 0011 0011 in binary.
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
    # So `vpermq $0x33, %ymm0, %ymm1` puts the original Lane 3 into Lane 0.
    # Then `vmovq %ymm1, %rcx` moves Lane 0 (which is v3) to rcx.
    # This is correct.
    
    vpermq  $0x33, %ymm0, %ymm1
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

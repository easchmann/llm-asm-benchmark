    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = a
    # rdx = out

    # Save rbp to maintain stack frame convention
    pushq   %rbp
    movq    %rsp, %rbp

    # Set up pointers and loop counter
    movq    %rsi, %r8        # r8 = input pointer (a)
    movq    %rdx, %r9        # r9 = output pointer (out)
    xorl    %eax, %eax       # rax = running sum (offset), start at 0

    # Calculate vector loop count: n_vec = n / 4
    # n is at least 1.
    # We want to process floor(n/4) chunks.
    # Use bit manipulation for speed, or division. Division is fine for clarity, but let's use shifts/masks.
    # n_vec = n & ~3
    # n_rem = n & 3
    # We loop while n_vec > 0? No, n_vec is a count of elements, not chunks.
    # Let count_vec = n / 4.
    
    movq    %rdi, %rcx
    sarq    $2, %rcx         # rcx = number of 4-element chunks

    # Save end pointer for tail loop check
    # r11 = a + n (end pointer)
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
    vbroadcastq %rax, %ymm3
    vpaddd    %ymm1, %ymm3, %ymm4  # ymm4 = final output chunk

    # Store result
    vmovdqa %ymm4, (%r9)

    # Update running sum (rax)
    # The sum of the 4 input elements is in lane 3 of ymm1 (local prefix sum).
    # Move lane 3 to a general purpose register.
    # vpermq $0x33, %ymm1, %ymm2 -> All lanes are v0+v1+v2+v3
    # vmovd $0x3, %mm0, %ymm2? No, vmovd moves 32 bits.
    # vmovq moves 64 bits from the low part of an XMM/YMM to a GP register?
    # According to Intel SDM:
    # MOVQ m64, r64
    # MOVQ r64, m64
    # MOVQ xmm1, m64
    # MOVQ m64, xmm1
    # MOVQ xmm1, xmm2 (128-bit)
    # 
    # For YMM to GP:
    # We can extract the low 128 bits, then the high 128 bits?
    # Or use VEX.NDS.VEX.W.1F.R... 
    # Actually, `vmovq` doesn't support YMM -> GP directly in older syntax?
    # Let's check: "MOVQ r64, m64" etc.
    # "MOVQ xmm, m64" copies low 64 bits.
    # "MOVQ m64, xmm" copies to low 64 bits.
    # There is no direct YMM lane 3 to GP instruction without extraction.
    # 
    # Alternative:
    # vextracti128 $1, %ymm1, %xmm0 -> xmm0 has lanes 2,3
    # vmovq %xmm0, %rcx -> rcx has lane 2 (low 64 of xmm0)
    # We want lane 3.
    # We can permute ymm1 to put lane 3 in lane 0, then vmovq from ymm1?
    # vpermq $0x33, %ymm1, %ymm1 -> ymm1[0] = ymm1[3]
    # vmovq %ymm1, %rcx -> rcx = ymm1[0] (which is original lane 3)
    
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
    popq    %rbp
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

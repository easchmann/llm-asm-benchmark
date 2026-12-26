    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # return in xmm0 (double)

    # Save callee-saved integer registers
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save xmm1, xmm2, xmm3 (lower 128 bits, which are callee-saved)
    # We'll use ymm1, ymm2, ymm3 for temporary vector work
    sub    $24, %rsp
    vmovups %xmm1, (%rsp)
    vmovups %xmm2, 8(%rsp)
    vmovups %xmm3, 16(%rsp)

    # Set up working registers
    mov    %rsi, %r12      # r12 = x pointer
    mov    %rdx, %r13      # r13 = y pointer
    mov    %rdi, %r14      # r14 = n

    # Initialize vector and scalar accumulators to zero
    vzeroallp %ymm0        # This is wrong - let me use vzeroaps
    # Actually, vzeroaps doesn't exist. Let me use xor or vmovapd with zero.
    # Let me initialize properly:
    vpxor    %ymm0, %ymm0   # ymm0 = 0 (vector accumulator)
    vpxor    %xmm0, %xmm0   # xmm0 = 0 (will hold final result)

    # Compute n8 = n / 8, rem = n % 8
    mov    %r14, %r15
    and    $7, %r15          # r15 = n % 8
    shr    $3, %r14          # r14 = n / 8

    # Main loop: process r14 blocks of 8 doubles each
    test   %r14, %r14
    jz     .Ltail

.Lmain_loop:
    # Load 8 doubles from x into ymm1
    vmovapd  (%r12), %ymm1
    # Load 8 doubles from y into ymm2
    vmovapd  (%r13), %ymm2
    # Multiply: ymm1 = ymm1 * ymm2
    vmulpd   %ymm2, %ymm1
    # Add to accumulator: ymm0 = ymm0 + ymm1
    vaddpd   %ymm1, %ymm0

    # Advance pointers by 64 bytes (8 doubles * 8 bytes)
    add    $64, %r12
    add    $64, %r13

    dec    %r14
    jnz    .Lmain_loop

    # Reduce ymm0 (8 doubles) to a scalar and add to xmm0
    # ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    
    # Step 1: Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a4, a5, a6, a7]
    vmovlopd     %ymm0, %xmm2       # xmm2 = [a0, a1, a2, a3]
    vaddpd       %xmm1, %xmm2       # xmm2 = [a0+a4, a1+a5, a2+a6, a3+a7]

    # Step 2: Add pairs (0+2) and (1+3)
    # We want to add elements 0 and 2, and elements 1 and 3
    # Shuffle to get [elem2, elem3, elem0, elem1]
    # vshufpd: bits 1:0 select from operand 1, bits 3:2 from operand 2
    # We want: result[0] = src[2], result[1] = src[3], result[2] = src[0], result[3] = src[1]
    # So: bits 1:0 = 10 (select 2), bits 3:2 = 11 (select 3)
    #     bits 5:4 = 00 (select 0), bits 7:6 = 01 (select 1)
    # imm8 = 0b01_00_11_10 = 0x4E
    vshufpd    $0x4E, %xmm2, %xmm1  # xmm1 = [a2+a6, a3+a7, a0+a4, a1+a5]
    vaddpd     %xmm1, %xmm2         # xmm2 = [a0+a2+a4+a6, a1+a3+a5+a7, ...]

    # Step 3: Add the two remaining elements
    # xmm2[0] = sum_even, xmm2[1] = sum_odd
    # We need sum_even + sum_odd
    # Use vmovhlps to get upper 64 bits into a temp, then add
    vmovhlps   %xmm2, %xmm1         # xmm1 = [0, sum_odd, 0, 0] (upper 64 bits of xmm2)
    vaddsd     %xmm1, %xmm2         # xmm2[0] = sum_even + sum_odd

    # Add to final accumulator
    vaddsd     %xmm2, %xmm0

.Ltail:
    # Tail loop: process r15 remaining elements (0 to 7)
    test   %r15, %r15
    jz     .Ldone

.Ltail_loop:
    vmovsd   (%r12), %xmm1
    vmovsd   (%r13), %xmm2
    vmulsd   %xmm2, %xmm1
    vaddsd   %xmm1, %xmm0
    add    $8, %r12
    add    $8, %r13
    dec    %r15
    jnz    .Ltail_loop

.Ldone:
    # Restore saved registers
    vmovups (%rsp), %xmm1
    vmovups 8(%rsp), %xmm2
    vmovups 16(%rsp), %xmm3
    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    ret

    .size dot, .-dot

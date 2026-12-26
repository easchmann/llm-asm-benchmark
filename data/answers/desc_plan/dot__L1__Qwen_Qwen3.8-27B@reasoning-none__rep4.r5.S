    .text
    .globl dot
    .type dot, @function
    .section .note.GNU-stack, "", @progbits

dot:
    # System V AMD64:
    # rdi = n, rsi = x, rdx = y
    # Return: xmm0 (double)

    # Save callee-saved integer registers
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Allocate space for saving xmm1, xmm2, xmm3 (low 128 bits each)
    # Also keep stack 16-byte aligned
    subq   $48, %rsp
    movdqu %xmm1, (%rsp)
    movdqu %xmm2, 16(%rsp)
    movdqu %xmm3, 32(%rsp)

    # Set up working registers
    movq   %rsi, %r12      # r12 = x pointer
    movq   %rdx, %r13      # r13 = y pointer
    movq   %rdi, %r14      # r14 = n

    # Initialize accumulators to zero
    vpxor  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (vector accumulator)
    vpxor  %xmm0, %xmm0, %xmm0   # xmm0 = 0 (scalar accumulator for tail + final)

    # Compute n8 = n / 8, rem = n % 8
    movq   %r14, %r15
    andq   $7, %r15                # r15 = n % 8
    shrq   $3, %r14                # r14 = n / 8

    # Main loop: process r14 blocks of 8 doubles each
    testq  %r14, %r14
    jz     .Ltail

.Lmain_loop:
    # Load 8 doubles from x into ymm1
    vmovapd (%r12), %ymm1
    # Load 8 doubles from y into ymm2
    vmovapd (%r13), %ymm2
    # Multiply: ymm3 = ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    # Add to accumulator: ymm0 = ymm0 + ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointers by 64 bytes (8 doubles * 8 bytes)
    addq    $64, %r12
    addq    $64, %r13

    decq    %r14
    jnz     .Lmain_loop

    # Reduce ymm0 (8 doubles) to a scalar and add to xmm0
    # ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7]

    # Extract low and high 128-bit halves
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a0, a1, a2, a3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a4, a5, a6, a7]

    # Add the two halves: xmm2 = [a0+a4, a1+a5, a2+a6, a3+a7]
    vaddpd     %xmm1, %xmm2, %xmm2

    # Now xmm2 = [b0, b1, b2, b3] where
    # b0 = a0+a4, b1 = a1+a5, b2 = a2+a6, b3 = a3+a7
    # We want b0+b1+b2+b3
    # Shuffle to get [b2, b3, b0, b1]
    # vshufpd $0x4E: result = [src[2], src[3], src[0], src[1]]
    vshufpd    $0x4E, %xmm2, %xmm1, %xmm1  # xmm1 = [b2, b3, b0, b1]
    vaddpd     %xmm1, %xmm2, %xmm2          # xmm2 = [b0+b2, b1+b3, b2+b0, b3+b1]
    # Now xmm2 = [b0+b2, b1+b3, _, _]

    # Add the two halves: (b0+b2) + (b1+b3)
    # Shuffle to get upper 64 bits to lower: [b1+b3, b0+b2, _, _]
    vshufpd    $0x01, %xmm2, %xmm2, %xmm1  # xmm1 = [b1+b3, b0+b2, _, _]
    vaddsd     %xmm1, %xmm2, %xmm2          # xmm2[0] = (b0+b2) + (b1+b3) = sum of all 8

    # Add to final accumulator
    vaddsd     %xmm2, %xmm0, %xmm0

.Ltail:
    # Tail loop: process r15 remaining elements (0 to 7)
    testq  %r15, %r15
    jz     .Ldone

.Ltail_loop:
    vmovsd   (%r12), %xmm1
    vmovsd   (%r13), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm3
    vaddsd   %xmm3, %xmm0, %xmm0
    addq     $8, %r12
    addq     $8, %r13
    decq     %r15
    jnz      .Ltail_loop

.Ldone:
    # Restore saved registers
    movdqu (%rsp), %xmm1
    movdqu 16(%rsp), %xmm2
    movdqu 32(%rsp), %xmm3
    addq   $48, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    ret

    .size dot, .-dot

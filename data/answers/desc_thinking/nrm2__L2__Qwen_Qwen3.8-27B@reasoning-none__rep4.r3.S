# nrm2: compute Euclidean norm ||x||_2 = sqrt(sum_i x[i]^2)
# System V ABI:
#   rdi = n (long)
#   rsi = x (const double *)
#   return value in xmm0

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = x
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x

    # Zero accumulators
    # Use 4 accumulator YMM registers for unrolling
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # We process 16 doubles at a time (4 * 4)
    # Compute how many full 16-element chunks we have
    movq    %r12, %r14
    sarq    $4, %r14            # r14 = n / 16
    movq    %r14, %rbx          # rbx = loop counter for 16-element chunks

    # If no full chunks, skip to tail handling
    cmpq    $0, %rbx
    je      .Ltail

.Lmain_loop:
    # Load 4 chunks of 4 doubles
    vmovupd (%r13),       %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd 32(%r13),     %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%r13),     %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd 96(%r13),     %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $128, %r13      # advance by 16 doubles
    decq    %rbx
    jnz     .Lmain_loop

    # Add all 4 accumulators together
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # Now ymm0 has [s0, s1, s2, s3] where each si is sum of 4 squared elements
    # Need to horizontal sum: ymm0[0] + ymm0[1] + ymm0[2] + ymm0[3]

    # Extract upper 128 bits
    vextractf128 $1, %ymm0, %xmm1
    # Lower 128 bits of ymm0 are in xmm0
    # Add upper and lower
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0 = [a0+a2, a1+a3]
    # Now horizontal add of xmm0: we need xmm0[0] + xmm0[1]
    # Use vpshufd to swap the two doubles
    # Mask 0x01: for each 32-bit element, select element 1
    # For doubles: elements 0,1 (bits 0-1) get mapped:
    #   byte 0 (bits 0-7): element 0 -> maps to element 1
    #   byte 1 (bits 8-15): element 0 -> maps to element 1
    #   byte 2 (bits 16-23): element 1 -> maps to element 1
    #   byte 3 (bits 24-31): element 1 -> maps to element 1
    # Actually, vpshufd works on 32-bit lanes.
    # xmm0 has two doubles: d0 (lower 64 bits), d1 (upper 64 bits)
    # As 32-bit words: [w0, w1, w2, w3] where d0 = w1:w0, d1 = w3:w2
    # We want to compute d0 + d1.
    # Swap the two doubles: we want [w2, w3, w0, w1]
    # vpshufd mask: 0x01 means:
    #   byte0 = 01 -> select word 1
    #   byte1 = 01 -> select word 1
    #   byte2 = 01 -> select word 1
    #   byte3 = 01 -> select word 1
    # That gives [w1, w1, w1, w1], which is wrong.
    #
    # We need: result words = [w2, w3, w0, w1]
    #   byte0 (for word0): select w2 -> mask bit 01 = 01? No, w2 is index 2.
    # Let me reconsider. The mask is 4 nibbles, one per 32-bit output element.
    # Output element i gets input element mask[i].
    # We want:
    #   out[0] = in[2]  -> mask[0] = 2
    #   out[1] = in[3]  -> mask[1] = 3
    #   out[2] = in[0]  -> mask[2] = 0
    #   out[3] = in[1]  -> mask[3] = 1
    # So mask = 0x1302? No, mask is a byte: bits 0-1 = mask[0], bits 2-3 = mask[1], etc.
    # mask[0]=2 (010b), mask[1]=3 (011b), mask[2]=0 (000b), mask[3]=1 (001b)
    # So the byte is: 0001 0000 0011 010 = wait, let me be careful.
    # The immediate is 8 bits: b7 b6 b5 b4 | b3 b2 b1 b0
    # b3b2b1b0 = mask for element 0 = 2 -> 0010
    # b7b6b5b4 = mask for element 1 = 3 -> 0011
    # Wait no, it's:
    # bits 1:0 = mask for element 0
    # bits 3:2 = mask for element 1
    # bits 5:4 = mask for element 2
    # bits 7:6 = mask for element 3
    # mask[0]=2 -> bits 1:0 = 10
    # mask[1]=3 -> bits 3:2 = 11
    # mask[2]=0 -> bits 5:4 = 00
    # mask[3]=1 -> bits 7:6 = 01
    # So byte = 01 00 11 10 = 0x4E? Let me check: 0100 1110 = 0x4E
    # Hmm, but there's a simpler approach: use vpermilpd or just do it with a shuffle.

    # Simpler approach: use vpermilpd to swap the two doubles
    # vpermilpd with mask 0x1 swaps the two 64-bit lanes
    vpermilpd $0x1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0[0] = (a0+a2) + (a1+a3) = a0+a1+a2+a3 = sum of all squares

    # Tail handling: process remaining n % 16 elements
    # r12 = n, total processed = 16 * (n/16), remaining = n - 16*(n/16) = n % 16
    movq     %r12, %r15
    andq     $15, %r15          # r15 = n % 16
    # If r15 == 0, skip
    cmpq     $0, %r15
    je       .Lsqrt

.Ltail_loop:
    # Load one double, square, add to xmm0 (low 64 bits)
    vmovsd   (%r13), %xmm1
    vmulsd   %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    addq     $8, %r13
    decq     %r15
    jnz     .Ltail_loop

.Lsqrt:
    vsqrtsd  %xmm0, %xmm0, %xmm0

    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    ret

    .size nrm2, .-nrm2

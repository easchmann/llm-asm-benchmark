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
    # Now horizontal add of xmm0
    # Use vpshufd to get the other element
    # xmm1 = [1, 0, 1, 0] -> swap the two doubles
    vpsrld  $0, %xmm0, %xmm1
    vpxor   %xmm1, %xmm1, %xmm1
    vmovd   $0x1, %eax
    movd    %eax, %xmm1
    vpshufd $0x01, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # xmm0[0] = (a0+a2) + (a1+a3) = a0+a1+a2+a3 = sum of all squares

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
    jnz      .Ltail_loop

.Lsqrt:
    vsqrtsd  %xmm0, %xmm0, %xmm0

    popq     %r15
    popq     %r14
    popq     %r13
    popq     %r12
    popq     %rbx
    ret

    .size nrm2, .-nrm2

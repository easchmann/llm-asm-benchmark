# x86-64 assembly implementation of nrm2
# double nrm2(long n, const double *x)
# System V calling convention:
#   %rdi = n (long, number of elements)
#   %rsi = x (const double *)
# Returns: %xmm0 = sqrt(sum(x[i]^2))

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # We'll use:
    #   %rdx - loop counter
    #   %rax - pointer to x
    #   %xmm0 - final accumulator (scalar double) for the result
    #   %ymm0 - vector accumulator (8 doubles)
    #   %xmm1, %xmm2, %xmm3 - temporaries

    mov     %rdi, %rdx        # %rdx = n
    mov     %rsi, %rax        # %rax = x pointer

    # Check if n is less than 8, handle with scalar
    cmp     $8, %rdx
    jb      .Lscalar_only

    # Vectorized loop: process 8 doubles at a time using YMM registers
    # Initialize vector accumulator to zero
    vpxor   %xmm0, %xmm0, %xmm0    # zero out both xmm0 and ymm0

.Lvector_loop:
    # Load 8 doubles from x
    vmovupd %ymm0, (%rax)          # ymm0 = 8 doubles from memory
    # Square them
    vmulpd  %ymm0, %ymm0, %ymm1   # ymm1 = ymm0 * ymm0
    # Accumulate into the running sum vector
    vaddpd  %ymm1, %ymm0, %ymm0   # ymm0 += ymm1

    # Advance pointer and decrement count
    add     $64, %rax             # 8 doubles * 8 bytes = 64 bytes
    sub     $8, %rdx              # decrement count by 8

    # Check if we have at least 8 more elements
    cmp     $8, %rdx
    jae     .Lvector_loop         # if remaining >= 8, loop again

    # Now handle remaining 0-7 elements
    # First, sum the vector accumulator (8 doubles in ymm0)
    # We need to reduce ymm0 to a single scalar

    # Get lower 128 bits: xmm0 already has the lower 4
    # Get upper 128 bits: use vextractf128
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper 4 doubles of the 8

    # Add upper and lower 4 element-wise
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = lower 4 + upper 4 (4 partial sums)

    # Now reduce 4 doubles in xmm0 to a single scalar
    # xmm0 has [a, b, c, d]
    # Step 1: Get [c, d] and add to [a, b]
    vmovhpd %xmm0, %xmm1    # xmm1 = [c, d] (upper 2 of xmm0)
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [a+c, b+d, c+d, a+c] -- wait, vmovhpd only loads upper 2

    # Actually, let me do this more carefully:
    # xmm0 = [a, b, c, d]
    # I want [a+c, b+d]
    # vmovhpd %xmm0, %xmm1 gives xmm1 = [c, d] (only upper half, lower is undefined)
    # So I need to be careful. Let me use vshufpd instead.

    # Let me redo the reduction:
    # xmm0 currently has [a, b, c, d] after the first vaddpd
    # I'll use a standard horizontal sum for 4 doubles:

    # Step 1: Add [a+c, b+d, c+a, d+b] -- no, I want [a+c, b+d, ...]
    # Let's use vshufpd to get the upper half:
    # vshufpd $0x1, %xmm0, %xmm0, %xmm1
    #   This gives: dest[0] = src[2] = c, dest[1] = src[3] = d, dest[2] = src[0] = a, dest[3] = src[1] = b
    #   So xmm1 = [c, d, a, b]
    # Then vaddpd %xmm1, %xmm0, %xmm0 gives [a+c, b+d, a+c, b+d] -- no wait:
    #   xmm0 = [a, b, c, d], xmm1 = [c, d, a, b]
    #   xmm0 += xmm1: [a+c, b+d, c+a, d+b]
    # So now xmm0[0] = a+c, xmm0[1] = b+d
    # Step 2: Add the two halves:
    #   vshufpd $0x1, %xmm0, %xmm0, %xmm1 gives xmm1 = [c+a, d+b, a+c, b+d] -- no
    #   After step 1, xmm0 = [a+c, b+d, a+c, b+d]
    #   I want to add xmm0[0] and xmm0[1]:
    #   vshufpd $0x4, %xmm0, %xmm0, %xmm1:
    #     dest[0] = src[0] = a+c, dest[1] = src[0] = a+c, dest[2] = src[1] = b+d, dest[3] = src[1] = b+d
    #   That's not helpful.
    #   Let me just swap the two 64-bit halves:
    #   vshufpd $0x1, %xmm0, %xmm0, %xmm1:
    #     After step 1, xmm0 = [a+c, b+d, a+c, b+d]
    #     xmm1 = [a+c, b+d, a+c, b+d] -> same thing, shuffling doesn't help

    # OK, let me just do it explicitly with vmovhpd and vmovlpd:
    # Actually, the simplest approach:
    # After first vaddpd, xmm0 = [a, b, c, d] where a=s0+s4, b=s1+s5, c=s2+s6, d=s3+s7
    # 
    # Move upper 2 doubles to xmm1:
    vmovhpd %xmm0, %xmm1    # xmm1 = [c, d] (lower 2 of xmm1 are garbage)
    # Add to lower 2:
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0[0] = a+c, xmm0[1] = b+d
    # Now swap the two 64-bit lanes and add:
    # xmm0 = [a+c, b+d, ?, ?]
    # I want [a+c + b+d] in the low qword
    vshufpd $0x1, %xmm0, %xmm0, %xmm1  # xmm1 = [b+d, a+c, ?, ?] -- swap low and high 64-bit halves
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0[0] = a+c + b+d = total

    # Now xmm0[0] contains the sum of all 8 squared values
    # Move it to a clean register for sqrt
    vmovsd  %xmm0, %xmm2    # %xmm2 = total sum

    # Handle remaining 0-7 elements scalar
    test    %rdx, %rdx
    je      .Ldone_sqrt

.Lscalar_tail:
    vmovsd  (%rax), %xmm1        # load one double
    vmulsd  %xmm1, %xmm1, %xmm1  # square it
    addsd   %xmm1, %xmm2, %xmm2  # accumulate into xmm2
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_tail

.Ldone_sqrt:
    vsqrtsd %xmm2, %xmm0, %xmm0  # sqrt, result in %xmm0
    ret

.Lscalar_only:
    # Handle case where n < 8 entirely with scalar
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm2          # %xmm2 = 0.0 as scalar

    test    %rdx, %rdx
    je      .Lscalar_done_sqrt

.Lscalar_loop_body:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    addsd   %xmm1, %xmm2, %xmm2
    add     $8, %rax
    dec     %rdx
    jnz     .Lscalar_loop_body

.Lscalar_done_sqrt:
    vsqrtsd %xmm2, %xmm0, %xmm0  # sqrt, result in %xmm0
    ret

    .size nrm2, .-nrm2

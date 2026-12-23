.section .text
.globl nrm2
.type nrm2, @function
.align 16
nrm2:
    # double nrm2(long n, const double *x)
    # rdi = n, rsi = x
    # Return sqrt(sum(x[i]^2)) in xmm0

    # Save n in rcx for vector loop count
    mov     %rdi, %rcx
    shr     $2, %rcx              # rcx = n / 4 (number of 4-element vectors)
    test    %rcx, %rcx
    jz      .scalar_loop          # If no full vectors, handle all elements scalarly

    # Vectorized loop: process 4 doubles per iteration using AVX (256-bit)
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = accumulator (sum of squares)
    .p2align 4
.vector_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1   # Square each element
    vaddpd  %ymm1, %ymm0, %ymm0   # Accumulate
    add     $32, %rsi             # Advance pointer by 4*8 = 32 bytes
    dec     %rcx
    jnz     .vector_loop

    # Horizontal sum of the 4 partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1 # Extract high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0   # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0   # Horizontal add pairs: [a0+a1, a2+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   # Horizontal add again: [a0+a1+a2+a3, garbage]

    # Now xmm0[63:0] holds the sum of squares from the vector loop.
    # Process remainder elements (n % 4)
    mov     %rdi, %rax
    and     $3, %rax              # rax = n % 4
    test    %rax, %rax
    jz      .do_sqrt

.scalar_remainder:
    vmovsd  (%rsi), %xmm1         # Load next double
    vmulsd  %xmm1, %xmm1, %xmm1   # Square
    vaddsd  %xmm1, %xmm0, %xmm0   # Accumulate into low 64 bits of xmm0
    add     $8, %rsi
    dec     %rax
    jnz     .scalar_remainder
    jmp     .do_sqrt

# Scalar fallback for small n (n < 4)
.scalar_loop:
    vxorpd  %xmm0, %xmm0, %xmm0   # xmm0 = 0
    test    %rdi, %rdi
    jz      .do_sqrt              # n >= 1 per spec, but safe
    .p2align 4
.scalar_loop_body:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rdi
    jnz     .scalar_loop_body

.do_sqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt of the sum
    vzeroupper                    # Avoid AVX-SSE transition penalty
    ret

.size nrm2, .-nrm2

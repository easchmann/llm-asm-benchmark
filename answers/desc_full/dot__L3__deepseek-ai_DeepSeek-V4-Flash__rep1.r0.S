.text
.globl dot
dot:
    # System V calling convention:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)

    xorps %xmm0, %xmm0            # zero the accumulator
    
    # Check if n is small (less than 4) - go to scalar loop
    cmp $4, %rdi
    jl .Lscalar_loop

    # Vectorized loop with AVX (256-bit, 4 doubles per iteration)
    movq %rdi, %r8                # copy n
    shr $2, %r8                   # number of 4-element chunks
    and $3, %rdi                  # remainder after chunks
    
    xorps %xmm1, %xmm1            # zero second accumulator (for unrolling)
    xorps %xmm2, %xmm2            # zero third accumulator (for unrolling)
    xorps %xmm3, %xmm3            # zero fourth accumulator (for unrolling)

.Lvec_loop:
    test %r8, %r8
    jz .Lvec_done

    vmovupd (%rsi), %ymm4         # load 4 x values
    vmovupd (%rdx), %ymm5         # load 4 y values
    vmulpd %ymm5, %ymm4, %ymm4    # multiply
    vaddpd %ymm4, %ymm0, %ymm0    # accumulate

    vmovupd 32(%rsi), %ymm4       # load next 4 x
    vmovupd 32(%rdx), %ymm5       # load next 4 y
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1    # accumulate in second

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2    # accumulate in third

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3    # accumulate in fourth

    addq $128, %rsi
    addq $128, %rdx
    decq %r8
    jmp .Lvec_loop

.Lvec_done:
    # Sum the four accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    # Horizontal sum within ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilps $0x4E, %xmm0, %xmm1   # swap high/low doubles
    vaddsd %xmm1, %xmm0, %xmm0      # final sum in xmm0[0]

    # Handle remaining elements (0 to 3)
    test %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    ret

.section .text
.align 16
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (long), rsi = x (const double *)
    # Return sqrt(sum(x[i]*x[i])) in xmm0

    vxorpd  %ymm0, %ymm0, %ymm0          # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1          # accumulator 1

    mov     %rdi, %rcx                   # copy n
    shr     $3, %rcx                     # rcx = n / 8 (number of 8-element iterations)
    jz      .Lvector_done                # if n < 8, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm2                # load 4 doubles
    vmovupd 32(%rsi), %ymm3              # load next 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2          # square
    vmulpd  %ymm3, %ymm3, %ymm3          # square
    vaddpd  %ymm2, %ymm0, %ymm0          # accumulate
    vaddpd  %ymm3, %ymm1, %ymm1          # accumulate
    add     $64, %rsi                    # advance pointer by 8 doubles (64 bytes)
    dec     %rcx
    jnz     .Lvector_loop

.Lvector_done:
    # Combine the two YMM accumulators into a single scalar in xmm0
    vaddpd  %ymm1, %ymm0, %ymm0          # ymm0 = ymm0 + ymm1
    vextractf128 $1, %ymm0, %xmm1        # extract high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0          # add high and low 128 bits
    vhaddpd %xmm0, %xmm0, %xmm0          # horizontal add: xmm0[63:0] = sum of all 4 elements

    # Handle remainder elements (n % 8)
    mov     %rdi, %rcx
    and     $7, %rcx                     # rcx = n % 8
    jz      .Lsqrt

.Lremainder_loop:
    vmovsd  (%rsi), %xmm1                # load one double
    vmulsd  %xmm1, %xmm1, %xmm1          # square
    vaddsd  %xmm1, %xmm0, %xmm0          # accumulate into low 64 bits of xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lremainder_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0          # sqrt of the sum
    vzeroupper                           # clear upper YMM state for ABI compliance
    ret

.size nrm2, .-nrm2

.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # Arguments: n in %rdi, x in %rsi
    # Return: double in %xmm0

    # Compute vector iteration count (n/4) and remainder (n%4)
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4
    andq    $3, %rdi            # rdi = n % 4 (remainder)

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized loop: process 4 doubles per iteration
    testq   %rcx, %rcx
    jz      .Lvector_done

.Lvector_loop:
    vmovupd (%rsi), %ymm1       # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1 # square each element
    vaddpd  %ymm0, %ymm1, %ymm0 # accumulate
    addq    $32, %rsi           # advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lvector_done:
    # Horizontal reduction of ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd  %xmm0, %xmm1, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> sum in low 64 bits of xmm0

    # Remainder loop: process 1, 2, or 3 remaining elements
    testq   %rdi, %rdi
    jz      .Lremainder_done

.Lremainder_loop:
    movsd   (%rsi), %xmm1           # load one double
    mulsd   %xmm1, %xmm1            # square
    addsd   %xmm1, %xmm0            # accumulate
    addq    $8, %rsi                # advance pointer by 8 bytes
    decq    %rdi
    jnz     .Lremainder_loop

.Lremainder_done:
    # Final square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2

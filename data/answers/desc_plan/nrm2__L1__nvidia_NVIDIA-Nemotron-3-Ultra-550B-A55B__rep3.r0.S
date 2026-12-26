.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # Zero the vector accumulator (YMM0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # RCX = n / 4  (vector loop count)
    mov     %rdi, %rcx
    shr     $2, %rcx

    # RDX = n % 4  (remainder count)
    mov     %rdi, %rdx
    and     $3, %rdx

    # Main vector loop: process 4 doubles per iteration
    test    %rcx, %rcx
    jz      .Lreduce

.Lvector_loop:
    vmovupd (%rsi), %ymm1          # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1    # square each element
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $32, %rsi              # advance pointer by 32 bytes
    dec     %rcx
    jnz     .Lvector_loop

.Lreduce:
    # Reduce YMM0 (4 partial sums) to a single scalar in XMM0
    vextractf128 $1, %ymm0, %xmm1  # extract high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0
    haddpd       %xmm0, %xmm0      # horizontal add -> low 64 bits = total sum

    # Process remainder elements (0 to 3)
    test    %rdx, %rdx
    jz      .Lsqrt
    mov     %rdx, %rcx             # use RCX as remainder counter

.Lremainder_loop:
    movsd  (%rsi), %xmm1           # load one double
    mulsd  %xmm1, %xmm1            # square
    addsd  %xmm1, %xmm0            # accumulate into scalar sum
    addq   $8, %rsi                # advance pointer by 8 bytes
    dec    %rcx
    jnz    .Lremainder_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    # square root of the sum
    ret

.size nrm2, .-nrm2

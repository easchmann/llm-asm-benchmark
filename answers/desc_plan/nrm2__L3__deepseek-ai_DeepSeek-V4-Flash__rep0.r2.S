.globl nrm2
.text

nrm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # x pointer

    # Compute main loop trip count = n / 4
    movq %rbx, %r13
    shrq $2, %r13            # r13 = n / 4

    # Compute remainder = n % 4
    movq %rbx, %r14
    andq $3, %r14            # r14 = n % 4

    # Zero accumulator for vector lanes
    vxorps %ymm0, %ymm0, %ymm0

    # If main loop count is zero, skip to remainder handling
    testq %r13, %r13
    jz  .Lremainder

    # Main vector loop: process 4 doubles at a time
.Lmain_loop:
    vmovupd (%r12), %ymm1    # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm2   # square each
    vaddpd %ymm2, %ymm0, %ymm0   # accumulate
    addq $32, %r12           # advance pointer by 32 bytes
    decq %r13
    jnz .Lmain_loop

.Lremainder:
    # Handle remainder cases 0-3
    cmpq $0, %r14
    je  .Lreduction

    # Zero a separate accumulator for remainder
    vxorps %xmm3, %xmm3, %xmm3

    cmpq $2, %r14
    jl  .Lrem1               # remainder == 1
    je  .Lrem2               # remainder == 2

    # remainder == 3: process 2 doubles then 1 double
    vmovupd (%r12), %xmm1    # load 2 doubles (128-bit)
    vmulpd %xmm1, %xmm1, %xmm2
    vaddpd %xmm2, %xmm3, %xmm3
    addq $16, %r12

    # fall through to remainder == 1
.Lrem1:
    # process 1 double
    movsd (%r12), %xmm1
    mulsd %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    jmp .Lrem_done

.Lrem2:
    # process 2 doubles
    vmovupd (%r12), %xmm1
    vmulpd %xmm1, %xmm1, %xmm2
    vaddpd %xmm2, %xmm3, %xmm3

.Lrem_done:
    # Add remainder accumulator into main accumulator low lanes
    # We need to add xmm3 to the low 128 bits of ymm0
    vaddpd %xmm3, %xmm0, %xmm0

.Lreduction:
    # Reduce accumulator: ymm0 has 4 partial sums
    vextractf128 $1, %ymm0, %xmm1   # upper 2 lanes
    vaddpd %xmm1, %xmm0, %xmm0      # combine upper+lower
    # Now xmm0 has 2 partial sums (low + high)
    vshufpd $0x01, %xmm0, %xmm0, %xmm1  # swap
    vaddpd %xmm1, %xmm0, %xmm0      # total sum in low 64 bits

    # Compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

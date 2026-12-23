.text
.globl dot
dot:
    # System V:
    # rdi = n
    # rsi = x
    # rdx = y

    xorps %xmm0, %xmm0            # accumulator = 0.0
    test %rdi, %rdi
    jz .Ldone                     # n == 0, return 0

    # If n < 4, go directly to scalar
    cmp $4, %rdi
    jl .Lscalar

    # Vector path: process 4 doubles (32 bytes) per iteration
    movq %rdi, %r8                # n
    shr $2, %r8                   # number of full 4-element groups
    and $3, %rdi                  # remainder (0..3)

    xorps %xmm1, %xmm1            # acc2
    xorps %xmm2, %xmm2            # acc3
    xorps %xmm3, %xmm3            # acc4

.Lvec_loop:
    test %r8, %r8
    jz .Lvec_done

    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $128, %rsi
    addq $128, %rdx
    decq %r8
    jmp .Lvec_loop

.Lvec_done:
    # Sum the four ymm accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Horizontal sum within ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilps $0x4E, %xmm0, %xmm1   # swap high/low doubles
    vaddsd %xmm1, %xmm0, %xmm0      # final in xmm0[0]

    # Handle remainder (0..3 elements)
    test %rdi, %rdi
    jz .Ldone

.Lscalar:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar

.Ldone:
    ret

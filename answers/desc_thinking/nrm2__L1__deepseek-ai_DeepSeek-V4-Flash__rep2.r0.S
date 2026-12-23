.globl nrm2
nrm2:
    # rdi = n, rsi = x
    # Compute sum of squares and return sqrt

    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = 0 (accumulator)
    vxorpd %ymm1, %ymm1, %ymm1      # ymm1 = 0 (for 4 doubles)

    # Process 4 doubles per iteration
    movq %rdi, %r8                  # r8 = n
    shrq $2, %r8                    # r8 = n / 4
    testq %r8, %r8
    je .Lloop_remainder             # if n < 4, go to remainder

.Lloop4:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2      # ymm2 = x[i]^2 ... x[i+3]^2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %rsi
    decq %r8
    jne .Lloop4

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = low128 + high128
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm0, %xmm0      # keep lower 64-bit result (scalar)

    # Handle remainder (n % 4)
.Lloop_remainder:
    movq %rdi, %rcx
    andq $3, %rcx                   # rcx = n % 4
    testq %rcx, %rcx
    je .Ldone

.Lloop1:
    movsd (%rsi), %xmm2
    mulsd %xmm2, %xmm2              # x[i]^2
    addsd %xmm2, %xmm0              # s += x[i]^2
    addq $8, %rsi
    decq %rcx
    jne .Lloop1

.Ldone:
    sqrtsd %xmm0, %xmm0             # sqrt(s)
    ret

# axpy: y = a * x + y
# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 calling convention

.text
.globl axpy
axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y

    # Broadcast scalar a to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    mov %rdi, %rcx          # rcx = n
    shr $2, %rcx            # number of 4-element chunks
    and $3, %rdi            # remainder (n % 4)

    test %rcx, %rcx
    jz .Lremainder          # if no whole chunks, skip vector loop

.Lloop:
    # Load 4 x elements and 4 y elements
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    # y = a*x + y
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2

    # Store back to y
    vmovupd %ymm2, (%rdx)

    add $32, %rsi           # advance by 4 doubles
    add $32, %rdx
    dec %rcx
    jnz .Lloop

.Lremainder:
    test %rdi, %rdi
    jz .Ldone               # no leftover elements

.Lremloop:
    # Scalar handling for remaining 1..3 elements
    movsd (%rsi), %xmm1     # load x
    movsd (%rdx), %xmm2     # load y

    mulsd %xmm0, %xmm1      # a * x
    addsd %xmm1, %xmm2      # y + a*x
    movsd %xmm2, (%rdx)     # store

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lremloop

.Ldone:
    vzeroupper              # clear upper YMM bits
    ret

.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    # Broadcast a into ymm0 for vector operations
    vbroadcastsd %xmm0, %ymm0

    # rcx = n / 4 (number of full vector iterations)
    movq %rdi, %rcx
    shrq $2, %rcx

    # rdi = n % 4 (tail count)
    andq $3, %rdi

    # Vector loop: process 4 doubles at a time
    testq %rcx, %rcx
    jz .Ltail

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .Lvector_loop

.Ltail:
    # Scalar tail: process remaining 0-3 elements
    testq %rdi, %rdi
    jz .Ldone

.Ltail_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Ltail_loop

.Ldone:
    ret

.text
.globl axpy
.type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Process 4 elements at a time
    movq %rdi, %rcx
    shrq $2, %rcx               # rcx = n / 4
    testq %rcx, %rcx
    je .Lremainder

.Lloop:
    vmovupd (%rsi), %ymm1       # load x[i..i+3]
    vmovupd (%rdx), %ymm2       # load y[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm3  # ymm3 = a * x
    vaddpd %ymm2, %ymm3, %ymm3  # ymm3 = a*x + y
    vmovupd %ymm3, (%rdx)       # store back
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jne .Lloop

.Lremainder:
    movq %rdi, %rcx
    andq $3, %rcx               # rcx = n % 4
    testq %rcx, %rcx
    je .Ldone

.Lscalar:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Lscalar

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
.section .note.GNU-stack,"",@progbits

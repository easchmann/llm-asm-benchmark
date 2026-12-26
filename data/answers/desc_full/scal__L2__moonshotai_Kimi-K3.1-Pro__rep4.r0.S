.text
.globl scal
.type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0

    # Process 16 doubles per iteration.
    movq %rdi, %rcx
    shrq $4, %rcx
    jz .Lprocess4

.Lloop16:
    vmovupd   0(%rsi), %ymm1
    vmovupd  32(%rsi), %ymm2
    vmovupd  64(%rsi), %ymm3
    vmovupd  96(%rsi), %ymm4

    vmulpd %ymm0, %ymm1, %ymm1
    vmulpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm0, %ymm4, %ymm4

    vmovupd %ymm1,   0(%rsi)
    vmovupd %ymm2,  32(%rsi)
    vmovupd %ymm3,  64(%rsi)
    vmovupd %ymm4,  96(%rsi)

    addq $128, %rsi
    decq %rcx
    jnz .Lloop16

.Lprocess4:
    # Process the remaining groups of four doubles.
    movq %rdi, %rcx
    andq $15, %rcx
    shrq $2, %rcx
    jz .Ltail

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)

    addq $32, %rsi
    decq %rcx
    jnz .Lloop4

.Ltail:
    # Process the final zero to three doubles.
    andq $3, %rdi
    jz .Ldone

.Ltail_loop:
    vmulsd (%rsi), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi)

    addq $8, %rsi
    decq %rdi
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal

.section .note.GNU-stack,"",@progbits

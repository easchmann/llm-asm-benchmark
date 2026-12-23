.globl scal
.type scal, @function
scal:
    # Check if n is small enough to skip vector loop
    movq %rdi, %rax
    shrq $2, %rax          # rax = n / 4
    andq $3, %rdi          # rdi = n % 4

    # If n >= 4, run vector loop
    testq %rax, %rax
    jz .Lremainder

    # Broadcast scalar a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.Lmain_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rax
    jnz .Lmain_loop

.Lremainder:
    testq %rdi, %rdi
    jz .Ldone

.Lrem_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Lrem_loop

.Ldone:
    ret
.size scal, .-scal

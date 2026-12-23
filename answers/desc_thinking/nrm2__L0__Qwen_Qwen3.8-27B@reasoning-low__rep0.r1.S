.globl nrm2
.type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Return in %xmm0

    vpxor %ymm0, %ymm0, %ymm0       # ymm0 = 0 (4-lane accumulator)

    movq %rdi, %rax
    shrq $2, %rax                    # rax = n / 4
    movq %rdi, %rcx
    andq $3, %rcx                    # rcx = n % 4

.Lmain_loop:
    vmovapd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    decq %rax
    jnz .Lmain_loop

    # Reduce ymm0 {acc3, acc2, acc1, acc0} to a scalar sum
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {acc3, acc2}
    vzeroupper

    # xmm0 = {acc1, acc0}, xmm1 = {acc3, acc2}
    addsd %xmm1, %xmm0              # xmm0 = {acc1, acc0+acc2}
    movapd %xmm0, %xmm2             # save
    unpckhpd %xmm0, %xmm0           # xmm0 = {acc1, acc1}
    unpckhpd %xmm1, %xmm1           # xmm1 = {acc3, acc3}
    addsd %xmm1, %xmm0              # xmm0 = {acc1, acc1+acc3}
    addsd %xmm0, %xmm2              # xmm2[0] = acc0+acc1+acc2+acc3

    # Handle remainder (0–3 elements)
.Lrem_loop:
    testq %rcx, %rcx
    je .Ldone
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm2
    addq $8, %rsi
    decq %rcx
    jmp .Lrem_loop

.Ldone:
    movsd %xmm2, %xmm0
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2

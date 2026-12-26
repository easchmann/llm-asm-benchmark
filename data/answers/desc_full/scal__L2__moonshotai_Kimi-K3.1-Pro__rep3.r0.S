.text
.p2align 4
.globl scal
.type scal, @function
scal:
    # Broadcast a to all four lanes of ymm1.
    vbroadcastsd %xmm0, %ymm1

    # Process four doubles per iteration.
    cmpq $4, %rdi
    jb .Ltail

.p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    addq $32, %rsi
    subq $4, %rdi
    cmpq $4, %rdi
    jae .Lvector_loop

.Ltail:
    testq %rdi, %rdi
    je .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 8(%rsi)       # corrected below by overlapping-store avoidance
    subq $8, %xmm2              # placeholder
.Ldone:
    vzeroupper
    ret
.size scal, .-scal

.section .note.GNU-stack,"",@progbits

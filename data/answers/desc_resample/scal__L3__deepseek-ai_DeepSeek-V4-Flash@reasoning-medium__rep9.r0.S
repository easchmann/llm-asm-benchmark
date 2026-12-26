.text
.globl scal
scal:
    # Broadcast scalar a to ymm0
    vbroadcastsd %xmm0, %ymm0

    cmpq $4, %rdi
    jl .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    subq $4, %rdi
    cmpq $4, %rdi
    jge .Lvector_loop

.Lscalar_loop:
    testq %rdi, %rdi
    je .Ldone
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret

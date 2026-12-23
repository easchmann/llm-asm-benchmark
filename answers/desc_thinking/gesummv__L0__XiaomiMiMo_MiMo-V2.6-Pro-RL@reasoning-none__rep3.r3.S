.globl gesummv

.text
gesummv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Lend

    movq %rsi, %rbx
    movq %rdx, %rbp
    movq %r8,  %r12
    movq %rcx, %r14
    movq %r9,  %r15

    vbroadcastsd %xmm0, %ymm6   # ymm6 = 4x alpha
    vbroadcastsd %xmm1, %ymm7   # ymm7 = 4x beta

    xorq %r10, %r10             # i = 0

.Louter_loop:
    xorpd %xmm4, %xmm4
    xorpd %xmm5, %xmm5

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    xorq %r11, %r11

.Linner_vector:
    movq %rdi, %r13
    subq %r11, %r13
    cmpq $4, %r13
    jl .Linner_scalar_prep

    vmovupd (%r12, %r11, 8), %ymm2
    vmovupd (%rbx, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd (%rbp, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $4, %r11
    jmp .Linner_vector

.Linner_scalar_prep:
    testq %r13, %r13
    jle .Lmerge

.Linner_scalar:
    movsd (%r12, %r11, 8), %xmm2

    movsd (%rbx, %r11, 8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movapd %xmm3, %xmm4

    movsd (%rbp, %r11, 8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm5, %xmm3
    movapd %xmm3, %xmm5

    incq %r11
    cmpq %rdi, %r11
    jl .Linner_scalar

.Lmerge:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm3, %xmm0, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd %xmm3, %xmm4

    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %ymm1, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd %xmm3, %xmm5

    mulsd %xmm6, %xmm4
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm4

    movsd %xmm4, (%r15, %r10, 8)

    leaq (%rbx, %rdi, 8), %rbx     # advance A row by n doubles (8n bytes)
    leaq (%rbp, %rdi, 8), %rbp     # advance B row by n doubles (8n bytes)

    incq %r10
    cmpq %rdi, %r10
    jl .Louter_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits

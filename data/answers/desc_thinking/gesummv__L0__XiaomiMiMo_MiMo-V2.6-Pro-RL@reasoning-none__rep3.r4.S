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

    movq %rsi, %rbx   # ptr to A row (advances)
    movq %rdx, %rbp   # ptr to B row (advances)
    movq %r8,  %r12   # tmp
    movq %rcx, %r14   # A base (unused later)
    movq %r9,  %r15   # y

    vbroadcastsd %xmm0, %ymm6   # 4x alpha
    vbroadcastsd %xmm1, %ymm7   # 4x beta

    xorq %r10, %r10             # i = 0

.Louter_loop:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xorpd  %xmm4, %xmm4
    xorpd  %xmm5, %xmm5

    xorq %r11, %r11

    # Run 4 at a time while at least 16 remain (keeps epilogue logic simple)
.Linner_vector:
    movq %rdi, %r13
    subq %r11, %r13
    cmpq $16, %r13
    jl .Linner_tail

    vmovupd (%r12, %r11, 8), %ymm2
    vmovupd (%rbx, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd (%rbp, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    vmovupd 32(%r12, %r11, 8), %ymm2
    vmovupd 32(%rbx, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd 32(%rbp, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    vmovupd 64(%r12, %r11, 8), %ymm2
    vmovupd 64(%rbx, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd 64(%rbp, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    vmovupd 96(%r12, %r11, 8), %ymm2
    vmovupd 96(%rbx, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd 96(%rbp, %r11, 8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $16, %r11
    jmp .Linner_vector

.Linner_tail:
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
    vaddpd %xmm0, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm2
    addsd %xmm2, %xmm3
    addsd %xmm4, %xmm3

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %ymm1, %ymm2, %ymm2
    vpermilpd $1, %xmm2, %xmm1
    addsd %xmm1, %xmm2
    addsd %xmm5, %xmm2

    mulsd %xmm6, %xmm3
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm3

    movsd %xmm3, (%r15, %r10, 8)

    leaq (%rbx, %rdi, 8), %rbx
    leaq (%rbp, %rdi, 8), %rbp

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

    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx
    movq %rsi, %r8
    movq %rdx, %r9

    # r10 = n/4, r11 = n%4
    movq %rcx, %r10
    sarq $2, %r10
    movq %rcx, %r11
    andq $3, %r11

    testq %r10, %r10
    jz .Lscalar

.Lvector_loop:
    vmovdqu (%r8), %ymm0

    # SWAR popcount per 64-bit lane
    vpsrlq $1, %ymm0, %ymm1
    vmovdqa .Lmask55(%rip), %ymm2
    vpand %ymm2, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    vmovdqa .Lmask33(%rip), %ymm3
    vpand %ymm3, %ymm0, %ymm4
    vpsrlq $2, %ymm0, %ymm1
    vpand %ymm3, %ymm1, %ymm1
    vpaddq %ymm4, %ymm1, %ymm0

    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vmovdqa .Lmask0f(%rip), %ymm2
    vpand %ymm2, %ymm0, %ymm0

    # horizontal sum via shifts
    vpsrlq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $16, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $32, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vmovdqa .Lmaskff(%rip), %ymm2
    vpand %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%r9)

    addq $32, %r8
    addq $32, %r9
    decq %r10
    jnz .Lvector_loop

.Lscalar:
    testq %r11, %r11
    jz .Ldone

    movq %r11, %rbx
.Lscalar_loop:
    movq (%r8), %rax
    popcnt %rax, %rax
    movq %rax, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rbx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lmask55:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask33:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask0f:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.Lmaskff:
    .quad 0x00000000000000FF
    .quad 0x00000000000000FF
    .quad 0x00000000000000FF
    .quad 0x00000000000000FF

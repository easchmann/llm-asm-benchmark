.globl popcount
popcount:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi = n, rsi = a, rdx = counts
    movq %rdi, %r8          # r8 = n
    testq %r8, %r8
    jz .Lreturn

    # compute n/4 and n%4
    movq %r8, %rax
    shrq $2, %rax           # rax = n/4
    movq %r8, %rcx
    andq $3, %rcx           # rcx = n%4

    # vector loop: process 4 elements per iteration
    testq %rax, %rax
    jz .Lscalar_tail

    # r12 = a + (n/4)*32
    movq %rax, %r9
    shlq $5, %r9
    leaq (%rsi,%r9), %r12
    movq %rsi, %r14         # r14 = a
    movq %rdx, %r13         # r13 = counts

.Lvector_loop:
    vmovdqu (%r14), %ymm0
    # SWAR popcount for 4 x 64-bit lanes
    vpsrlq $1, %ymm0, %ymm1
    vpand L_5555(%rip), %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0
    vpsrlq $2, %ymm0, %ymm1
    vpand L_3333(%rip), %ymm0, %ymm0
    vpand L_3333(%rip), %ymm1, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand L_0f0f(%rip), %ymm0, %ymm0
    # multiply by 0x0101010101010101 and sum bytes
    vpmullq L_mult(%rip), %ymm0, %ymm0
    vpsrlq $56, %ymm0, %ymm0

    vmovdqu %ymm0, (%r13)
    addq $32, %r14
    addq $32, %r13
    cmpq %r12, %r14
    jb .Lvector_loop

.Lscalar_tail:
    testq %rcx, %rcx
    jz .Lreturn

.Lscalar_loop:
    movq (%r14), %rax       # load value
    # scalar SWAR popcount using only rax, rbx, r9, r10
    movq %rax, %rbx
    shrq $1, %rbx
    movabsq $0x5555555555555555, %r10
    andq %r10, %rbx
    subq %rbx, %rax         # x = x - ((x>>1) & 0x55...)

    movq %rax, %rbx
    shrq $2, %rbx
    movabsq $0x3333333333333333, %r10
    andq %r10, %rax         # x & 0x33...
    andq %r10, %rbx         # (x>>2) & 0x33...
    addq %rbx, %rax         # x = (x & 0x33...) + ((x>>2) & 0x33...)

    movq %rax, %rbx
    shrq $4, %rbx
    addq %rbx, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq %r10, %rax         # x & 0x0f0f...

    # multiply by 0x0101010101010101 to sum bytes
    movabsq $0x0101010101010101, %r10
    imulq %r10, %rax
    shrq $56, %rax

    movq %rax, (%r13)
    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jnz .Lscalar_loop

.Lreturn:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 32
L_5555:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
L_3333:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
L_0f0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
L_mult:
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101

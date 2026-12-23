    .text
    .globl popcount
    .type popcount, @function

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
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.Lmask00ff:
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
.Lmask0000ffff:
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff

    .text
popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load arguments
    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r12        # r12 = a
    movq    %rdx, %r13        # r13 = counts

    xorl    %ebx, %ebx        # i = 0

    # Main loop: process 4 elements at a time while i+4 <= n
    cmpq    $4, %r14
    jl      .Lremainder

.Lvector_loop:
    # Check if i+4 <= n
    leaq    -4(%r14), %rax
    cmpq    %rax, %rbx
    jg      .Lremainder

    # Load 4 elements
    vmovdqu (%r12,%rbx,8), %ymm0

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq  $1, %ymm0, %ymm1
    vmovdqa .Lmask55(%rip), %ymm2
    vpand   %ymm2, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq  $2, %ymm0, %ymm1
    vmovdqa .Lmask33(%rip), %ymm2
    vpand   %ymm2, %ymm0, %ymm3
    vpand   %ymm2, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm3, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa .Lmask0f(%rip), %ymm2
    vpand   %ymm2, %ymm0, %ymm0

    # Step 4: sum bytes horizontally
    # x = (x + (x >> 8)) & 0x00ff00ff00ff00ff
    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa .Lmask00ff(%rip), %ymm2
    vpand   %ymm2, %ymm0, %ymm0

    # x = (x + (x >> 16)) & 0x0000ffff0000ffff
    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqa .Lmask0000ffff(%rip), %ymm2
    vpand   %ymm2, %ymm0, %ymm0

    # x = (x + (x >> 32))
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Store results
    vmovdqu %ymm0, (%r13,%rbx,8)

    addq    $4, %rbx
    jmp     .Lvector_loop

.Lremainder:
    cmpq    %r14, %rbx
    jge     .Ldone

.Lscalar_loop:
    movq    (%r12,%rbx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%r13,%rbx,8)
    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lscalar_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits

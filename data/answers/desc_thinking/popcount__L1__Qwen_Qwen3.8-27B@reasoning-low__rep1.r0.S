    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %r12        # r12 = a
    movq    %rdx, %r13        # r13 = counts
    movq    %rdi, %r14        # r14 = n

    xorq    %rcx, %rcx        # i = 0

.Lloop:
    movq    (%r12, %rcx, 8), %rbx   # rbx = a[i]

    # Step 1: rbx = rbx - ((rbx >> 1) & 0x5555...)
    movq    %rbx, %r11
    shrq    $1, %r11
    andq    .Lmask1(%rip), %r11
    subq    %r11, %rbx

    # Step 2: rbx = (rbx & 0x3333...) + ((rbx >> 2) & 0x3333...)
    movq    %rbx, %r11
    shrq    $2, %r11
    andq    .Lmask2(%rip), %r11
    andq    .Lmask2(%rip), %rbx
    addq    %r11, %rbx

    # Step 3: rbx = (rbx + (rbx >> 4)) & 0x0F0F...
    movq    %rbx, %r11
    shrq    $4, %r11
    addq    %r11, %rbx
    andq    .Lmask3(%rip), %rbx

    # Step 4: rbx = (rbx * 0x0101...) >> 56  (sum all 16 nibbles)
    movq    .Lmask4(%rip), %rax
    mulq    %rbx
    shrq    $56, %rax

    # Store result
    movq    %rax, (%r13, %rcx, 8)

    incq    %rcx
    decq    %r14
    jne     .Lloop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 8
.Lmask1:
    .quad   0x5555555555555555
.Lmask2:
    .quad   0x3333333333333333
.Lmask3:
    .quad   0x0F0F0F0F0F0F0F0F
.Lmask4:
    .quad   0x0101010101010101

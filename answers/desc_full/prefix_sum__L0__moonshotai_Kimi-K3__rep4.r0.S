.arch haswell

    .section .rodata
    .balign 32
.Lmask_shift1: .quad 0, -1, -1, -1
.Lmask_shift2: .quad 0, 0, -1, -1

    .text
    .p2align 4
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    vpxor   %ymm4, %ymm4, %ymm4        # running offset broadcast, initially 0
    vmovdqa .Lmask_shift1(%rip), %ymm5
    vmovdqa .Lmask_shift2(%rip), %ymm6

    movq    %rdi, %rcx
    shrq    $2, %rcx                   # number of 4-long blocks
    je      .Ltail

    .p2align 4
.Lblock_loop:
    vmovdqu (%rsi), %ymm0              # x0,x1,x2,x3

    # Inclusive scan inside the 4 lanes:
    # y = x + ([0,x0,x1,x2])
    # z = y + ([0,0,y0,y1])
    vpermq  $0x90, %ymm0, %ymm1        # x0,x0,x1,x2
    vpand   %ymm5, %ymm1, %ymm1        # 0,x0,x1,x2
    vpaddq  %ymm1, %ymm0, %ymm0        # x0, x0+x1, x1+x2, x2+x3

    vpermq  $0x40, %ymm0, %ymm1        # y0,y0,y0,y1
    vpand   %ymm6, %ymm1, %ymm1        # 0,0,y0,y1
    vpaddq  %ymm1, %ymm0, %ymm0        # local prefix sums

    vpaddq  %ymm4, %ymm0, %ymm0        # add running offset
    vmovdqu %ymm0, (%rdx)
    vpermq  $0xff, %ymm0, %ymm4        # new running offset = lane 3 broadcast

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lblock_loop

.Ltail:
    movq    %rdi, %rcx
    andl    $3, %ecx                   # remaining elements: 0..3
    je      .Ldone
    vmovq   %xmm4, %rax                # scalar running sum

.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits

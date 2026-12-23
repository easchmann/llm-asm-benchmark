    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorq    %r9, %r9                 # s = 0

    movq    %rdi, %rcx
    shrq    $2, %rcx                 # rcx = n / 4
    jz      .Lscalar                 # n < 4 -> purely scalar

    # ---------- vector loop: 4 longs at a time ----------
.Lvloop:
    vmovdqu (%rsi), %ymm0            # ymm0 = [x0, x1, x2, x3]
    addq    $32, %rsi

    # 1-lane right shift, zero fill: [0, x0, x1, x2]
    vpermq  $0x93, %ymm0, %ymm1      # [x3, x0, x1, x2]
    vmovdqa .Lmask1(%rip), %ymm2
    vpand   %ymm2, %ymm1, %ymm1      # [0, x0, x1, x2]
    vpaddq  %ymm1, %ymm0, %ymm1      # [x0, x0+x1, x1+x2, x2+x3]

    # 2-lane right shift, zero fill: [0, 0, x0, x1]
    vpermq  $0x4e, %ymm0, %ymm3      # [x2, x3, x0, x1]
    vmovdqa .Lmask2(%rip), %ymm2
    vpand   %ymm2, %ymm3, %ymm3      # [0, 0, x0, x1]
    vpaddq  %ymm3, %ymm1, %ymm1      # [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    # broadcast scalar running sum and add to every lane
    vmovq   %r9, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq  %ymm3, %ymm1, %ymm1

    vmovdqu %ymm1, (%rdx)
    addq    $32, %rdx

    # extract lane 3 as new scalar running sum
    vextracti128 $1, %ymm1, %xmm3
    vpextrq $1, %xmm3, %r9

    decq    %rcx
    jne     .Lvloop

    # remaining elements: n % 4
    andq    $3, %rdi
    jz      .Ldone

    # ---------- scalar tail ----------
.Lscalar:
    movq    (%rsi), %rax
    addq    %rax, %r9
    movq    %r9, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum

    .section .rodata
    .align 32
.Lmask1:                    # keep lanes 1,2,3; zero lane 0
    .quad   0, -1, -1, -1
.Lmask2:                    # keep lanes 2,3;   zero lanes 0,1
    .quad   0,  0, -1, -1

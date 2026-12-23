.section .rodata
.align 16
mask1:
    .quad 0x5555555555555555
mask2:
    .quad 0x3333333333333333
mask3:
    .quad 0x0f0f0f0f0f0f0f0f

.text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    cmp     $0, %rdi
    jle     .Lreturn

    # scalar masks / multiplier
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

    # vector constants
    vpbroadcastq mask1(%rip), %ymm1
    vpbroadcastq mask2(%rip), %ymm2
    vpbroadcastq mask3(%rip), %ymm3
    vpxor   %ymm4, %ymm4, %ymm4

.Lvector_loop:
    cmp     $4, %rdi
    jl      .Lscalar_start

    vmovdqu (%rsi), %ymm0               # load 4 x uint64

    # x = x - ((x >> 1) & mask1)
    vpsrlq  $1, %ymm0, %ymm5
    vpand   %ymm5, %ymm1, %ymm5
    vpsubq  %ymm5, %ymm0, %ymm0

    # x = (x & mask2) + ((x >> 2) & mask2)
    vpsrlq  $2, %ymm0, %ymm5
    vpand   %ymm5, %ymm2, %ymm5
    vpand   %ymm0, %ymm2, %ymm0
    vpaddq  %ymm5, %ymm0, %ymm0

    # x = (x + (x >> 4)) & mask3
    vpsrlq  $4, %ymm0, %ymm5
    vpaddq  %ymm5, %ymm0, %ymm0
    vpand   %ymm0, %ymm3, %ymm0

    # sum byte counts inside each 64-bit lane
    vpsadbw %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lvector_loop

.Lscalar_start:
    testq   %rdi, %rdi
    jz      .Lreturn

.Lscalar_loop:
    movq    (%rsi), %rax

    # x = x - ((x >> 1) & mask1)
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    # x = (x & mask2) + ((x >> 2) & mask2)
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax

    # x = (x + (x >> 4)) & mask3
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    # Collapse byte sums: multiply by 0x0101010101010101 and take high byte
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.section .note.GNU-stack,"",@progbits

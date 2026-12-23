.section .rodata
.align 16
mask1: .quad 0x5555555555555555
mask2: .quad 0x3333333333333333
mask3: .quad 0x0f0f0f0f0f0f0f0f

.text
.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    cmp     $0, %rdi
    jle     .Lreturn

    # vector loop, process 4 elements per iteration
    vpbroadcastq mask1(%rip), %ymm1   # ymm1 = 0x5555...
    vpbroadcastq mask2(%rip), %ymm2   # ymm2 = 0x3333...
    vpbroadcastq mask3(%rip), %ymm3   # ymm3 = 0x0f0f...
    vpxor   %ymm4, %ymm4, %ymm4       # zero for vpsadbw

.Lvector_loop:
    cmp     $4, %rdi
    jl      .Lscalar_start

    vmovdqu (%rsi), %ymm0             # load 4 uint64 values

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

    # sum bytes within each 64‑bit lane
    vpsadbw %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lvector_loop

.Lscalar_start:
    cmp     $0, %rdi
    je      .Lreturn

.Lscalar_loop:
    movq    (%rsi), %rax
    # scalar SWAR popcount for a 64‑bit value
    movq    %rax, %r10
    shrq    $1, %r10
    andq    $0x5555555555555555, %r10
    subq    %r10, %rax

    movq    %rax, %r10
    andq    $0x3333333333333333, %r10
    movq    %rax, %r11
    shrq    $2, %r11
    andq    $0x3333333333333333, %r11
    addq    %r11, %r10
    movq    %r10, %rax

    movq    %rax, %r10
    shrq    $4, %r10
    addq    %r10, %rax
    andq    $0x0f0f0f0f0f0f0f0f, %rax

    # collapse byte sums
    movq    %rax, %r10
    shrq    $8, %r10
    addq    %r10, %rax
    movq    %rax, %r10
    shrq    $16, %r10
    addq    %r10, %rax
    movq    %rax, %r10
    shrq    $32, %r10
    addq    %r10, %rax
    andq    $0x7f, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.section .note.GNU-stack,"",@progbits

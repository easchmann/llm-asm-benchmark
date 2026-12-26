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

    .text
    .globl popcount
popcount:
    test    %rdi, %rdi
    jle     .Lend

    # load constants into YMM3-5 once
    vmovdqa .Lmask55(%rip), %ymm3
    vmovdqa .Lmask33(%rip), %ymm4
    vmovdqa .Lmask0f(%rip), %ymm5

    xor     %ecx, %ecx               # i = 0
    lea     -4(%rdi), %r8            # r8 = n - 4

    cmp     %r8, %rcx
    jg      .Lscalar

.Lvector:
    # load 4 consecutive unsigned long values into YMM0
    vmovdqu (%rsi,%rcx,8), %ymm0

    # v = v - ((v >> 1) & 0x5555555555555555)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm1, %ymm3, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm0, %ymm4, %ymm2
    vpand   %ymm1, %ymm4, %ymm1
    vpaddq  %ymm2, %ymm1, %ymm0

    # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm0, %ymm5, %ymm0

    # sum the 8 byte counts inside each 64-bit lane
    vpxor   %ymm2, %ymm2, %ymm2
    vpsadbw %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)

    add     $4, %rcx
    cmp     %r8, %rcx
    jle     .Lvector

.Lscalar:
    cmp     %rdi, %rcx
    jge     .Lend

.Lscalar_loop:
    mov     (%rsi,%rcx,8), %r8
    # scalar popcount using bit‑parallel algorithm
    mov     %r8, %r9
    shr     $1, %r9
    mov     $0x5555555555555555, %r10
    and     %r10, %r9
    sub     %r9, %r8

    mov     %r8, %r9
    shr     $2, %r9
    mov     $0x3333333333333333, %r10
    and     %r10, %r9
    and     %r10, %r8
    add     %r9, %r8

    mov     %r8, %r9
    shr     $4, %r9
    add     %r9, %r8
    mov     $0x0F0F0F0F0F0F0F0F, %r10
    and     %r10, %r8

    mov     $0x0101010101010101, %r10
    imul    %r10, %r8
    shr     $56, %r8

    mov     %r8, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop

.Lend:
    ret

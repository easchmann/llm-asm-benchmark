    .section .rodata
    .align 32
mask55:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
mask33:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
mask0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
maskff:
    .quad 0x00000000000000ff, 0x00000000000000ff
    .quad 0x00000000000000ff, 0x00000000000000ff

    .text
    .globl popcount
    .type popcount,@function
popcount:
    # rdi = n, rsi = a, rdx = counts
    xor     %rax, %rax          # i = 0
    mov     %rdi, %r9           # r9 = n

    vmovdqu mask55(%rip), %ymm4
    vmovdqu mask33(%rip), %ymm5
    vmovdqu mask0f(%rip), %ymm6
    vmovdqu maskff(%rip), %ymm7

.Lvec_loop:
    lea     4(%rax), %r10
    cmp     %r10, %r9
    jl      .Lscalar_loop

    vmovdqu (%rsi,%rax,8), %ymm0

    # v -= (v >> 1) & mask55
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # v = (v & mask33) + ((v >> 2) & mask33)
    vpsrlq  $2, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2
    vpand   %ymm5, %ymm0, %ymm0
    vpaddq  %ymm2, %ymm0, %ymm0

    # v = (v + (v >> 4)) & mask0f
    vpsrlq  $4, %ymm0, %ymm3
    vpaddq  %ymm3, %ymm0, %ymm0
    vpand   %ymm6, %ymm0, %ymm0

    # horizontal byte sum within each 64-bit lane
    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vpand   %ymm7, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rax,8)

    add     $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rax, %r9
    je      .Ldone

    mov     (%rsi,%rax,8), %rcx

    mov     %rcx, %r8
    shr     $1, %r8
    movabs  $0x5555555555555555, %r11
    and     %r11, %r8
    sub     %r8, %rcx

    mov     %rcx, %r8
    shr     $2, %r8
    movabs  $0x3333333333333333, %r11
    and     %r11, %r8
    and     %r11, %rcx
    add     %r8, %rcx

    mov     %rcx, %r8
    shr     $4, %r8
    add     %r8, %rcx
    movabs  $0x0f0f0f0f0f0f0f0f, %r11
    and     %r11, %rcx

    mov     %rcx, %r8
    shr     $8, %r8
    add     %r8, %rcx

    mov     %rcx, %r8
    shr     $16, %r8
    add     %r8, %rcx

    mov     %rcx, %r8
    shr     $32, %r8
    add     %r8, %rcx

    and     $0xff, %rcx
    mov     %rcx, (%rdx,%rax,8)

    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size popcount, .-popcount

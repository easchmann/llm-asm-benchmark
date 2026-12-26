    .section .rodata
    .align 32
nibble_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
low_mask:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f

    .text
    .globl popcount
    .type popcount,@function
popcount:
    # rdi = n, rsi = a, rdx = counts
    vmovdqa nibble_table(%rip), %ymm8    # table, duplicated per 128-bit lane
    vmovdqa low_mask(%rip), %ymm9        # 0x0f per byte
    vpxor   %ymm10, %ymm10, %ymm10       # zero register

    xor     %rcx, %rcx                   # rcx = i = 0
    mov     %rdi, %r9
    sub     $4, %r9                      # r9 = n - 4

    cmp     $0, %r9
    jl      .Lremainder                  # if n < 4, skip vector loop

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0         # load 4 x u64

    vpand   %ymm9, %ymm0, %ymm1          # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm9, %ymm2, %ymm2          # high nibbles

    vpshufb %ymm1, %ymm8, %ymm3          # popcount of low nibbles per byte
    vpshufb %ymm2, %ymm8, %ymm4          # popcount of high nibbles per byte

    vpaddb  %ymm4, %ymm3, %ymm5          # popcount per byte (0..8)

    vpsadbw %ymm10, %ymm5, %ymm6         # sum groups of 8 bytes -> per 64-bit lane count

    vmovdqu %ymm6, (%rdx,%rcx,8)         # store 4 counts

    add     $4, %rcx
    cmp     %rcx, %r9
    jge     .Lvec_loop

.Lremainder:
    cmp     %rcx, %rdi
    je      .Ldone

.Lscalar_loop:
    mov     (%rsi,%rcx,8), %rax

    mov     %rax, %r10
    shr     $1, %r10
    movabs  $0x5555555555555555, %r11
    and     %r11, %r10
    sub     %r10, %rax

    movabs  $0x3333333333333333, %r11
    mov     %rax, %r10
    and     %r11, %rax
    shr     $2, %r10
    and     %r11, %r10
    add     %r10, %rax

    mov     %rax, %r10
    shr     $4, %r10
    add     %r10, %rax
    movabs  $0x0f0f0f0f0f0f0f0f, %r11
    and     %r11, %rax

    movabs  $0x0101010101010101, %r11
    imul    %r11, %rax
    shr     $56, %rax

    mov     %rax, (%rdx,%rcx,8)

    inc     %rcx
    cmp     %rcx, %rdi
    jg      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

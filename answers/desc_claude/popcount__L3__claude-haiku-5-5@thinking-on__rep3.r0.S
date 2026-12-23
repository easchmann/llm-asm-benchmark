# popcount.S
# void popcount(long n, const unsigned long *a, long *counts)
#
# Uses AVX2 (vpshufb nibble-lookup + vpsadbw) for groups of 4 elements,
# and a scalar SWAR routine for the remaining tail. No POPCNT, no AVX-512,
# no calls to other functions.
#
# Arguments (System V): %rdi = n, %rsi = a, %rdx = counts

    .text
    .globl popcount
    .type popcount, @function
popcount:
    xor     %eax, %eax              # i = 0
    mov     %rdi, %r8
    sub     $4, %r8                 # vector loop runs while i <= n-4
    jl      .Ltail                  # n < 4: scalar only (no AVX used)

    vmovdqu .Llut(%rip), %ymm2      # per-nibble popcount table (both 128-bit lanes)
    vmovdqu .Lmask(%rip), %ymm3     # 0x0f in every byte
    vpxor   %ymm4, %ymm4, %ymm4     # zero, for vpsadbw

.Lvec:
    vmovdqu (%rsi,%rax,8), %ymm0    # load 4 x u64
    vpsrlw  $4, %ymm0, %ymm1        # high nibbles shifted into low position
    vpand   %ymm3, %ymm0, %ymm0     # low nibble of each byte
    vpand   %ymm3, %ymm1, %ymm1     # high nibble of each byte
    vpshufb %ymm0, %ymm2, %ymm0     # popcount of low nibbles
    vpshufb %ymm1, %ymm2, %ymm1     # popcount of high nibbles
    vpaddb  %ymm1, %ymm0, %ymm0     # per-byte popcount (0..8)
    vpsadbw %ymm4, %ymm0, %ymm0     # sum bytes within each u64 -> count
    vmovdqu %ymm0, (%rdx,%rax,8)    # store 4 x long
    add     $4, %rax
    cmp     %r8, %rax
    jle     .Lvec

    vzeroupper

.Ltail:
    cmp     %rdi, %rax
    jge     .Ldone
    mov     (%rsi,%rax,8), %rcx     # x

    # x = x - ((x >> 1) & 0x5555...)
    mov     %rcx, %r8
    shr     $1, %r8
    movabs  $0x5555555555555555, %r9
    and     %r9, %r8
    sub     %r8, %rcx

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movabs  $0x3333333333333333, %r9
    mov     %rcx, %r8
    and     %r9, %rcx
    shr     $2, %r8
    and     %r9, %r8
    add     %r8, %rcx

    # x = (x + (x >> 4)) & 0x0f0f...
    mov     %rcx, %r8
    shr     $4, %r8
    add     %r8, %rcx
    movabs  $0x0f0f0f0f0f0f0f0f, %r9
    and     %r9, %rcx

    # sum bytes: multiply by 0x0101..., take top byte
    movabs  $0x0101010101010101, %r9
    imul    %r9, %rcx
    shr     $56, %rcx

    mov     %rcx, (%rdx,%rax,8)
    inc     %rax
    jmp     .Ltail

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:
    .rept 32
    .byte 0x0f
    .endr

    .section .note.GNU-stack,"",@progbits

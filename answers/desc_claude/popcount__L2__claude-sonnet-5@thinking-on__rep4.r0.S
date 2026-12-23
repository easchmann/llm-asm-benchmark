    .section .rodata
    .align 32
popcnt_tbl:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
mask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f

    .text
    .globl popcount
    .type popcount,@function
popcount:
    # rdi = n, rsi = a, rdx = counts
    xor     %r8, %r8               # processed element index
    mov     %rdi, %r9
    shr     $2, %r9                 # r9 = n / 4  (number of full 4-wide groups)
    test    %r9, %r9
    jz      .Ltail

    vmovdqa popcnt_tbl(%rip), %ymm0 # nibble popcount lookup table (replicated)
    vmovdqa mask0f(%rip), %ymm1     # 0x0f mask, one per byte
    vpxor   %ymm2, %ymm2, %ymm2     # zero vector

.Lloop4:
    vmovdqu (%rsi,%r8,8), %ymm3     # load 4 x uint64
    vpand   %ymm1, %ymm3, %ymm4     # lo nibble of every byte
    vpsrlq  $4, %ymm3, %ymm5
    vpand   %ymm1, %ymm5, %ymm5     # hi nibble of every byte
    vpshufb %ymm4, %ymm0, %ymm6     # per-byte popcount of lo nibble
    vpshufb %ymm5, %ymm0, %ymm7     # per-byte popcount of hi nibble
    vpaddb  %ymm7, %ymm6, %ymm6     # per-byte popcount of whole byte (0..8)
    vpsadbw %ymm2, %ymm6, %ymm8     # sum of 8 bytes within each 64-bit lane
    vmovdqu %ymm8, (%rdx,%r8,8)     # store 4 popcounts
    add     $4, %r8
    dec     %r9
    jnz     .Lloop4

    vzeroupper

.Ltail:
    cmp     %rdi, %r8
    jge     .Ldone

.Lscalar:
    mov     (%rsi,%r8,8), %rcx      # x = a[i]

    mov     %rcx, %rax
    shr     $1, %rax
    movabs  $0x5555555555555555, %r9
    and     %r9, %rax
    sub     %rax, %rcx              # x -= (x>>1) & 0x5555...

    mov     %rcx, %rax
    shr     $2, %rax
    movabs  $0x3333333333333333, %r9
    and     %r9, %rax
    and     %r9, %rcx
    add     %rax, %rcx              # x = (x & 0x3333...) + ((x>>2) & 0x3333...)

    mov     %rcx, %rax
    shr     $4, %rax
    add     %rax, %rcx
    movabs  $0x0f0f0f0f0f0f0f0f, %r9
    and     %r9, %rcx                # x = (x + (x>>4)) & 0x0f0f...

    movabs  $0x0101010101010101, %r9
    imul    %r9, %rcx                # x *= 0x0101...
    shr     $56, %rcx                # x >>= 56

    mov     %rcx, (%rdx,%r8,8)       # counts[i] = x

    inc     %r8
    cmp     %rdi, %r8
    jl      .Lscalar

.Ldone:
    ret
    .size popcount, .-popcount

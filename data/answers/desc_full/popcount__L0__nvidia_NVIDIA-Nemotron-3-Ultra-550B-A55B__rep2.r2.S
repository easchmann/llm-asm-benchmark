.section .rodata
.align 32
popcnt_mask_low:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
popcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constants using RIP-relative addressing */
    vmovdqa popcnt_mask_low(%rip), %ymm4    # 0x0F mask
    vmovdqa popcnt_lut(%rip), %ymm5         # nibble popcount LUT
    vpxor   %ymm3, %ymm3, %ymm3             # zero

    /* rdi = n, rsi = a, rdx = counts */
    mov     %rdi, %r8                       # r8 = n
    and     $3, %r8                         # r8 = n % 4
    shr     $2, %rdi                        # rdi = n / 4
    test    %rdi, %rdi
    jz      .Lremainder                     # skip vector loop if n < 4

.Lvector_loop:
    vmovdqu (%rsi), %ymm0                   # load 4 x uint64
    vpand   %ymm4, %ymm0, %ymm1             # low nibbles
    vpsrld  $4, %ymm0, %ymm2                # shift right 4 bits
    vpand   %ymm4, %ymm2, %ymm2             # high nibbles
    vpshufb %ymm1, %ymm5, %ymm1             # popcount low nibbles (control=%ymm1, data=%ymm5)
    vpshufb %ymm2, %ymm5, %ymm2             # popcount high nibbles
    vpaddb  %ymm2, %ymm1, %ymm1             # byte popcounts
    vpsadbw %ymm3, %ymm1, %ymm1             # sum bytes to 64-bit counts
    vmovdqu %ymm1, (%rdx)                   # store 4 x int64

    add     $32, %rsi                       # advance a by 4*8
    add     $32, %rdx                       # advance counts by 4*8
    dec     %rdi
    jnz     .Lvector_loop

.Lremainder:
    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %rax                    # load uint64
    xor     %rcx, %rcx                      # c = 0
    test    %rax, %rax
    jz      .Lstore_scalar

.Lpop_loop:
    lea     -1(%rax), %r10                  # v - 1
    and     %r10, %rax                      # v &= v - 1
    inc     %rcx                            # c++
    test    %rax, %rax
    jnz     .Lpop_loop

.Lstore_scalar:
    mov     %rcx, (%rdx)                    # store count
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                              # clean up AVX state
    ret

.size popcount, .-popcount

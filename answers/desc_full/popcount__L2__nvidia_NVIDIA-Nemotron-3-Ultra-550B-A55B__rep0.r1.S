.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    mov     %rdi, %rcx
    shr     $2, %rcx                  # rcx = n / 4 (vector iterations)
    test    %rcx, %rcx
    jz      2f                        # skip vector loop if n < 4

    # Load constants (32-byte aligned)
    vmovdqa .Lmask(%rip), %ymm4       # 0x0F mask for nibbles
    vmovdqa .Ltable(%rip), %ymm5      # 16-byte popcount table duplicated for 256-bit
    vpxor   %ymm6, %ymm6, %ymm6       # zero register for vpsadbw

1:  # Vector loop: process 4 x uint64_t per iteration
    vmovdqu (%rsi), %ymm0             # load 4 elements (unaligned)
    vmovdqa %ymm0, %ymm1              # copy for high nibble processing

    # Low nibble popcount
    vpand   %ymm4, %ymm0, %ymm0       # isolate low nibbles
    vpshufb %ymm0, %ymm5, %ymm0       # lookup popcount (indices in ymm0, table in ymm5)

    # High nibble popcount
    vpsrlq  $4, %ymm1, %ymm1          # shift high nibbles to low position
    vpand   %ymm4, %ymm1, %ymm1       # isolate high nibbles
    vpshufb %ymm1, %ymm5, %ymm1       # lookup popcount

    # Combine and horizontal sum
    vpaddb  %ymm1, %ymm0, %ymm0       # byte-wise popcounts
    vpsadbw %ymm6, %ymm0, %ymm0       # sum bytes into 4 x uint64_t (per 128-bit lane)

    vmovdqu %ymm0, (%rdx)             # store 4 counts (unaligned)

    add     $32, %rsi                 # advance a by 4 * 8 bytes
    add     $32, %rdx                 # advance counts by 4 * 8 bytes
    dec     %rcx
    jnz     1b

2:  # Scalar remainder loop (n % 4 elements)
    mov     %rdi, %rcx
    and     $3, %rcx                  # rcx = n % 4
    test    %rcx, %rcx
    jz      3f                        # jump to exit if no remainder

4:  # Remainder loop label
    mov     (%rsi), %rax              # load element
    popcnt  %rax, %rax                # hardware popcount
    mov     %rax, (%rdx)              # store count
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     4b                        # loop back

3:  # Exit
    vzeroupper                        # clear upper YMM state for ABI compliance
    ret

.size popcount, .-popcount

.section .rodata
.align 32
.Lmask:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

.Ltable:
    # popcount for 0..15, duplicated for high/low 128-bit lanes
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

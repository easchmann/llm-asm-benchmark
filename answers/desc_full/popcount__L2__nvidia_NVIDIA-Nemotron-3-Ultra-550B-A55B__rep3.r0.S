.section .rodata
.align 32
nibble_popcount:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
mask_0x0F:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    mov     rcx, rdi            # rcx = n
    mov     r8, rsi             # r8 = a
    mov     r9, rdx             # r9 = counts

    # Load constants into vector registers
    vmovdqa xmm5, [rip + nibble_popcount]
    vinserti128 ymm5, ymm5, xmm5, 1   # ymm5 = popcount table in both 128-bit lanes
    vmovdqa xmm4, [rip + mask_0x0F]
    vinserti128 ymm4, ymm4, xmm4, 1   # ymm4 = 0x0F mask in both lanes
    vpxor   ymm0, ymm0, ymm0          # ymm0 = zero

    cmp     rcx, 4
    jl      .remainder_4

.align 16
.loop4:
    vmovdqu ymm1, [r8]                # load 4 uint64 (32 bytes)
    vmovdqa ymm2, ymm1
    vpand   ymm2, ymm2, ymm4          # low nibbles
    vpshufb ymm2, ymm5, ymm2          # popcount low nibbles

    vpsrlw  ymm1, ymm1, 4             # shift each word right by 4
    vpand   ymm1, ymm1, ymm4          # high nibbles (now in low nibble position)
    vpshufb ymm1, ymm5, ymm1          # popcount high nibbles

    vpaddb  ymm1, ymm1, ymm2          # byte popcounts (0-8)
    vpsadbw ymm1, ymm1, ymm0          # sum bytes in each 64-bit lane -> four 64-bit popcounts

    vmovdqu [r9], ymm1                # store 4 counts

    add     r8, 32                    # a += 4*8
    add     r9, 32                    # counts += 4*8
    sub     rcx, 4
    cmp     rcx, 4
    jge     .loop4

.remainder_4:
    test    rcx, rcx
    jz      .done

    cmp     rcx, 2
    jl      .remainder_1

.loop2:
    vmovdqu xmm1, [r8]                # load 2 uint64 (16 bytes)
    vmovdqa xmm2, xmm1
    vpand   xmm2, xmm2, xmm4          # low nibbles (xmm4 low 128 bits = mask)
    vpshufb xmm2, xmm5, xmm2          # popcount low nibbles

    vpsrlw  xmm1, xmm1, 4
    vpand   xmm1, xmm1, xmm4
    vpshufb xmm1, xmm5, xmm1          # popcount high nibbles

    vpaddb  xmm1, xmm1, xmm2
    vpsadbw xmm1, xmm1, xmm0          # xmm0 low 128 bits = zero

    vmovdqu [r9], xmm1                # store 2 counts

    add     r8, 16
    add     r9, 16
    sub     rcx, 2
    cmp     rcx, 2
    jge     .loop2

.remainder_1:
    test    rcx, rcx
    jz      .done
    # rcx == 1, scalar popcount using the same 16-byte table
    mov     r10, [r8]                 # load the 64-bit value
    xor     r11, r11                  # count = 0
    mov     rcx, 8                    # 8 bytes
.scalar_loop:
    movzx   eax, byte ptr [r10]       # get low byte
    movzx   edi, al
    and     edi, 0xF
    movzx   esi, byte ptr [rip + nibble_popcount + rdi]
    add     r11, rsi
    shr     eax, 4
    movzx   edi, al
    and     edi, 0xF
    movzx   esi, byte ptr [rip + nibble_popcount + rdi]
    add     r11, rsi
    shr     r10, 8
    dec     rcx
    jnz     .scalar_loop
    mov     [r9], r11

.done:
    vzeroupper
    ret

.size popcount, .-popcount

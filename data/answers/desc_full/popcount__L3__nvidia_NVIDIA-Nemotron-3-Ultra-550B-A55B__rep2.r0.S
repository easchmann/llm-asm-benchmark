.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    mov %rdi, %rcx          # rcx = n
    shr $2, %rcx            # rcx = n/4 (number of vector iterations)
    test %rcx, %rcx
    jz .Lscalar

    # Load constants: nibble popcount table and 0x0F mask
    vmovdqa .Lnibble_table(%rip), %ymm4
    vmovdqa .Lmask_0F(%rip), %ymm5
    vpxor %ymm6, %ymm6, %ymm6      # zero register

.Lvector_loop:
    vmovdqu (%rsi), %ymm0          # load 4 x 64-bit elements (32 bytes)

    # Compute popcount for each byte using nibble lookup
    vpand %ymm5, %ymm0, %ymm1      # low nibbles
    vpshufb %ymm1, %ymm4, %ymm2    # popcount low nibble
    vpsrlw $4, %ymm0, %ymm1        # shift high nibbles to low
    vpand %ymm5, %ymm1, %ymm1      # high nibbles
    vpshufb %ymm1, %ymm4, %ymm3    # popcount high nibble
    vpaddb %ymm3, %ymm2, %ymm0     # byte popcounts (0..8)

    # Sum 8 bytes per 64-bit integer using PSADBW against zero
    vpsadbw %ymm6, %ymm0, %ymm1    # four 16-bit sums in low word of each 64-bit lane

    # Extract the four 16-bit results and store as 64-bit integers
    vpextrw $0,  %ymm1, %eax
    mov %rax, (%rdx)
    vpextrw $4,  %ymm1, %eax
    mov %rax, 8(%rdx)
    vpextrw $8,  %ymm1, %eax
    mov %rax, 16(%rdx)
    vpextrw $12, %ymm1, %eax
    mov %rax, 24(%rdx)

    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .Lvector_loop

.Lscalar:
    # Handle remaining 1-3 elements with scalar POPCNT
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .Ldone

.Lscalar_loop:
    mov (%rsi), %rax
    popcnt %rax, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size popcount, .-popcount

.section .rodata
.align 32
.Lnibble_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.align 32
.Lmask_0F:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

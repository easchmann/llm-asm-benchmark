.section .rodata
.align 32
nibble_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
mask_0F:
    .fill 32, 1, 0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    mov     %rdi, %rcx
    shr     $2, %rcx          # RCX = n / 4 (vector loop count)
    mov     %rdi, %r8
    and     $3, %r8           # R8  = n % 4 (scalar loop count)

    # Load constants (256-bit)
    vmovdqa nibble_table(%rip), %ymm4
    vmovdqa mask_0F(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6   # YMM6 = 0

    test    %rcx, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0       # load 4 x unsigned long (32 bytes)
    vmovdqu %ymm0, %ymm1        # copy for high nibble extraction
    vpand   %ymm5, %ymm0, %ymm0 # low nibbles (mask 0x0F)
    vpsrlw  $4, %ymm1, %ymm1    # shift each 16-bit word right by 4
    vpand   %ymm5, %ymm1, %ymm1 # high nibbles now in low nibble position
    vpshufb %ymm0, %ymm4, %ymm0 # lookup popcount of low nibbles (data, table, dest)
    vpshufb %ymm1, %ymm4, %ymm1 # lookup popcount of high nibbles
    vpaddb  %ymm1, %ymm0, %ymm0 # byte popcounts (0..8)
    vpsadbw %ymm6, %ymm0, %ymm0 # horizontal sum of 8 bytes per 64-bit lane -> 4 popcounts
    vmovdqu %ymm0, (%rdx)       # store 4 results
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    test    %r8, %r8
    jz      .Ldone
    mov     (%rsi), %r9
    popcnt  %r9, %r9
    mov     %r9, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size popcount, .-popcount

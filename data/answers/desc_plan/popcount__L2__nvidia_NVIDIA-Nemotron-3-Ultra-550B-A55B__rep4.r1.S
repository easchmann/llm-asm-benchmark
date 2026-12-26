.section .rodata
.align 16
nibble_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
mask_0F:
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    mov     %rdi, %rcx
    shr     $1, %rcx          # RCX = n / 2 (vector loop count, 2 elements per iter)
    mov     %rdi, %r8
    and     $1, %r8           # R8  = n % 2 (scalar loop count)

    # Load constants (128-bit)
    vmovdqa nibble_table(%rip), %xmm4
    vmovdqa mask_0F(%rip), %xmm5
    vpxor   %xmm6, %xmm6, %xmm6   # XMM6 = 0

    test    %rcx, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovdqu (%rsi), %xmm0       # load 2 x unsigned long (16 bytes)
    vmovdqu %xmm0, %xmm1        # copy for high nibble extraction
    vpand   %xmm5, %xmm0, %xmm0 # low nibbles (mask 0x0F)
    vpsrlw  $4, %xmm1, %xmm1    # shift each 16-bit word right by 4
    vpand   %xmm5, %xmm1, %xmm1 # high nibbles now in low nibble position
    vpshufb %xmm4, %xmm0, %xmm0 # lookup popcount of low nibbles
    vpshufb %xmm4, %xmm1, %xmm1 # lookup popcount of high nibbles
    vpaddb  %xmm1, %xmm0, %xmm0 # byte popcounts (0..8)
    vpsadbw %xmm6, %xmm0, %xmm0 # horizontal sum of 8 bytes per 64-bit lane -> 2 popcounts
    vmovdqu %xmm0, (%rdx)       # store 2 results
    add     $16, %rsi
    add     $16, %rdx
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

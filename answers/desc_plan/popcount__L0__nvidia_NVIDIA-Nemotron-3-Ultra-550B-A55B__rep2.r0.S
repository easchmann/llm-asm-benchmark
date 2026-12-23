.section .rodata
.align 32
mask_0F:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

mask_F0:
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0
    .byte 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0, 0xF0

popcnt_table:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

perm_control:
    .long 0, 2, 4, 6, 0, 0, 0, 0

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    mov     %rdi, %r8             # save original n in R8
    mov     %rdi, %rcx
    shr     $2, %rcx              # RCX = n / 4 (vector iterations)
    jz      .Lscalar_part         # skip vector loop if n < 4

    # Load constants (once)
    vmovdqu mask_0F(%rip), %ymm4
    vmovdqu mask_F0(%rip), %ymm5
    vmovdqu popcnt_table(%rip), %ymm3
    vmovdqu perm_control(%rip), %ymm7
    vpxor   %ymm6, %ymm6, %ymm6   # zero register

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 x uint64_t (32 bytes)
    vpand   %ymm4, %ymm0, %ymm1   # low nibbles
    vpand   %ymm5, %ymm0, %ymm2   # high nibbles
    vpsrlw  $4, %ymm2, %ymm2      # shift high nibbles to low
    vpshufb %ymm3, %ymm1, %ymm1   # lookup popcount low nibbles
    vpshufb %ymm3, %ymm2, %ymm2   # lookup popcount high nibbles
    vpaddb  %ymm2, %ymm1, %ymm1   # byte-wise popcounts (0-8)
    vpsadbw %ymm6, %ymm1, %ymm1   # horizontal sum per 8 bytes -> 16-bit at dword 0,2,4,6
    vpermd  %ymm7, %ymm1, %ymm1   # gather four 16-bit sums into dwords 0-3
    vpmovzxdq %xmm1, %ymm1        # zero-extend 4 x 32-bit to 4 x 64-bit
    vmovdqu %ymm1, (%rdx)         # store 4 results
    add     $32, %rsi             # advance input pointer
    add     $32, %rdx             # advance output pointer
    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_part:
    and     $3, %r8               # R8 = n % 4
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %rax          # load element
    xor     %rcx, %rcx            # c = 0
    test    %rax, %rax
    jz      .Lscalar_store

.Lscalar_pop_loop:
    inc     %rcx                  # c++
    mov     %rax, %r9
    dec     %r9                   # v-1
    and     %r9, %rax             # v &= v-1
    jnz     .Lscalar_pop_loop

.Lscalar_store:
    mov     %rcx, (%rdx)          # store count
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    ret

.size popcount, .-popcount

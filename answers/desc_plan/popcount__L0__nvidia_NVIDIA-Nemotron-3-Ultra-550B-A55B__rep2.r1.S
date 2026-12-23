.section .rodata
.align 32
mask_0F:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

popcnt_table:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

pack1_control:
    .byte 0x00, 0x01, 0x08, 0x09, 0x80, 0x80, 0x80, 0x80
    .byte 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80
    .byte 0x00, 0x01, 0x08, 0x09, 0x80, 0x80, 0x80, 0x80
    .byte 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80

pack2_control:
    .byte 0x00, 0x01, 0x02, 0x03, 0x08, 0x09, 0x0A, 0x0B
    .byte 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80
    .byte 0x00, 0x01, 0x02, 0x03, 0x08, 0x09, 0x0A, 0x0B
    .byte 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80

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
    vmovdqu mask_0F(%rip), %ymm3
    vmovdqu popcnt_table(%rip), %ymm4
    vmovdqu pack1_control(%rip), %ymm5
    vmovdqu pack2_control(%rip), %ymm6
    vpxor   %ymm7, %ymm7, %ymm7   # zero register

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 x uint64_t (32 bytes)
    vpand   %ymm3, %ymm0, %ymm1   # low nibbles
    vpsrlw  $4, %ymm0, %ymm2      # shift high nibbles to low
    vpand   %ymm3, %ymm2, %ymm2   # mask high nibbles
    vpshufb %ymm4, %ymm1, %ymm1   # lookup popcount low nibbles
    vpshufb %ymm4, %ymm2, %ymm2   # lookup popcount high nibbles
    vpaddb  %ymm2, %ymm1, %ymm1   # byte-wise popcounts (0-8)
    vpsadbw %ymm7, %ymm1, %ymm1   # horizontal sum per 8 bytes -> 16-bit at qword boundaries
    vpshufb %ymm5, %ymm1, %ymm1   # pack two 16-bit per lane into low 32 bits of lane's first qword
    vpermq  $0xD4, %ymm1, %ymm1   # gather qword0 and qword2 into qword0 and qword1
    vpshufb %ymm6, %ymm1, %ymm1   # pack two 32-bit in low lane into low 64 bits
    vpmovzxwq %xmm1, %ymm1        # zero-extend 4 x 16-bit to 4 x 64-bit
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

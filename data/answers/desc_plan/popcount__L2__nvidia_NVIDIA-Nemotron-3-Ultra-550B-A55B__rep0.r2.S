.section .rodata
.align 32
nibble_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
mask_0F:
    .fill 32, 1, 0x0F
zero:
    .fill 32, 1, 0
shuffle_mask:
    .byte 0,1,8,9, 0xFF,0xFF,0xFF,0xFF, 0xFF,0xFF,0xFF,0xFF, 0xFF,0xFF,0xFF,0xFF

.section .text
.globl popcount
.type popcount, @function
popcount:
    # Save callee-saved registers
    push    %r12
    push    %r13
    sub     $128, %rsp
    vmovdqu %ymm6, 0(%rsp)
    vmovdqu %ymm7, 32(%rsp)
    vmovdqu %ymm8, 64(%rsp)
    vmovdqu %ymm9, 96(%rsp)

    # Load constants (RIP-relative)
    vmovdqa nibble_table(%rip), %ymm6   # nibble popcount table (duplicated for 256-bit)
    vmovdqa mask_0F(%rip), %ymm7        # 0x0F mask
    vmovdqa zero(%rip), %ymm8           # all-zero
    vmovdqa shuffle_mask(%rip), %xmm9   # pack mask for 16-bit -> 64-bit expansion

    # Compute loop counts: RCX = n/4, R8 = n%4
    mov     %rdi, %rcx
    shr     $2, %rcx
    mov     %rdi, %r8
    and     $3, %r8

    # Main vector loop (4 elements per iteration)
    test    %rcx, %rcx
    jz      .Lscalar
.Lvector:
    vmovdqu (%rsi), %ymm4               # load 4 x uint64_t
    vpand   %ymm7, %ymm4, %ymm5         # low nibbles  = a_i & 0x0F
    vpsrlw  $4, %ymm4, %ymm4            # shift right 4 bits per word
    vpand   %ymm7, %ymm4, %ymm4         # high nibbles = (a_i >> 4) & 0x0F
    vpshufb %ymm6, %ymm5, %ymm5         # popcount low nibbles
    vpshufb %ymm6, %ymm4, %ymm4         # popcount high nibbles
    vpaddb  %ymm5, %ymm4, %ymm4         # byte-wise popcounts (0..8)
    vpsadbw %ymm8, %ymm4, %ymm4         # sum bytes per 64-bit lane -> four 16-bit counts

    # Convert four 16-bit counts (at lane offsets 0,64,128,192) to 64-bit integers
    vextracti128 $0, %ymm4, %xmm1       # low 128 bits  (count0, count1)
    vextracti128 $1, %ymm4, %xmm2       # high 128 bits (count2, count3)

    vpshufb %xmm9, %xmm1, %xmm1         # pack count0,count1 into low 32 bits
    vpshufb %xmm9, %xmm2, %xmm2         # pack count2,count3 into low 32 bits

    vpmovzxwq %xmm1, %ymm5              # expand to 4x64: count0, count1, 0, 0
    vpmovzxwq %xmm2, %ymm0              # expand to 4x64: count2, count3, 0, 0

    vinserti128 $1, %xmm0, %ymm5, %ymm5 # combine: [count0, count1, count2, count3]
    vmovdqu %ymm5, (%rdx)               # store 4 x int64_t

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector

# Scalar remainder loop (0-3 elements)
.Lscalar:
    test    %r8, %r8
    jz      .Ldone
    # Load SWAR constants into registers (r10,r11 caller-saved; r12,r13 callee-saved already saved)
    movabs  $0x5555555555555555, %r10
    movabs  $0x3333333333333333, %r11
    movabs  $0x0F0F0F0F0F0F0F0F, %r12
    movabs  $0x0101010101010101, %r13
.Lscalar_loop:
    mov     (%rsi), %rax                # load uint64_t
    # SWAR popcount (64-bit)
    mov     %rax, %r9
    shr     %r9
    and     %r10, %r9
    sub     %r9, %rax
    mov     %rax, %r9
    shr     $2, %r9
    and     %r11, %rax
    and     %r11, %r9
    add     %r9, %rax
    mov     %rax, %r9
    shr     $4, %r9
    add     %r9, %rax
    and     %r12, %rax
    imul    %r13, %rax
    shr     $56, %rax
    mov     %rax, (%rdx)                # store int64_t
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    # Restore callee-saved vector registers
    vmovdqu 0(%rsp), %ymm6
    vmovdqu 32(%rsp), %ymm7
    vmovdqu 64(%rsp), %ymm8
    vmovdqu 96(%rsp), %ymm9
    add     $128, %rsp
    pop     %r13
    pop     %r12
    ret

.size popcount, .-popcount

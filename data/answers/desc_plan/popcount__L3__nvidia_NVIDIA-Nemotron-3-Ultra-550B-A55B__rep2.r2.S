.section .rodata
.align 16
popcnt_table:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.align 16
shuffle_mask:
    .byte 0, 1, 8, 9, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1

.section .text
.globl popcount
.type popcount, @function

popcount:
    /* ------------------------------------------------------------
     * Set up constants used in the vector loop.
     * YMM1 = broadcasted 0x0F (nibble mask)
     * YMM2 = duplicated 16‑byte nibble popcount table
     * XMM7 = shuffle mask for packing horizontal sums
     * ------------------------------------------------------------ */
    mov     $0x0F, %eax
    vmovd   %eax, %xmm1
    vpbroadcastb %xmm1, %ymm1               # YMM1 = 0x0F...

    vmovdqa popcnt_table(%rip), %xmm2       # load 16‑byte table
    vinserti128 $1, %xmm2, %ymm2, %ymm2     # duplicate into high 128 bits

    vmovdqa shuffle_mask(%rip), %xmm7       # load shuffle mask into register

    /* ------------------------------------------------------------
     * Vector loop: process 4 elements per iteration (256 bits).
     * RCX = n / 4
     * ------------------------------------------------------------ */
    mov     %rdi, %rcx
    shr     $2, %rcx                        # RCX = n >> 2
    test    %rcx, %rcx
    jz      .Lscalar_remainder

.Lvector_loop:
    vmovdqu (%rsi), %ymm0                   # load 4×uint64_t

    # low nibbles
    vpand   %ymm1, %ymm0, %ymm3
    # high nibbles: shift each word right 4, then mask
    vpsrlw  $4, %ymm0, %ymm4
    vpand   %ymm1, %ymm4, %ymm4

    # lookup popcount for each nibble
    vpshufb %ymm2, %ymm3, %ymm3
    vpshufb %ymm2, %ymm4, %ymm4

    # add low + high nibble popcounts → byte popcounts (0..8)
    vpaddb  %ymm4, %ymm3, %ymm5

    # horizontal sum of 8 bytes per 64‑bit lane
    vxorpd  %ymm0, %ymm0, %ymm0             # zero
    vpsadbw %ymm0, %ymm5, %ymm5             # four 16‑bit sums in low 16 bits of each 64‑bit lane

    # Pack the four 16‑bit sums into low 64 bits of an XMM register
    vextracti128 $1, %ymm5, %xmm6           # high 128 bits (lanes 2,3) -> xmm6
    vpshufb %xmm7, %xmm5, %xmm5             # pack lanes 0,1 into low 32 bits of xmm5
    vpshufb %xmm7, %xmm6, %xmm6             # pack lanes 2,3 into low 32 bits of xmm6
    vpslldq $4, %xmm6, %xmm6                # shift lane2,3 sums to bits 32‑63
    vpor    %xmm6, %xmm5, %xmm5             # combine: xmm5 low 64 bits = sum0,sum1,sum2,sum3

    # zero‑extend 4 words to 4 qwords
    vpmovzxwq %xmm5, %ymm5

    vmovdqu %ymm5, (%rdx)                   # store 4×int64_t counts

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

/* ------------------------------------------------------------
 * Scalar remainder loop: handle n % 4 elements (0..3).
 * ------------------------------------------------------------ */
.Lscalar_remainder:
    mov     %rdi, %r8
    and     $3, %r8                         # R8 = n & 3
    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %rax
    popcnt  %rax, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    ret

.size popcount, .-popcount

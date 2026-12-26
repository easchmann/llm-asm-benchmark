/* popcount: counts[i] = popcount(a[i]) for 0 <= i < n
 * void popcount(long n, const unsigned long *a, long *counts)
 * System V: rdi = n, rsi = a, rdx = counts
 */

    .section .rodata
    .balign 32
.Llut:                              # nibble popcount table, duplicated per 128-bit lane
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask0f:
    .rept 32
    .byte 0x0f
    .endr

    .text
    .globl popcount
    .type popcount, @function
popcount:
    /* ---- AVX2 vector loop: 4 elements per iteration ---- */
    xor     %ecx, %ecx                  # i = 0
    mov     %rdi, %r8
    and     $-4, %r8                    # r8 = n rounded down to multiple of 4
    vmovdqa .Llut(%rip), %ymm4          # LUT
    vmovdqa .Lmask0f(%rip), %ymm5       # low-nibble mask
    vpxor   %xmm6, %xmm6, %xmm6         # zero for vpsadbw

.Lvec_loop:
    cmp     %r8, %rcx
    jae     .Lvec_done
    vmovdqu (%rsi,%rcx,8), %ymm0        # load 4 x u64
    vpsrlw  $4, %ymm0, %ymm1            # high nibbles shifted down
    vpand   %ymm5, %ymm0, %ymm0         # low nibbles
    vpand   %ymm5, %ymm1, %ymm1         # high nibbles
    vpshufb %ymm0, %ymm4, %ymm0         # per-byte popcount of low nibbles
    vpshufb %ymm1, %ymm4, %ymm1         # per-byte popcount of high nibbles
    vpaddb  %ymm1, %ymm0, %ymm0         # per-byte popcount (0..8)
    vpsadbw %ymm6, %ymm0, %ymm0         # sum bytes into each 64-bit lane
    vmovdqu %ymm0, (%rdx,%rcx,8)        # store 4 x long
    add     $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    vzeroupper

    /* ---- scalar SWAR tail for remaining 0..3 elements ---- */
    movabs  $0x5555555555555555, %r9    # m1
    movabs  $0x3333333333333333, %r10   # m2
    movabs  $0x0f0f0f0f0f0f0f0f, %r11   # m4

.Ltail_loop:
    cmp     %rdi, %rcx
    jae     .Ltail_done
    mov     (%rsi,%rcx,8), %rax         # x
    mov     %rax, %r8
    shr     $1, %r8
    and     %r9, %r8
    sub     %r8, %rax                   # x -= (x >> 1) & m1
    mov     %rax, %r8
    and     %r10, %rax
    shr     $2, %r8
    and     %r10, %r8
    add     %r8, %rax                   # x = (x & m2) + ((x >> 2) & m2)
    mov     %rax, %r8
    shr     $4, %r8
    add     %r8, %rax
    and     %r11, %rax                  # bytes hold counts 0..8
    mov     %rax, %r8
    shr     $8, %r8
    add     %r8, %rax
    mov     %rax, %r8
    shr     $16, %r8
    add     %r8, %rax
    mov     %rax, %r8
    shr     $32, %r8
    add     %r8, %rax
    and     $0xff, %rax                 # total count, 0..64
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Ltail_loop

.Ltail_done:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

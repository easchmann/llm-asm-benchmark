/* popcount.S
 * void popcount(long n, const unsigned long *a, long *counts);
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 * GNU as, AT&T syntax, x86-64 SysV. Uses AVX2 (no AVX-512, no POPCNT).
 */

    .section .rodata
    .p2align 5
.Lpc_lut:                       /* popcount of each nibble, duplicated per 128-bit lane */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnib_mask:                     /* 0x0f in every byte */
    .rept 32
    .byte 0x0f
    .endr

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    /* rdi = n, rsi = a, rdx = counts */
    test    %rdi, %rdi
    jle     .Ldone

    vmovdqa .Lpc_lut(%rip), %ymm8      /* ymm8  = nibble popcount table */
    vmovdqa .Lnib_mask(%rip), %ymm9    /* ymm9  = 0x0f mask */
    vpxor   %xmm10, %xmm10, %xmm10     /* ymm10 = zero (for vpsadbw) */

    xor     %ecx, %ecx                 /* rcx = i */
    mov     %rdi, %rax
    and     $-4, %rax                  /* rax = n rounded down to multiple of 4 */

    /* ---- main loop: 4 elements per iteration ---- */
.Lvec:
    cmp     %rax, %rcx
    jge     .Ltail_check
    vmovdqu (%rsi,%rcx,8), %ymm0       /* load a[i..i+3] (unaligned ok) */
    vpsrlw  $4, %ymm0, %ymm1           /* shift high nibbles down */
    vpand   %ymm9, %ymm0, %ymm0        /* low nibbles */
    vpand   %ymm9, %ymm1, %ymm1        /* high nibbles */
    vpshufb %ymm0, %ymm8, %ymm0        /* per-byte popcount of low nibbles */
    vpshufb %ymm1, %ymm8, %ymm1        /* per-byte popcount of high nibbles */
    vpaddb  %ymm1, %ymm0, %ymm0        /* per-byte popcount of each byte */
    vpsadbw %ymm10, %ymm0, %ymm0       /* sum bytes per 64-bit lane */
    vmovdqu %ymm0, (%rdx,%rcx,8)       /* store counts[i..i+3] */
    add     $4, %rcx
    jmp     .Lvec

    /* ---- tail: 0..3 remaining elements, one at a time ---- */
.Ltail_check:
    cmp     %rdi, %rcx
    jge     .Ldone_vec
.Ltail:
    vmovq   (%rsi,%rcx,8), %xmm0       /* load one element, upper bits zeroed */
    vpsrlw  $4, %xmm0, %xmm1
    vpand   %xmm9, %xmm0, %xmm0
    vpand   %xmm9, %xmm1, %xmm1
    vpshufb %xmm0, %xmm8, %xmm0
    vpshufb %xmm1, %xmm8, %xmm1
    vpaddb  %xmm1, %xmm0, %xmm0
    vpsadbw %xmm10, %xmm0, %xmm0
    vmovq   %xmm0, (%rdx,%rcx,8)       /* store one result */
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Ltail

.Ldone_vec:
    vzeroupper
.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits

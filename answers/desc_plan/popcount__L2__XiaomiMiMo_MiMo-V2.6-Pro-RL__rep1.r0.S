/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * x86-64, GNU as (AT&T syntax), System V calling convention.
 * Uses SSE2 (pshufb/psadbw) and AVX2 (256-bit versions); no AVX-512.
 *
 * Register map (all caller-saved, no prologue/epilogue needed):
 *   rdi = n (then r = n & 3)
 *   rsi = load pointer  (a, advancing)
 *   rdx = store pointer (counts, advancing)      -- never clobbered
 *   rax = q = n >>> 2 (loop counter), later scratch
 *   ymm4 = nibble popcount LUT in both 128-bit lanes
 *   ymm5 = 0x0f" byte mask in both lanes
 *   ymm6 = zero (second operand of vpsadbw)
 */

        .file   "popcount.S"

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        movq    %rdi, %rax
        shrq    $2, %rax                  /* q = n >>> 2       */
        andq    $3, %rdi                  /* r = n & 3         */

        /* build constants (done once) */
        vmovdqa .Llut(%rip), %ymm4        /* LUT in both 128-bit lanes */
        vmovdqa .Lm0f(%rip), %ymm5        /* 0x0f per byte             */
        vpxor   %ymm6, %ymm6, %ymm6       /* zero                      */

        testq   %rax, %rax
        jz      .Ltail128

        .p2align 4
.Lloop256:                              /* 4 elements (32 bytes) per iteration */
        vmovdqu (%rsi), %ymm0
        vpsrlw  $4, %ymm0, %ymm1          /* high nibbles end up in bits 0..3 */
        vpand   %ymm5, %ymm1, %ymm1       /* high nibble of every byte       */
        vpand   %ymm5, %ymm0, %ymm0       /* low  nibble of every byte       */
        vpshufb %ymm0, %ymm4, %ymm2       /* popcount of low nibbles         */
        vpshufb %ymm1, %ymm4, %ymm3       /* popcount of high nibbles        */
        vpaddb  %ymm3, %ymm2, %ymm2       /* popcount of every byte, 0..8    */
        vpsadbw %ymm6, %ymm2, %ymm2       /* sum each 8 bytes -> 64-bit lane */
        vmovdqu %ymm2, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jnz     .Lloop256

.Ltail128:                              /* 2 elements (16 bytes) */
        testb   $2, %dil
        jz      .Ltail64
        vmovdqu (%rsi), %xmm0
        vpsrlw  $4, %xmm0, %xmm1
        vpand   %xmm5, %xmm1, %xmm1
        vpand   %xmm5, %xmm0, %xmm0
        vpshufb %xmm0, %xmm4, %xmm2
        vpshufb %xmm1, %xmm4, %xmm3
        vpaddb  %xmm3, %xmm2, %xmm2
        vpsadbw %xmm6, %xmm2, %xmm2
        vmovdqu %xmm2, (%rdx)
        addq    $16, %rsi
        addq    $16, %rdx

.Ltail64:                               /* 1 element (8 bytes) */
        testb   $1, %dil
        jz      .Ldone
        movq    (%rsi), %rax              /* exactly 8 bytes read */
        vmovq   %rax, %xmm0               /* upper 96 bits zeroed */
        vpsrlw  $4, %xmm0, %xmm1
        vpand   %xmm5, %xmm1, %xmm1
        vpand   %xmm5, %xmm0, %xmm0
        vpshufb %xmm0, %xmm4, %xmm2
        vpshufb %xmm1, %xmm4, %xmm3
        vpaddb  %xmm3, %xmm2, %xmm2
        vpsadbw %xmm6, %xmm2, %xmm2       /* lane 0 = popcount, lane 1 = 0 */
        vmovq   %xmm2, (%rdx)             /* exactly 8 bytes written */

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .balign 32
.Llut:                                  /* popcount of nibble 0..15, twice (each lane) */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lm0f:                                  /* 0x0f in every byte */
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
        .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

        .section .note.GNU-stack,"",@progbits

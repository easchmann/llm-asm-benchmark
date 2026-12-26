/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i]), for 0 <= i < n.
 *
 * System V x86-64 ABI:  %rdi = n,  %rsi = a,  %rdx = counts
 *
 * Strategy (AVX/AVX2 only, no AVX-512, no calls):
 *   For 4 elements (32 bytes) at a time:
 *     - split every byte into its two nibbles,
 *     - map each nibble to its popcount with an in-register vpshufb table,
 *     - add the two per-byte results (each byte then holds 0..8),
 *     - vpsadbw horizontally sums the 8 bytes of every 64-bit lane,
 *       giving the element's popcount as a full 64-bit value.
 *   The last 1..3 elements use the identical trick in 128-bit form.
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 5
popcount:
        /* %ymm6 = 0x0f in every byte (nibble mask) */
        movabs  $0x0f0f0f0f0f0f0f0f, %rax
        vmovq   %rax, %xmm0
        vpbroadcastq %xmm0, %ymm6

        /* %ymm5 = popcount of nibbles 0..15, replicated in both 128-bit lanes:
           bytes 0..7  = 0,1,1,2,1,2,2,3
           bytes 8..15 = 1,2,2,3,2,3,3,4                                  */
        movabs  $0x0302020102010100, %rax
        movabs  $0x0403030203020201, %rcx
        vmovq   %rax, %xmm1
        vpinsrq $1, %rcx, %xmm1, %xmm1
        vpxor   %ymm5, %ymm5, %ymm5
        vinserti128 $0, %xmm1, %ymm5, %ymm5
        vinserti128 $1, %xmm1, %ymm5, %ymm5

        /* %ymm4 = 0, used as subtrahend so vpsadbw sums unsigned bytes */
        vpxor   %ymm4, %ymm4, %ymm4

        /* ---------- vector loop: 4 elements (32 bytes) per iter ------- */
        cmp     $4, %rdi
        jb      .Ltail
.Lloop4:
        vmovdqu (%rsi), %ymm0              /* load 4 elements                    */
        vpand   %ymm6, %ymm0, %ymm1        /* low nibbles of each byte           */
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm6, %ymm2, %ymm2        /* high nibbles of each byte          */
        vpshufb %ymm1, %ymm5, %ymm1        /* byte -> popcount via nibble table  */
        vpshufb %ymm2, %ymm5, %ymm2
        vpaddb  %ymm2, %ymm1, %ymm1        /* each byte now holds 0..8           */
        vpsadbw %ymm4, %ymm1, %ymm0        /* horizontal byte sum per 64-bit lane*/
        vmovdqu %ymm0, (%rdx)              /* store 4 counts                     */
        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        cmp     $4, %rdi
        jae     .Lloop4

        /* ---------- tail: 0..3 elements, one 64-bit lane at a time ---- */
.Ltail:
        test    %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        mov     (%rsi), %rax               /* load one element                   */
        vmovq   %rax, %xmm0
        vpand   %xmm6, %xmm0, %xmm1        /* low nibbles                        */
        vpsrlw  $4, %xmm0, %xmm2
        vpand   %xmm6, %xmm2, %xmm2        /* high nibbles                       */
        vpshufb %xmm1, %xmm5, %xmm1        /* nibble -> popcount                 */
        vpshufb %xmm2, %xmm5, %xmm2
        vpaddb  %xmm2, %xmm1, %xmm1        /* each byte holds 0..8               */
        vpsadbw %xmm4, %xmm1, %xmm0        /* sum the 8 bytes of qword lane 0    */
        vmovq   %xmm0, %rax
        mov     %rax, (%rdx)               /* store one count                    */
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Ltail_loop
.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits

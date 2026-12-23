/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 (Linux):  rdi = n, rsi = a, rdx = out
 *
 * out[i] = a[0] + ... + a[i]  (inclusive running sum, 64-bit wraparound)
 *
 * Strategy (AVX2): 4 elements per iteration.  Within one ymm register the
 * inclusive scan is done with two shift-and-add steps; the shifted-in
 * qword lanes are blanked to zero with vpblendd so they act as zeros.
 * The carry (running sum of all previous elements, held broadcast in
 * ymm5) is added to every lane of each finished chunk, and the last lane
 * becomes the new carry.  The remaining 0..3 elements are done scalar.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        vpxor   %ymm4, %ymm4, %ymm4          /* ymm4 = zero (blend source) */
        vpxor   %ymm5, %ymm5, %ymm5          /* ymm5 = carry broadcast = 0 */

        mov     %rdi, %r8                    /* r8 = elements remaining    */
        cmp     $4, %r8
        jb      .Lscalar

        /* ---------- main loop: 4 elements per iteration ---------- */
.Lvec_loop:
        vmovdqu (%rsi), %ymm0                /* v = [v0, v1, v2, v3]       */

        vpermq  $0x93, %ymm0, %ymm1          /* [v3, v0, v1, v2]           */
        vpblendd $0xFC, %ymm1, %ymm4, %ymm1  /* [0,  v0, v1, v2]           */
        vpaddq  %ymm1, %ymm0, %ymm0          /* [v0, v0+v1, v1+v2, v2+v3]  */

        vpermq  $0x40, %ymm0, %ymm1          /* [y0, y0, y0, y1]           */
        vpblendd $0xF0, %ymm1, %ymm4, %ymm1  /* [0,  0,  y0, y1]           */
        vpaddq  %ymm1, %ymm0, %ymm0          /* full inclusive scan        */

        vpaddq  %ymm5, %ymm0, %ymm0          /* add carry from previous    */

        vmovdqu %ymm0, (%rdx)                /* store the 4 results        */

        vpermq  $0xFF, %ymm0, %ymm1          /* broadcast lane 3           */
        vmovdqa %ymm1, %ymm5                 /* new carry                  */

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %r8
        cmp     $4, %r8
        jae     .Lvec_loop

        /* ---------- scalar remainder: 0..3 elements ---------- */
.Lscalar:
        vmovq   %xmm5, %r9                   /* r9 = scalar carry          */
        test    %r8, %r8
        je      .Ldone
.Lscalar_loop:
        add     (%rsi), %r9
        mov     %r9, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %r8
        jne     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits

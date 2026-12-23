/* ------------------------------------------------------------------
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * System V AMD64:  n -> %rdi,  a -> %rsi,  out -> %rdx
 *
 * AVX2 implementation:
 *   - one ymm register holds 4 long; its inclusive scan is computed with
 *     two element-shifts (vpermq + zeroing low lanes) and two vpaddq;
 *   - the running carry is kept broadcast over a whole ymm (%ymm8);
 *   - the main loop scans 16 longs (4 ymm) at a time, keeping the carry
 *     chain wide so that it is not one long-latency serial chain;
 *   - remaining 4-13 elements go through a 4-wide loop, the last 0..3
 *     elements are finished with scalar code.
 * ------------------------------------------------------------------ */

        .text
        .p2align 5
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rsi, %r9              /* read  cursor  (a)   */
        movq    %rdx, %r10             /* write cursor  (out) */
        movq    %rdi, %r11             /* elements remaining   */

        vpxor   %ymm8, %ymm8, %ymm8    /* carry broadcast = 0  */
        vmovdqu .Lmask1(%rip), %ymm14  /* 0, -1, -1, -1        */
        vmovdqu .Lmask2(%rip), %ymm15  /* 0,  0, -1, -1        */

        cmpq    $16, %r11
        jb      .L4

        .p2align 5
.L16:
        vmovdqu (%r9),      %ymm0
        vmovdqu 32(%r9),    %ymm1
        vmovdqu 64(%r9),    %ymm2
        vmovdqu 96(%r9),    %ymm3

        /* ---- inclusive scan inside each ymm (4 lanes) ---- */

        /* block 0 */
        vpermq  $0x93, %ymm0, %ymm12      /* [x3, x0, x1, x2]          */
        vpand   %ymm14, %ymm12, %ymm12    /* drop lane 0 -> shift by 1 */
        vpaddq  %ymm12, %ymm0, %ymm0
        vpermq  $0x4E, %ymm0, %ymm12      /* [s2,s3,s0,s1]             */
        vpand   %ymm15, %ymm12, %ymm12    /* drop low 2 lanes          */
        vpaddq  %ymm12, %ymm0, %ymm0      /* block 0 prefix sums       */

        /* block 1 */
        vpermq  $0x93, %ymm1, %ymm12
        vpand   %ymm14, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm1, %ymm1
        vpermq  $0x4E, %ymm1, %ymm12
        vpand   %ymm15, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm1, %ymm1

        /* block 2 */
        vpermq  $0x93, %ymm2, %ymm12
        vpand   %ymm14, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm2, %ymm2
        vpermq  $0x4E, %ymm2, %ymm12
        vpand   %ymm15, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm2, %ymm2

        /* block 3 */
        vpermq  $0x93, %ymm3, %ymm12
        vpand   %ymm14, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm3, %ymm3
        vpermq  $0x4E, %ymm3, %ymm12
        vpand   %ymm15, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm3, %ymm3

        /* block totals = last lane of every block, broadcast */
        vpermq  $0xFF, %ymm0, %ymm4       /* T0 */
        vpermq  $0xFF, %ymm1, %ymm5       /* T1 */
        vpermq  $0xFF, %ymm2, %ymm6       /* T2 */
        vpermq  $0xFF, %ymm3, %ymm7       /* T3 */

        /* out = block prefix + (carry + previous block totals) */
        vpaddq  %ymm8, %ymm0, %ymm0
        vmovdqu %ymm0, (%r10)

        vpaddq  %ymm4, %ymm8, %ymm4       /* P1 = carry + T0 */
        vpaddq  %ymm4, %ymm1, %ymm1
        vmovdqu %ymm1, 32(%r10)

        vpaddq  %ymm5, %ymm4, %ymm5       /* P2 = P1 + T1    */
        vpaddq  %ymm5, %ymm2, %ymm2
        vmovdqu %ymm2, 64(%r10)

        vpaddq  %ymm6, %ymm5, %ymm6       /* P3 = P2 + T2    */
        vpaddq  %ymm6, %ymm3, %ymm3
        vmovdqu %ymm3, 96(%r10)

        vpaddq  %ymm7, %ymm6, %ymm8       /* new carry = P3 + T3 */

        addq    $128, %r9
        addq    $128, %r10
        subq    $16, %r11
        cmpq    $16, %r11
        jae     .L16

        .p2align 5
.L4:
        cmpq    $4, %r11
        jb      .Lscalar

        vmovdqu (%r9), %ymm0
        vpermq  $0x93, %ymm0, %ymm12
        vpand   %ymm14, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm0, %ymm0
        vpermq  $0x4E, %ymm0, %ymm12
        vpand   %ymm15, %ymm12, %ymm12
        vpaddq  %ymm12, %ymm0, %ymm0

        vpaddq  %ymm8, %ymm0, %ymm12      /* out block = p + carry */
        vmovdqu %ymm12, (%r10)

        vpermq  $0xFF, %ymm0, %ymm12      /* block total, broadcast */
        vpaddq  %ymm12, %ymm8, %ymm8      /* carry += total         */

        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r11
        jmp     .L4

        .p2align 5
.Lscalar:
        vmovq   %xmm8, %rax               /* carry -> GPR */
.Lsloop:
        testq   %r11, %r11
        jz      .Ldone
        addq    (%r9), %rax
        movq    %rax, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        decq    %r11
        jmp     .Lsloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .p2align 5
.Lmask1:
        .quad   0, -1, -1, -1
.Lmask2:
        .quad   0,  0, -1, -1

        .section .note.GNU-stack,"",@progbits

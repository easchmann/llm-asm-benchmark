/* prefix_sum(long n, const long *a, long *out) — AVX2, System V AMD64, GNU as, AT&T syntax */

    .text
    .globl prefix_sum
    .p2align 4

/* Register use:
   rdi = n, rsi = a, rdx = out
   r8  = number of full 8-element blocks (n / 8)
   r9  = tail element count (n % 8)
   r10 = scalar running sum for the tail
   ymm0 = carry vector (running total, broadcast)
   ymm1 = low 4 elements of current block
   ymm2 = high 4 elements of current block
   ymm3 = scratch / permutation temp
   ymm4/ymm5 = copies of the raw low/high blocks (needed to fix lane 0,
               since the shift-add trick wraps garbage into lane 0) */

prefix_sum:
    movq    %rdi, %r9
    andq    $7, %r9                 /* tail count = n & 7 */
    movq    %rdi, %r8
    shrq    $3, %r8                 /* full-block count = n >> 3 */

    /* carry vector = broadcast(0) */
    xorl    %eax, %eax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0

    testq   %r8, %r8
    je      .Ltail

.Lloop_blocks:
    vmovdqu (%rsi), %ymm1          /* a[i..i+3]  */
    vmovdqu 32(%rsi), %ymm2        /* a[i+4..i+7] */

    /* ---- scan the low 4 elements in-register ----
       Hillis & Steele style: shift-down-by-1 then by-2.  Lane 0 of the
       first shifted vector wraps around, so it contributes 2*a0; keep a
       pristine copy and blend the correct a0 back in at the end.
       Lanes 2,3 of the second shift-add are already fully scanned. */
    vmovdqa %ymm1, %ymm4           /* copy of {a0,a1,a2,a3} */
    vpermq  $0x90, %ymm1, %ymm3    /* {a0,a0,a1,a2} */
    vpaddq  %ymm3, %ymm1, %ymm1    /* {2a0, a0+a1, a1+a2, a2+a3} */
    vpermq  $0x40, %ymm1, %ymm3    /* {p0,p0,p0,p1} of the above */
    vpaddq  %ymm3, %ymm1, %ymm3    /* lanes 2,3 now: s2, s3 (fully scanned) */
    vpblendd $0xF0, %ymm3, %ymm1, %ymm1
                                   /* {2a0, s1, s2, s3} */
    vpblendd $0x03, %ymm4, %ymm1, %ymm1
                                   /* {a0, s1, s2, s3}  <- lane 0 fixed */

    /* ---- scan the high 4 elements the same way ---- */
    vmovdqa %ymm2, %ymm5           /* copy of {a4,a5,a6,a7} */
    vpermq  $0x90, %ymm2, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm2
    vpermq  $0x40, %ymm2, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm2
    vpblendd $0x03, %ymm5, %ymm2, %ymm2
                                   /* {a4, s5, s6, s7} (block-relative) */

    /* ---- join: add s3 (= low[3], broadcast) to all high elements ---- */
    vpermq  $0xFF, %ymm1, %ymm3    /* broadcast block[3] */
    vpaddq  %ymm3, %ymm2, %ymm2    /* high block fully scanned */

    /* ---- add the incoming carry to both halves ---- */
    vpaddq  %ymm0, %ymm1, %ymm1
    vpaddq  %ymm0, %ymm2, %ymm2

    vmovdqu %ymm1, (%rdx)
    vmovdqu %ymm2, 32(%rdx)

    /* new carry = final element of the high half (already incl. carry);
       broadcast so lane 0 holds the value for scalar extraction later */
    vpermq  $0xFF, %ymm2, %ymm0

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $1, %r8
    jne     .Lloop_blocks

.Ltail:
    /* ymm0 is a broadcast of the running total; grab lane 0 */
    vmovq   %xmm0, %r10

    testq   %r9, %r9
    je      .Ldone
.Ltail_loop:
    addq    (%rsi), %r10
    movq    %r10, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r9
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

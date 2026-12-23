/* prefix_sum(long n, const long *a, long *out) — AVX2, System V AMD64, GNU as, AT&T syntax */

    .text
    .globl prefix_sum
    .p2align 4

/* Register use:
   rdi = n, rsi = a, rdx = out
   r8  = number of full 8-element blocks (n / 8)
   r9  = tail element count (n % 8)
   r10 = scalar running sum for the tail
   ymm0 = carry vector (running total broadcast)
   ymm1/ymm2 = low/high halves of the current 8-element block
   ymm3 = scratch */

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
       shift-down-by-1 then by-2 (Hillis & Steele over the 4 qwords);
       lanes 0,1 of the shifted result wrap around, so blend them from
       the intermediate value. */
    vpermq  $0x90, %ymm1, %ymm3    /* {v0,v0,v1,v2} */
    vpaddq  %ymm3, %ymm1, %ymm1    /* {s0, s0+s1, s1+s2, s2+s3} */
    vpermq  $0x40, %ymm1, %ymm3    /* {v0,v0,v0,v1} of the above */
    vpaddq  %ymm3, %ymm1, %ymm3    /* lanes 2,3 now fully scanned */
    vpblendd $0xF0, %ymm3, %ymm1, %ymm1
                                   /* {s0, s0+s1, s0+s1+s2, s0+..+s3} */

    /* ---- scan the high 4 elements the same way ---- */
    vpermq  $0x90, %ymm2, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm2
    vpermq  $0x40, %ymm2, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm2

    /* ---- join: add s3 (= low[3], broadcast) to all high elements ---- */
    vpermq  $0xFF, %ymm1, %ymm3    /* broadcast low[3] */
    vpaddq  %ymm3, %ymm2, %ymm2    /* high block fully prefix-scanned */

    /* ---- add the incoming carry to both halves ---- */
    vpaddq  %ymm0, %ymm1, %ymm1
    vpaddq  %ymm0, %ymm2, %ymm2

    vmovdqu %ymm1, (%rdx)
    vmovdqu %ymm2, 32(%rdx)

    /* new carry = final element of the high half (already incl. carry) */
    vpermq  $0xFF, %ymm2, %ymm0

    addq    $64, %rsi
    addq    $64, %rdx
    subq    $1, %r8
    jne     .Lloop_blocks

.Ltail:
    /* extract last partial prefix (scalar value of the carry vector) */
    vpermq  $0xFF, %ymm0, %ymm1
    vmovq   %xmm1, %r10
    /* if the vector loop never ran, ymm0 is broadcast(0) -> r10 = 0 */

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

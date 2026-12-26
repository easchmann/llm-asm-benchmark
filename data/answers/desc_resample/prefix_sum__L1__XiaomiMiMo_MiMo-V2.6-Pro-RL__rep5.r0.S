/* ---------------------------------------------------------------------------
 *  void prefix_sum(long n, const long *a, long *out)
 *
 *  System V AMD64 ABI:  rdi = n,   rsi = a,   rdx = out
 *
 *  out[i] = a[0] + a[1] + ... + a[i]        (wrapping 64-bit two's complement)
 *
 *  Strategy:
 *    * The bulk of the data is scanned with AVX2, 32 bytes (4 longs) at a time.
 *    * Inside one vector an inclusive scan is built with a two-phase
 *      shift-and-add (Hillis-Steele) pattern:
 *            x  = (v0, v1, v2, v3)
 *            p  = x + ( 0, v0, v1, v2)     = (v0, v0+v1, v1+v2, v2+v3)
 *            s  = p + ( 0,  0,  p0, p1 )   = (v0, v0+v1, v0+v1+v2, total)
 *    * The running sum between consecutive vectors is held in %rax, so the
 *      serial part of the algorithm costs only one integer add per 4 elements.
 *    * A scalar tail handles the remaining 0..7 elements.
 *  Requires SSE2/AVX2 (as permitted by the exercise); no other routine is
 *  called and no runtime help is needed.
 * ------------------------------------------------------------------------ */

/* SCAN_BLOCK off
 *   Scan the four longs at (rsi + off); write the prefix sums (offset by the
 *   running total in %rax) to (rdx + off) and then fold the block sum into
 *   %rax, i.e. on exit %rax holds the cumulative sum including this block.
 *   Clobbers ymm0..ymm3 (xmm2,xmm3).  %ymm8 must be all zeroes.
 */
.macro  SCAN_BLOCK off
    vmovdqu     \off(%rsi), %ymm0             /* ymm0 = (v0, v1, v2, v3)   */
    vpermq      $0x93, %ymm0, %ymm1           /* ymm1 = (v3, v0, v1, v2)   */
    vpblendd    $0x03, %ymm8, %ymm1, %ymm1    /* ymm1 = ( 0, v0, v1, v2)   */
    vpaddq      %ymm1, %ymm0, %ymm1           /* (v0, v0+v1, v1+v2, v2+v3) */
    vpermq      $0x4E, %ymm1, %ymm2           /* (v2+v3, ..., v0, v0+v1)   */
    vpblendd    $0x0F, %ymm8, %ymm2, %ymm2    /* ( 0, 0, v0, v0+v1)        */
    vpaddq      %ymm2, %ymm1, %ymm1           /* local inclusive scan      */
    vmovq       %rax, %xmm2                   /* running total -> xmm2     */
    vpbroadcastq %xmm2, %ymm2                 /* s in all four lanes       */
    vpaddq      %ymm2, %ymm1, %ymm1           /* prefix sums of this block */
    vmovdqu     %ymm1, \off(%rdx)             /* store out[]               */
    vpermq      $0xFF, %ymm1, %ymm3           /* broadcast the new total   */
    vmovq       %xmm3, %rax                   /* rax <- rax + block sum    */
.endm

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorl    %eax, %eax                /* s = 0                      */
    vpxor   %ymm8, %ymm8, %ymm8       /* zero vector (shift-in lanes)*/
    movq    %rdi, %rcx                /* rcx = elements left         */

    cmpq    $8, %rcx
    jb      .Lsmall

    /* ---- 8 elements per iteration (2 blocks of 4) ------------------- */
.Lloop8:
    SCAN_BLOCK 0
    SCAN_BLOCK 32
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     .Lloop8

    /* ---- 0..7 elements left: one more vector block if needed ------- */
.Lsmall:
    cmpq    $4, %rcx
    jb      .Ltail
    SCAN_BLOCK 0
    subq    $4, %rcx

    /* ---- scalar tail (0..3 elements) -------------------------------- */
.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone
.Ltail_loop:
    addq    (%rsi), %rax               /* s = s + a[i]   */
    movq    %rax, (%rdx)               /* out[i] = s     */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                         /* leave clean upper YMM state  */
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits

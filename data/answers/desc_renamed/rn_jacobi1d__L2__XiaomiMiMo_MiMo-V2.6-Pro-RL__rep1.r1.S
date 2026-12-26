/*
 * ============================================================
 *  void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 *  System V AMD64 ABI entry state:
 *      %rdi = w    (pointer, len doubles)
 *      %rsi = reps (long, at least 1)
 *      %rdx = u    (pointer, len doubles)
 *      %rcx = len  (long, at least 3)
 *
 *  For r = 0 .. reps-1:
 *      for i = 1 .. len-2: w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0
 *      for i = 1 .. len-2: u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0
 *
 *  Entries 0 and len-1 of both arrays are never written.
 *  The w sweep only reads u and only writes w, and the u sweep
 *  only reads w and only writes u, so there are no hazards inside
 *  one sweep and the two sweeps can be simply done back to back.
 *
 *  Implementation notes:
 *    - %ymm3 holds 3.0 in all four lanes.  Lane 0 of it is used as
 *      the divisor by the scalar tail code through %xmm3.
 *    - The interior region contains len-2 elements (at least one).
 *      It is processed four elements at a time from three
 *      overlapping unaligned 256-bit loads of the source array;
 *      whatever remains (0 to 3 elements) is handled one element
 *      at a time with scalar SSE code.
 *    - Each element is computed as ((a + b) + c) / 3.0, i.e. the
 *      same double precision expression and evaluation order as in
 *      the plain C description of the kernel.
 *    - Elements 0 and len-1 are read only, never stored to.
 * ============================================================
 */

        .text

/* ------------------------------------------------------------------
 *  sweep3  SRC DST
 *
 *  On entry:  %r8    = len - 2   (number of interior elements, >= 1)
 *             %ymm3 = 3.0 in every lane
 *  On exit:   DST[1 .. len-2] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3.0
 *             for each interior index i.
 *  Clobbers:  %r10, %r11, %ymm0..%ymm2 (and %xmm0)
 *
 *  %r10 counts already processed interior elements; the interior
 *  element with index i uses source slot i-1 at (%SRC,%r10,8).
 * ------------------------------------------------------------------ */
        .macro  sweep3  SRC, DST

        xorl    %r10d, %r10d            /* nothing processed yet  */
        movq    %r8, %r11
        andq    $-4, %r11               /* count rounded down to 4 */
        testq   %r11, %r11
        jz      2f

1:      /* ---- four interior elements at a time ---------------- */
        vmovupd  (\SRC, %r10, 8),    %ymm0   /* src[j .. j+3]     */
        vmovupd  8(\SRC, %r10, 8),   %ymm1   /* src[j+1 .. j+4]   */
        vmovupd  16(\SRC, %r10, 8),  %ymm2   /* src[j+2 .. j+5]   */

        vaddpd   %ymm1, %ymm0, %ymm0         /* (a + b)           */
        vaddpd   %ymm2, %ymm0, %ymm0         /* ((a + b) + c)     */
        vdivpd   %ymm3, %ymm0, %ymm0         /* ... / 3.0         */

        vmovupd  %ymm0, 8(\DST, %r10, 8)     /* dst[j+1 .. j+4]   */

        addq    $4, %r10
        cmpq    %r11, %r10
        jb      1b

2:      /* ---- scalar tail for the last 0..3 elements ---------- */
        cmpq    %r8, %r10
        jae     3f

4:      vmovsd   (\SRC, %r10, 8),    %xmm0   /* a = src[i-1]      */
        vaddsd   8(\SRC, %r10, 8),   %xmm0, %xmm0   /* plus src[i]     */
        vaddsd   16(\SRC, %r10, 8),  %xmm0, %xmm0   /* plus src[i+1]   */
        vdivsd   %xmm3, %xmm0, %xmm0               /* then divide by 3 */
        vmovsd   %xmm0, 8(\DST, %r10, 8)     /* dst[i]            */

        addq    $1, %r10
        cmpq    %r8, %r10
        jb      4b

3:
        .endm

/* ================================================================== */

        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        vbroadcastsd .LC3(%rip), %ymm3       /* ymm3 = 3.0 x 4 lanes */
        leaq    -2(%rcx), %r8                /* number of interior elems */

.Lreps:
        sweep3  %rdx, %rdi                   /* w[i] = average over u */
        sweep3  %rdi, %rdx                   /* u[i] = average over w */

        decq    %rsi
        jne     .Lreps

        vzeroupper
        ret
        .size   avg3_sweeps, .-avg3_sweeps

/* ------------------------------------------------------------------ */
        .section .rodata
        .align  8
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits

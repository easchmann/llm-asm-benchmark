/*
 * ============================================================
 *  void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 *  System V AMD64 ABI entry state:
 *      %rdi = w    (double *, len entries)
 *      %rsi = reps (long, >= 1)
 *      %rdx = u    (double *, len entries)
 *      %rcx = len  (long, >= 3)
 *
 *  For r = 0 .. reps-1:
 *      for i = 1 .. len-2: w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0
 *      for i = 1 .. len-2: u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0
 *
 *  The w-sweep only reads u and only writes w, the u-sweep only
 *  reads w and only writes u, so no intra-sweep hazards exist and
 *  the two sweeps can simply be done one after the other.
 *
 *  Implementation: 4 interior elements are processed at a time
 *  with AVX (256-bit) registers, using three unaligned gathers of
 *  three overlapping windows of the source array; the remaining
 *  0..3 elements are handled with SSE scalar code.  Elements 0 and
 *  len-1 are never written.  Only vaddp*/vdivp* are used (no FMA),
 *  so each element is computed exactly as ((a+b)+c)/3.0.
 * ============================================================
 */

        .text

/* ------------------------------------------------------------------
 *  SWEEP3  SRC DST
 *
 *  On entry:  %r8  = len-2  (number of interior elements, >= 1)
 *             %ymm3 = 3.0 broadcast over 4 lanes (lane 0 used for scalar)
 *  On exit:   DEST[1..len-2] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3
 *  Clobbers:  %r10, %r11, %ymm0-%ymm2, %xmm0
 * ------------------------------------------------------------------ */
        .macro  SWEEP3  SRC, DST

        xorl    %r10d, %r10d            /* j = 0   (interior index i = j+1) */
        movq    %r8, %r11
        andq    $-4, %r11               /* nvec = (len-2) & ~3 */
        testq   %r11, %r11
        jz      2f

1:      /* ---- 4-wide main loop: i = j+1 .. j+4 ------------------ */
        vmovupd  (\SRC, %r10, 8),    %ymm0   /* u[j .. j+3]      */
        vmovupd  8(\SRC, %r10, 8),   %ymm1   /* u[j+1 .. j+4]    */
        vmovupd  16(\SRC, %r10, 8),  %ymm2   /* u[j+2 .. j+5]    */

        vaddpd   %ymm1, %ymm0, %ymm0         /* (a + b)          */
        vaddpd   %ymm2, %ymm0, %ymm0         /* ((a + b) + c)    */
        vdivpd   %ymm3, %ymm0, %ymm0         /* ... / 3.0        */

        vmovupd  %ymm0, 8(\DST, %r10, 8)     /* write w[i..i+3]  */

        addq    $4, %r10
        cmpq    %r11, %r10
        jb      1b

2:      /* ---- scalar tail for the last 0..3 elements ----------- */
        cmpq    %r8, %r10
        jae     3f

4:      vmovsd   (\SRC, %r10, 8),   %xmm0    /* a = src[i-1]     */
        vaddsd   8(\SRC, %r10, 8),  %xmm0, %xmm0   /* + src[i]   */
        vaddsd   16(\SRC, %r10, 8), %xmm0, %xmm0   /* + src[i+1] */
        vdivsd   %xmm3, %xmm0, %xmm0              /* / 3.0      */
        vmovsd   %xmm0, 8(\DST, %r10, 8)     /* dst[i]           */

        addq    $1, %r10
        cmpq    %r8, %r10
        jb      4b
3:
        .endm

/* ================================================================== */

        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        vmovupd  .LC3(%rip), %ymm3          /* ymm3 = 3.0 x 4   */
        leaq    -2(%rcx), %r8              /* # interior elements */

.Lreps:
        SWEEP3  %rdx, %rdi                  /* w[i] = avg of u    */
        SWEEP3  %rdi, %rdx                  /* u[i] = avg of w    */

        subq    $1, %rsi
        jne     .Lreps

        vzeroupper
        ret
        .size   avg3_sweeps, .-avg3_sweeps

/* ------------------------------------------------------------------ */
        .section .rodata
        .align  32
.LC3:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits

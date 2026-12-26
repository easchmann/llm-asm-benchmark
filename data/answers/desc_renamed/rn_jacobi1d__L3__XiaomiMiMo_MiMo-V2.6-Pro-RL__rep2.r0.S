/* -------------------------------------------------------------------------
   void avg3_sweeps(double *w, long reps, double *u, long len);

   System V AMD64:  rdi = w, rsi = reps, rdx = u, rcx = len

   Repeat reps times:
       w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0    for i = 1 .. len-2
       u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0    for i = 1 .. len-2
   Elements 0 and len-1 are never touched.
   ------------------------------------------------------------------------- */

        .section        .rodata
        .align  8
.LC3:
        .double 3.0

        .text

/* -----------------------------------------------------------------------
   SWEEP3  dreg, sreg
       dreg[i] = (sreg[i-1] + sreg[i] + sreg[i+1]) / 3.0   (i = 1..len-2)
   %r11 = exclusive end of the vectorised part,
   %r9  = len-1 (exclusive end of the interior).
   clobbers: %r8, %ymm0-%ymm2, %xmm0
   ----------------------------------------------------------------------- */
        .macro  SWEEP3  dreg, sreg

        movq    $1, %r8                 /* first interior index             */

        /* ---- 4 points per iteration (4 doubles = 32 bytes) ------------- */
.Lv\@:
        cmpq    %r11, %r8
        jae     .Ls\@                   /* no complete vector block left    */
        vmovupd -8(\sreg, %r8, 8), %ymm0  /* sreg[i-1 .. i+2]              */
        vmovupd   (\sreg, %r8, 8), %ymm1  /* sreg[i   .. i+3]              */
        vmovupd  8(\sreg, %r8, 8), %ymm2  /* sreg[i+1 .. i+4]              */
        vaddpd  %ymm1, %ymm0, %ymm0       /* (a + b)                        */
        vaddpd  %ymm2, %ymm0, %ymm0       /* ((a + b) + c)                  */
        vdivpd  %ymm15, %ymm0, %ymm0      /* / 3.0                          */
        vmovupd %ymm0, (\dreg, %r8, 8)    /* dreg[i .. i+3]                 */
        addq    $4, %r8
        jmp     .Lv\@

        /* ---- at most 3 points are left over ---------------------------- */
.Ls\@:
        cmpq    %r9, %r8
        jae     .Le\@
        vmovsd  -8(\sreg, %r8, 8), %xmm0
        vaddsd    (\sreg, %r8, 8), %xmm0, %xmm0
        vaddsd  8(\sreg, %r8, 8), %xmm0, %xmm0
        vdivsd  .LC3(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (\dreg, %r8, 8)
        incq    %r8
        jmp     .Ls\@

.Le\@:
        .endm

        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
        .p2align 4,,15
avg3_sweeps:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* w                                */
        movq    %rsi, %r13              /* reps                             */
        movq    %rdx, %r14              /* u                                */
        movq    %rcx, %r12              /* len                              */

        /* loop bounds, computed once */
        movq    %r12, %r11
        subq    $2, %r11                /* len - 2  (number of interior pts) */
        movq    %r11, %r8
        andq    $-4, %r8                /* largest multiple of 4 <= len-2    */
        incq    %r8
        movq    %r8, %r11               /* nr. of points done with ymm       */
        leaq    -1(%r12), %r9           /* len - 1 (exclusive end)           */

        vbroadcastsd .LC3(%rip), %ymm15 /* 3.0, 3.0, 3.0, 3.0, ...           */

        .p2align 4
.Lreps:
        SWEEP3  %r15, %r14              /* w[i] = avg3(u)[i]                 */
        SWEEP3  %r14, %r15              /* u[i] = avg3(w)[i]                 */
        decq    %r13
        jne     .Lreps

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   avg3_sweeps, .-avg3_sweeps

        .section        .note.GNU-stack,"",@progbits

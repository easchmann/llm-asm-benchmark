/*
 * void avg3_sweeps(double *w, long reps, double *u, long len)
 *
 * System V ABI:
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Each rep performs:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0   for 1 <= i <= len-2
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0   for 1 <= i <= len-2
 *
 * Uses AVX (4 doubles per vector) with a scalar tail. All loads/stores
 * are unaligned-safe and never touch elements 0 or len-1 for writing.
 * Register use (all caller-saved, no stack frame needed):
 *   r8  = (len-2)*8          total interior bytes
 *   r9  = ((len-2) & ~3)*8   bytes handled by the 4-wide loop
 *   r11 = r8 - r9            scalar tail bytes (0/8/16/24)
 *   r10 = src cursor, rax = dst cursor, rcx = current end pointer
 *   ymm3/xmm3 = broadcast 3.0
 */

        .text
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function

/* one full sweep: dst[1..len-2] = avg(src), preserving (a+b)+c order */
.macro SWEEP SREG, DREG
        mov     \SREG, %r10             /* &src[i-1] (starts at src[0]) */
        lea     8(\DREG), %rax          /* &dst[i]   (starts at dst[1]) */
        lea     (%r10,%r9,1), %rcx      /* end of vector part */
        cmp     %rcx, %r10
        jae     .Lvecskip\@
.Lvecloop\@:
        vmovupd (%r10), %ymm0           /* src[i-1] */
        vmovupd 8(%r10), %ymm1          /* src[i]   */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 16(%r10), %ymm1         /* src[i+1] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0     /* divide by 3.0 */
        vmovupd %ymm0, (%rax)
        add     $32, %r10
        add     $32, %rax
        cmp     %rcx, %r10
        jb      .Lvecloop\@
.Lvecskip\@:
        lea     (%r10,%r11,1), %rcx     /* end of scalar tail */
        cmp     %rcx, %r10
        jae     .Ldone\@
.Ltail\@:
        vmovsd  (%r10), %xmm0
        vmovsd  8(%r10), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  16(%r10), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        add     $8, %r10
        add     $8, %rax
        cmp     %rcx, %r10
        jb      .Ltail\@
.Ldone\@:
.endm

avg3_sweeps:
        vbroadcastsd .LC3(%rip), %ymm3  /* 3.0 in all lanes */
        mov     %rcx, %r8
        sub     $2, %r8                 /* n = len - 2 (>= 1) */
        mov     %r8, %r9
        and     $-4, %r9                /* n rounded down to multiple of 4 */
        shl     $3, %r9                 /* vector-part bytes */
        shl     $3, %r8                 /* total interior bytes */
        mov     %r8, %r11
        sub     %r9, %r11               /* tail bytes */
.Lreps:
        SWEEP   %rdx, %rdi              /* w <- avg(u) */
        SWEEP   %rdi, %rdx              /* u <- avg(w) */
        sub     $1, %rsi
        jne     .Lreps
        vzeroupper
        ret
        .size   avg3_sweeps, .-avg3_sweeps

        .section .rodata.cst8,"aM",@progbits,8
        .align 8
.LC3:
        .quad   0x4008000000000000      /* 3.0 */

        .section .note.GNU-stack,"",@progbits

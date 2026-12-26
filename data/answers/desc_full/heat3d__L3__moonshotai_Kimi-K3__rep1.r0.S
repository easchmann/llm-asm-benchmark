/* heat3d: 3D heat equation stencil (7-point), tsteps timesteps.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Each timestep consists of two passes:
 *   pass 1: B = stencil(A)   (interior only)
 *   pass 2: A = stencil(B)   (interior only)
 *
 * stencil:  dst(i,j,k) = c + 0.125 * (d2x + d2y + d2z)
 *   d2x = xm - 2*c + xp,  d2y = ym - 2*c + yp,  d2z = zm - 2*c + zp
 *
 * Array layout: (i,j,k) at element (i*n + j)*n + k, last index fastest.
 * Vectorized with AVX along k (4 doubles per vector, unaligned loads),
 * scalar SSE remainder. Works for any n >= 3, tsteps >= 1.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12          /* r12 = src (starts at A)      */
    movq    %rcx, %r13          /* r13 = dst (starts at B)      */
    movq    %rsi, %r14          /* r14 = n                      */
    leaq    (%rdi,%rdi), %rbx   /* rbx = 2*tsteps passes left   */

    leaq    0(,%rsi,8), %rbp    /* rbp = R = n*8 (row bytes)    */
    movq    %rsi, %rax
    imulq   %rsi, %rax          /* n*n                          */
    leaq    0(,%rax,8), %r15    /* r15 = P = n*n*8 (plane bytes)*/

    leaq    -5(%r14), %r9       /* r9  = n-5: max vector k start*/
    leaq    -2(%r14), %r10      /* r10 = n-2: last interior idx */

    vbroadcastsd .LC0125(%rip), %ymm8   /* 0.125 in all lanes   */

/* ------------------------------------------------------------------ */
.Lpassloop:
    movq    $1, %rsi            /* i = 1                        */
.Liloop:
    cmpq    %r10, %rsi          /* while i <= n-2               */
    jg      .Lidone

    movq    %rsi, %rax
    imulq   %r15, %rax          /* i * P                        */
    leaq    (%rax,%rbp), %r11   /* r11 = i*P + 1*R: byte offset of (i,1,0) */

    movq    %r10, %rdi          /* j counter = n-2              */
.Ljloop:
    leaq    (%r12,%r11), %rax   /* rax = &src(i,j,0)            */
    leaq    (%r13,%r11), %rdx   /* rdx = &dst(i,j,0)            */
    movq    $1, %r8             /* k = 1                        */

    /* ---- vector loop: 4 k-values at a time ---- */
.Lvloop:
    cmpq    %r9, %r8            /* while k <= n-5               */
    jg      .Lvdone
    leaq    (%rax,%r8,8), %rcx  /* rcx = C = &src(i,j,k)        */
    vmovupd (%rcx), %ymm0       /* c                            */
    vmovupd -8(%rcx), %ymm1     /* zm                           */
    vmovupd 8(%rcx), %ymm2      /* zp                           */
    vmovupd (%rcx,%r15), %ymm3  /* xp (C+P)                     */
    subq    %r15, %rcx          /* C-P                          */
    vmovupd (%rcx), %ymm5       /* xm                           */
    addq    %r15, %rcx          /* C                            */
    vmovupd (%rcx,%rbp), %ymm4  /* yp (C+R)                     */
    subq    %rbp, %rcx          /* C-R                          */
    vmovupd (%rcx), %ymm6       /* ym                           */

    vaddpd  %ymm0, %ymm0, %ymm7 /* 2c                           */
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5 /* d2x = xm-2c+xp               */
    vsubpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6 /* d2y = ym-2c+yp               */
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1 /* d2z = zm-2c+zp               */
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm1, %ymm5, %ymm5 /* d2x+d2y+d2z                  */
    vmulpd  %ymm8, %ymm5, %ymm5 /* * 0.125                      */
    vaddpd  %ymm0, %ymm5, %ymm5 /* + c                          */
    vmovupd %ymm5, (%rdx,%r8,8) /* dst(i,j,k..k+3)              */
    addq    $4, %r8
    jmp     .Lvloop
.Lvdone:

    /* ---- scalar remainder loop ---- */
.Lsloop:
    cmpq    %r10, %r8           /* while k <= n-2               */
    jg      .Lsdone
    leaq    (%rax,%r8,8), %rcx
    vmovsd  (%rcx), %xmm0       /* c                            */
    vmovsd  -8(%rcx), %xmm1     /* zm                           */
    vmovsd  8(%rcx), %xmm2      /* zp                           */
    vmovsd  (%rcx,%r15), %xmm3  /* xp                           */
    subq    %r15, %rcx
    vmovsd  (%rcx), %xmm5       /* xm                           */
    addq    %r15, %rcx
    vmovsd  (%rcx,%rbp), %xmm4  /* yp                           */
    subq    %rbp, %rcx
    vmovsd  (%rcx), %xmm6       /* ym                           */

    vaddsd  %xmm0, %xmm0, %xmm7
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5 /* d2x                          */
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6 /* d2y                          */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1 /* d2z                          */
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r8,8)
    addq    $1, %r8
    jmp     .Lsloop
.Lsdone:

    addq    %rbp, %r11          /* advance to next j            */
    subq    $1, %rdi
    jnz     .Ljloop

    addq    $1, %rsi            /* advance to next i            */
    jmp     .Liloop
.Lidone:

    /* swap src and dst, then next pass */
    movq    %r12, %rax
    movq    %r13, %r12
    movq    %rax, %r13
    subq    $1, %rbx
    jnz     .Lpassloop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits

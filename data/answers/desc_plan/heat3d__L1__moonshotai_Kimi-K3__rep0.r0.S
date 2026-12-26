/*
 * heat3d: 3-D 7-point heat stencil.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Element (i,j,k) is at offset 8*((i*n+j)*n+k).  Each time step does two
 * Jacobi sweeps (A->B then B->A); boundary planes are never written.
 *
 * Register roles (after prologue):
 *   rdi    time-step countdown
 *   rdx    A base (read-only)        rcx  B base (read-only)
 *   r8     s1  = 8*n   (j stride)    rax  -s1
 *   r9     s2  = 8*n*n (i stride)    r11  -s2
 *   r10    m   = n-2 (interior extent, i/j trip counts)
 *   r14    q   = m/4                 r15  m % 4
 *   rbx    i countdown               rbp  j countdown
 *   r12    source cursor             r13  destination cursor
 *   rsi    k-section scratch counter
 *   ymm8 = [0.125]x4, ymm9 = [6.0]x4
 */
        .text

/* ---- vector stencil body: 4 consecutive k points -----------------------------
 * Loads the 7 neighbours around source cursor r12 and stores the update
 * at destination cursor r13.  Clobbers ymm0-ymm7, ymm10.                      */
        .macro  BODY
        vmovupd (%r12), %ymm0             /* center                  */
        vmovupd (%r12,%r9), %ymm1         /* i+1                     */
        vmovupd (%r12,%r11), %ymm2        /* i-1                     */
        vmovupd (%r12,%r8), %ymm3         /* j+1                     */
        vmovupd (%r12,%rax), %ymm4        /* j-1                     */
        vmovupd 8(%r12), %ymm5            /* k+1                     */
        vmovupd -8(%r12), %ymm6           /* k-1                     */
        vaddpd  %ymm6, %ymm5, %ymm7       /* sum of the 6 neighbors  */
        vaddpd  %ymm4, %ymm7, %ymm7
        vaddpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm2, %ymm7, %ymm7
        vaddpd  %ymm1, %ymm7, %ymm7
        vmulpd  %ymm9, %ymm0, %ymm10      /* 6*center                */
        vsubpd  %ymm10, %ymm7, %ymm7      /* neighbors - 6*center    */
        vmulpd  %ymm8, %ymm7, %ymm7       /* * 0.125                 */
        vaddpd  %ymm0, %ymm7, %ymm7       /* + center                */
        vmovupd %ymm7, (%r13)
        .endm

/* ---- scalar mirror of BODY (used when n-2 < 4); AVX encodings throughout ---- */
        .macro  SCALAR_BODY
        vmovsd  (%r12), %xmm0
        vmovsd  (%r12,%r9), %xmm1
        vmovsd  (%r12,%r11), %xmm2
        vmovsd  (%r12,%r8), %xmm3
        vmovsd  (%r12,%rax), %xmm4
        vmovsd  8(%r12), %xmm5
        vmovsd  -8(%r12), %xmm6
        vaddsd  %xmm6, %xmm5, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vaddsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm1, %xmm7, %xmm7
        vmulsd  .LC1(%rip), %xmm0, %xmm10 /* 6*center                */
        vsubsd  %xmm10, %xmm7, %xmm7
        vmulsd  .LC0(%rip), %xmm7, %xmm7  /* * 0.125                 */
        vaddsd  %xmm0, %xmm7, %xmm7       /* + center                */
        vmovsd  %xmm7, (%r13)
        .endm

/* ---- one full sweep over the interior: read \src, write \dst -----------------
 * Cursors start at (1,1,1).  Per (i,j) row the k section advances exactly
 * 8*m bytes, so the +16 row hop and +2*s1 plane hop reposition exactly.     */
        .macro  SWEEP src, dst
        lea     (%r8,%r9), %r12           /* s1+s2                    */
        lea     8(%\src,%r12), %r12       /* r12 = &src[1][1][1]      */
        lea     (%r8,%r9), %r13
        lea     8(%\dst,%r13), %r13       /* r13 = &dst[1][1][1]      */
        mov     %r10, %rbx                /* i = m                    */
.Li\@:
        mov     %r10, %rbp                /* j = m                    */
.Lj\@:
        mov     %r14, %rsi                /* q full vectors this row  */
        test    %rsi, %rsi
        je      .Lscalar\@                /* m < 4: scalar row        */
.Lvec\@:
        BODY
        add     $32, %r12
        add     $32, %r13
        dec     %rsi
        jne     .Lvec\@
        test    %r15, %r15                /* 1..3 leftover elements?  */
        je      .Lrowdone\@
        lea     -32(%r12,%r15,8), %r12    /* overlap tail: last vector*/
        lea     -32(%r13,%r15,8), %r13    /* ends exactly at k = m    */
        BODY
        add     $32, %r12
        add     $32, %r13
        jmp     .Lrowdone\@
.Lscalar\@:
        mov     %r10, %rsi                /* whole row, one k at a time*/
.Ls\@:
        SCALAR_BODY
        add     $8, %r12
        add     $8, %r13
        dec     %rsi
        jne     .Ls\@
.Lrowdone\@:                              /* cursor at (i,j,n-1)      */
        add     $16, %r12                 /* hop to (i,j+1,1)         */
        add     $16, %r13
        dec     %rbp
        jne     .Lj\@
        lea     (%r12,%r8,2), %r12        /* hop to (i+1,1,1)         */
        lea     (%r13,%r8,2), %r13
        dec     %rbx
        jne     .Li\@
        .endm

        .globl  heat3d
        .type   heat3d, @function
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* derived constants, computed once */
        lea     (,%rsi,8), %r8            /* r8  = s1 = 8*n           */
        mov     %rsi, %r9
        imul    %r9, %r9                  /* n*n                      */
        shl     $3, %r9                   /* r9  = s2 = 8*n*n         */
        lea     -2(%rsi), %r10            /* r10 = m = n-2            */
        mov     %r10, %r14
        shr     $2, %r14                  /* r14 = q = m>>2           */
        mov     %r10, %r15
        and     $3, %r15                  /* r15 = rem = m&3          */
        mov     %r8, %rax
        neg     %rax                      /* rax = -s1                */
        mov     %r9, %r11
        neg     %r11                      /* r11 = -s2                */
        vbroadcastsd .LC0(%rip), %ymm8    /* ymm8 = 0.125 x4          */
        vbroadcastsd .LC1(%rip), %ymm9    /* ymm9 = 6.0   x4          */

.Ltime:                                   /* tsteps >= 1: do/while    */
        SWEEP   rdx, rcx                  /* B <- f(A)                */
        SWEEP   rcx, rdx                  /* A <- f(B)                */
        dec     %rdi
        jne     .Ltime

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.LC0:
        .double 0.125
.LC1:
        .double 6.0

        .section .note.GNU-stack,"",@progbits

/* ni_faceflux - x86-64 SysV, AT&T syntax */

    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Scratch layout at [rbp + off] (rbp = our own scratch frame base, fixed):
 *   0   tiny
 *   8   smalldens
 *   16  smallpres
 *   24  cvisc
 *   32  shock pointer
 *   40  flat array (m doubles)
 *   40+m*8        left array  (m*7 doubles)
 *   40+m*8+m*56   right array (m*7 doubles)
 *
 * m = n+2 (cells -1..n)
 *
 * Persistent regs:
 *   rbx = n
 *   r12 = q
 *   r13 = flux
 *   r14 = hybrid
 *   rbp = scratch frame base
 *   r9  = flat_base
 *   r10 = left_base
 *   r11 = right_base
 */

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r15
    movq    %rcx, %r14
    movq    %r8,  %r13

    lea     2(%rbx), %rax
    imul    $120, %rax, %rcx
    add     $64, %rcx
    add     $15, %rcx
    and     $-16, %rcx
    sub     %rcx, %rsp
    movq    %rsp, %rbp

    movsd   %xmm0, 0(%rbp)
    movsd   %xmm1, 8(%rbp)
    movsd   %xmm2, 16(%rbp)
    movsd   %xmm3, 24(%rbp)
    movq    %r15, 32(%rbp)

    lea     40(%rbp), %r9
    lea     2(%rbx), %rax
    shl     $3, %rax
    lea     (%r9,%rax), %r10
    lea     2(%rbx), %rax
    imul    $56, %rax, %rax
    lea     (%r10,%rax), %r11

    /* ===================== PASS 1: flatten coefficient ===================== */
    mov     $-1, %rcx
.Lflat_loop:
    cmp     %rbx, %rcx
    jg      .Lflat_done

    lea     3(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rdx

    movsd   32(%rdx), %xmm0
    movsd   40(%rdx), %xmm1

    movsd   -24(%rdx), %xmm2
    movsd   88(%rdx), %xmm3
    movapd  %xmm3, %xmm4
    subsd   %xmm2, %xmm4
    andpd   .Labsmask(%rip), %xmm4

    movsd   -80(%rdx), %xmm5
    movsd   144(%rdx), %xmm6
    movapd  %xmm6, %xmm7
    subsd   %xmm5, %xmm7
    andpd   .Labsmask(%rip), %xmm7

    movsd   .Ltiny99(%rip), %xmm8
    maxsd   %xmm8, %xmm7
    movapd  %xmm4, %xmm8
    divsd   %xmm7, %xmm8

    mulsd   %xmm0, %xmm1
    movapd  %xmm4, %xmm2
    divsd   %xmm1, %xmm2

    movsd   .Lc085(%rip), %xmm3
    subsd   %xmm8, %xmm3
    divsd   .Lc010(%rip), %xmm3
    minsd   .Lone(%rip), %xmm3
    xorpd   %xmm9, %xmm9
    maxsd   %xmm9, %xmm3

    movsd   8(%rdx), %xmm4
    movsd   64(%rdx), %xmm5
    movsd   .Lone(%rip), %xmm6
    comisd  %xmm4, %xmm5
    jae     .Lflat_g_done
    movsd   .Lc075(%rip), %xmm7
    subsd   %xmm2, %xmm7
    divsd   .Lc050(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7
    maxsd   %xmm3, %xmm7
    movapd  %xmm7, %xmm6
.Lflat_g_done:
    minsd   .Lone(%rip), %xmm6

    lea     1(%rcx), %rax
    movsd   %xmm6, (%r9,%rax,8)

    inc     %rcx
    jmp     .Lflat_loop
.Lflat_done:

    /* ===================== PASS 2: face states ===================== */
    mov     $-1, %rcx
.Lface_loop:
    cmp     %rbx, %rcx
    jg      .Lface_done

    lea     1(%rcx), %rax
    imul    $7, %rax, %r8

    mov     $0, %rdx

.Lk_loop:
    cmp     $7, %rdx
    jge     .Lk_done

    lea     1(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rsi
    lea     (%rsi,%rdx,8), %rsi

    movsd   0(%rsi), %xmm0
    movsd   56(%rsi), %xmm1
    movsd   112(%rsi), %xmm2
    movsd   168(%rsi), %xmm3
    movsd   224(%rsi), %xmm4

    /* R1 */
    movapd  %xmm0, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc6(%rip), %xmm5

    /* R2 */
    movapd  %xmm1, %xmm6
    xorpd   .Lsignmask(%rip), %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    divsd   .Lc6(%rip), %xmm6

    /* R3 */
    movapd  %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   .Lc5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    divsd   .Lc6(%rip), %xmm7

    /* L1 */
    movapd  %xmm0, %xmm8
    xorpd   .Lsignmask(%rip), %xmm8
    movapd  %xmm1, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm8
    divsd   .Lc6(%rip), %xmm8

    /* L2 */
    movapd  %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   .Lc5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    divsd   .Lc6(%rip), %xmm9

    /* L3 */
    movapd  %xmm2, %xmm10
    mulsd   .Lc11(%rip), %xmm10
    movapd  %xmm3, %xmm11
    mulsd   .Lc7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    divsd   .Lc6(%rip), %xmm10

    /* spill R1,R2,R3,L1,L2,L3 : use a fixed-size scratch block below rsp,
       but allocate it ONCE outside branches to keep stack balanced. */
    sub     $64, %rsp
    movsd   %xmm5, 0(%rsp)      /* R1 */
    movsd   %xmm6, 8(%rsp)      /* R2 */
    movsd   %xmm7, 16(%rsp)     /* R3 */
    movsd   %xmm8, 24(%rsp)     /* L1 */
    movsd   %xmm9, 32(%rsp)     /* L2 */
    movsd   %xmm10, 40(%rsp)    /* L3 */
    movsd   %xmm0, 48(%rsp)     /* s0 - not needed further but keep slot */
    movsd   %xmm2, 56(%rsp)     /* s2 */

    /* b1 */
    movsd   0(%rsi), %xmm0        /* s0 */
    movsd   56(%rsi), %xmm1       /* s1 */
    movsd   112(%rsi), %xmm2      /* s2 */
    movsd   168(%rsi), %xmm3      /* s3 */
    movsd   224(%rsi), %xmm4      /* s4 */

    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5             /* b1 */
    movapd  %xmm5, %xmm11

    /* b2 */
    movapd  %xmm1, %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5              /* b2 */
    movapd  %xmm5, %xmm12

    /* b3 */
    movapd  %xmm2, %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movapd  %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5               /* b3 */
    movapd  %xmm5, %xmm13

    /* tau */
    movapd  %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .Labsmask(%rip), %xmm14

    /* c1,c2,c3 */
    movsd   .Lc1em36(%rip), %xmm5
    movapd  %xmm11, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm14, %xmm0
    divsd   %xmm6, %xmm0
    addsd   .Lone(%rip), %xmm0          /* c1 -> xmm0 */

    movsd   .Lc1em36(%rip), %xmm5
    movapd  %xmm12, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm14, %xmm1
    divsd   %xmm6, %xmm1
    addsd   .Lone(%rip), %xmm1          /* c2 -> xmm1 */

    movsd   .Lc1em36(%rip), %xmm5
    movapd  %xmm13, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm14, %xmm2
    divsd   %xmm6, %xmm2
    addsd   .Lone(%rip), %xmm2          /* c3 -> xmm2 */

    /* right weights */
    movapd  %xmm0, %xmm3
    mulsd   .Lc01(%rip), %xmm3
    movapd  %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .Lc03(%rip), %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   0(%rsp), %xmm7          /* R1 */
    mulsd   %xmm3, %xmm7
    movsd   8(%rsp), %xmm8           /* R2 */
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   16(%rsp), %xmm9          /* R3 */
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm7             /* r */

    movsd   %xmm7, 56(%rsp)         /* store r (overwrite s2 slot; s2 reloaded later) */

    /* left weights */
    movapd  %xmm0, %xmm3
    mulsd   .Lc03(%rip), %xmm3
    movapd  %xmm1, %xmm4
    mulsd   .Lc06(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .Lc01(%rip), %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    divsd   %xmm6, %xmm3
    divsd   %xmm6, %xmm4
    divsd   %xmm6, %xmm5
    movsd   24(%rsp), %xmm7           /* L1 */
    mulsd   %xmm3, %xmm7
    movsd   32(%rsp), %xmm8           /* L2 */
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7
    movsd   40(%rsp), %xmm9           /* L3 */
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm7              /* l -> xmm7 */

    movsd   56(%rsp), %xmm6           /* r */

    add     $64, %rsp

    /* blend with flat[c] */
    lea     1(%rcx), %rax
    movsd   (%r9,%rax,8), %xmm3           /* flat */
    movsd   .Lone(%rip), %xmm4
    subsd   %xmm3, %xmm4                   /* 1-flat */

    /* reload s2 */
    movsd   112(%rsi), %xmm5

    movapd  %xmm7, %xmm8                   /* l */
    mulsd   %xmm3, %xmm8
    movapd  %xmm5, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8                   /* l_blend */

    movapd  %xmm6, %xmm9                   /* r */
    mulsd   %xmm3, %xmm9
    movapd  %xmm5, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9                  /* r_blend */

    movapd  %xmm9, %xmm10
    subsd   %xmm5, %xmm10                   /* r-s2 */
    movapd  %xmm5, %xmm11
    subsd   %xmm8, %xmm11                   /* s2-l */
    mulsd   %xmm11, %xmm10
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lkeep_lr
    movapd  %xmm5, %xmm8
    movapd  %xmm5, %xmm9
.Lkeep_lr:

    lea     (%r8,%rdx), %rax
    movsd   %xmm8, (%r10,%rax,8)
    movsd   %xmm9, (%r11,%rax,8)

    inc     %rdx
    jmp     .Lk_loop
.Lk_done:

    movsd   (%r10,%r8,8), %xmm0
    movsd   8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%r8,8)

    movsd   32(%r10,%r8,8), %xmm0
    movsd   16(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10,%r8,8)

    movsd   (%r11,%r8,8), %xmm0
    movsd   8(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%r8,8)

    movsd   32(%r11,%r8,8), %xmm0
    movsd   16(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r11,%r8,8)

    inc     %rcx
    jmp     .Lface_loop
.Lface_done:

    /* ===================== PASS 3+4: Riemann flux + viscosity ===================== */
    sub     $400, %rsp   /* fixed scratch block for this whole pass, reused each iter */
    mov     $0, %rcx
.Lflux_loop:
    cmp     %rbx, %rcx
    jg      .Lflux_done

    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r11,%rax,8), %rsi

    lea     1(%rcx), %rax
    imul    $7, %rax, %rax
    lea     (%r10,%rax,8), %rdi

    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   32(%rsi), %xmm4
    movsd   40(%rsi), %xmm5
    movsd   48(%rsi), %xmm6

    movsd   0(%rdi), %xmm7
    movsd   8(%rdi), %xmm8
    movsd   16(%rdi), %xmm9
    movsd   24(%rdi), %xmm10
    movsd   32(%rdi), %xmm11
    movsd   40(%rdi), %xmm12
    movsd   48(%rdi), %xmm13

    movapd  %xmm0, %xmm14
    minsd   %xmm7, %xmm14
    minsd   %xmm4, %xmm14
    minsd   %xmm11, %xmm14

    mov     %rcx, %r8
    imul    $5, %r8, %r8
    lea     (%r13,%r8,8), %r8

    movsd   0(%rbp), %xmm15
    comisd  %xmm15, %xmm14
    jae     .Lflux_compute

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r8)
    movsd   %xmm0, 8(%r8)
    movsd   %xmm0, 16(%r8)
    movsd   %xmm0, 24(%r8)
    movsd   %xmm0, 32(%r8)
    jmp     .Lflux_visc

.Lflux_compute:
    movapd  %xmm5, %xmm15
    mulsd   %xmm4, %xmm15
    divsd   %xmm0, %xmm15
    sqrtsd  %xmm15, %xmm15            /* cL */

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm15, 56(%rsp)

    movapd  %xmm12, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   %xmm7, %xmm14
    sqrtsd  %xmm14, %xmm14

    movsd   %xmm7, 64(%rsp)
    movsd   %xmm8, 72(%rsp)
    movsd   %xmm9, 80(%rsp)
    movsd   %xmm10, 88(%rsp)
    movsd   %xmm11, 96(%rsp)
    movsd   %xmm12, 104(%rsp)
    movsd   %xmm13, 112(%rsp)
    movsd   %xmm14, 120(%rsp)

    movsd   8(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3

    movsd   72(%rsp), %xmm4
    movsd   120(%rsp), %xmm5
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7

    movapd  %xmm2, %xmm8
    minsd   %xmm6, %xmm8               /* SL */
    movapd  %xmm3, %xmm9
    maxsd   %xmm7, %xmm9               /* SR */
    movsd   %xmm8, 128(%rsp)
    movsd   %xmm9, 136(%rsp)

    /* Build UL,FL */
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm2
    movsd   24(%rsp), %xmm3
    movsd   32(%rsp), %xmm4
    movsd   48(%rsp), %xmm5

    movsd   %xmm0, 144(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 152(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 160(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 168(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 176(%rsp)

    movsd   144(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 184(%rsp)
    movsd   152(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 192(%rsp)
    movsd   160(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 200(%rsp)
    movsd   168(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 208(%rsp)
    movsd   176(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 216(%rsp)

    /* Build UR,FR */
    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    movsd   80(%rsp), %xmm2
    movsd   88(%rsp), %xmm3
    movsd   96(%rsp), %xmm4
    movsd   112(%rsp), %xmm5

    movsd   %xmm0, 224(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 232(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, 240(%rsp)
    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, 248(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 256(%rsp)

    movsd   224(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 264(%rsp)
    movsd   232(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 272(%rsp)
    movsd   240(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 280(%rsp)
    movsd   248(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 288(%rsp)
    movsd   256(%rsp), %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, 296(%rsp)

    movsd   128(%rsp), %xmm0       /* SL */
    movsd   136(%rsp), %xmm1       /* SR */

    cmp     $0, %r14
    je      .Lcheck_simple
    movq    32(%rbp), %r9
    mov     (%r9,%rcx,8), %rax
    lea     1(%rcx), %rdx
    mov     (%r9,%rdx,8), %rdx
    or      %rdx, %rax
    jz      .Lcheck_simple

    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    ja      .Luse_FL_hll
    xorpd   %xmm2, %xmm2
    comisd  %xmm1, %xmm2
    ja      .Luse_FR_hll
    movapd  %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    mov     $0, %edx
.Lhll_comp:
    movsd   184(%rsp,%rdx,1), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   264(%rsp,%rdx,1), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3
    movsd   224(%rsp,%rdx,1), %xmm5
    subsd   144(%rsp,%rdx,1), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   %xmm0, %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm3
    divsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lhll_comp
    jmp     .Lflux_visc

.Luse_FL_hll:
    mov     $0, %edx
.Lcopy_fl1:
    movsd   184(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fl1
    jmp     .Lflux_visc

.Luse_FR_hll:
    mov     $0, %edx
.Lcopy_fr1:
    movsd   264(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fr1
    jmp     .Lflux_visc

.Lcheck_simple:
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jb      .Lnot_SLge0
    mov     $0, %edx
.Lcopy_fl2:
    movsd   184(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fl2
    jmp     .Lflux_visc

.Lnot_SLge0:
    xorpd   %xmm2, %xmm2
    comisd  %xmm1, %xmm2
    jbe     .Lstar_region
    mov     $0, %edx
.Lcopy_fr2:
    movsd   264(%rsp,%rdx,1), %xmm3
    movsd   %xmm3, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lcopy_fr2
    jmp     .Lflux_visc

.Lstar_region:
    movsd   0(%rsp), %xmm2
    movsd   8(%rsp), %xmm3
    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4             /* lm */

    movsd   64(%rsp), %xmm5
    movsd   72(%rsp), %xmm6
    movapd  %xmm1, %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm5, %xmm7             /* rm */

    movsd   32(%rsp), %xmm8          /* pL */
    movsd   96(%rsp), %xmm9          /* pR */
    movapd  %xmm7, %xmm10
    mulsd   %xmm6, %xmm10
    movapd  %xmm4, %xmm11
    mulsd   %xmm3, %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10
    movapd  %xmm7, %xmm12
    subsd   %xmm4, %xmm12
    movapd  %xmm10, %xmm13
    divsd   %xmm12, %xmm13            /* qs */

    movapd  %xmm13, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm8, %xmm14             /* ps */

    movsd   %xmm13, 304(%rsp)
    movsd   %xmm14, 312(%rsp)
    /* also stash SL,SR again in case overwritten (they are already at 128/136) */

    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm13
    jb      .Lstar_right

    movsd   0(%rsp), %xmm2    /* rhoK */
    movsd   8(%rsp), %xmm3    /* uK */
    movsd   128(%rsp), %xmm5  /* S = SL */
    lea     144(%rsp), %rax
    lea     184(%rsp), %rdx
    movsd   32(%rsp), %xmm0   /* pK */
    jmp     .Lstar_common

.Lstar_right:
    movsd   64(%rsp), %xmm2
    movsd   72(%rsp), %xmm3
    movsd   136(%rsp), %xmm5  /* S = SR */
    lea     224(%rsp), %rax
    lea     264(%rsp), %rdx
    movsd   96(%rsp), %xmm0

.Lstar_common:
    movsd   304(%rsp), %xmm13
    movsd   312(%rsp), %xmm14

    movapd  %xmm5, %xmm6
    subsd   %xmm3, %xmm6             /* nk */
    movapd  %xmm5, %xmm7
    subsd   %xmm13, %xmm7            /* dk */

    movapd  %xmm2, %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm7, %xmm8              /* Us0 */
    movapd  %xmm8, %xmm9
    mulsd   %xmm13, %xmm9             /* Us1 */
    movsd   16(%rax), %xmm10
    mulsd   %xmm6, %xmm10
    divsd   %xmm7, %xmm10             /* Us2 */
    movsd   24(%rax), %xmm11
    mulsd   %xmm6, %xmm11
    divsd   %xmm7, %xmm11             /* Us3 */
    movsd   32(%rax), %xmm12
    mulsd   %xmm6, %xmm12
    movapd  %xmm14, %xmm15
    mulsd   %xmm13, %xmm15
    addsd   %xmm15, %xmm12
    movapd  %xmm0, %xmm15             /* pK copy, keep xmm0 intact */
    mulsd   %xmm3, %xmm15             /* pK*uK */
    subsd   %xmm15, %xmm12
    divsd   %xmm7, %xmm12              /* Us4 */

    movsd   (%rax), %xmm1
    movapd  %xmm8, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   (%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%r8)

    movsd   8(%rax), %xmm1
    movapd  %xmm9, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   8(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 8(%r8)

    movsd   16(%rax), %xmm1
    movapd  %xmm10, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   16(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 16(%r8)

    movsd   24(%rax), %xmm1
    movapd  %xmm11, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   24(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 24(%r8)

    movsd   32(%rax), %xmm1
    movapd  %xmm12, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   32(%rdx), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 32(%r8)

.Lflux_visc:
    movsd   24(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .Lvisc_skip

    lea     2(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rsi
    lea     3(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r12,%rax), %rdi

    movsd   8(%rsi), %xmm2
    movsd   8(%rdi), %xmm3
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    xorpd   %xmm5, %xmm5
    maxsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4              /* nu */

    movsd   0(%rsi), %xmm6
    movsd   16(%rsi), %xmm7
    movsd   24(%rsi), %xmm8
    movsd   48(%rsi), %xmm9

    movsd   0(%rdi), %xmm10
    movsd   16(%rdi), %xmm11
    movsd   24(%rdi), %xmm12
    movsd   48(%rdi), %xmm13

    movsd   %xmm6, 320(%rsp)
    movapd  %xmm6, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 328(%rsp)
    movapd  %xmm6, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 336(%rsp)
    movapd  %xmm6, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, 344(%rsp)
    movapd  %xmm2, %xmm0
    mulsd   %xmm2, %xmm0
    movapd  %xmm7, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 352(%rsp)

    movsd   %xmm10, 360(%rsp)
    movapd  %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 368(%rsp)
    movapd  %xmm10, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, 376(%rsp)
    movapd  %xmm10, %xmm0
    mulsd   %xmm12, %xmm0
    movsd   %xmm0, 384(%rsp)
    movapd  %xmm3, %xmm0
    mulsd   %xmm3, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm13, %xmm0
    movsd   %xmm0, 392(%rsp)

    mov     $0, %edx
.Lvisc_loop:
    movsd   320(%rsp,%rdx,1), %xmm0
    movsd   360(%rsp,%rdx,1), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   (%r8,%rdx,1), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rdx,1)
    add     $8, %rdx
    cmp     $40, %rdx
    jl      .Lvisc_loop

.Lvisc_skip:
    inc     %rcx
    jmp     .Lflux_loop
.Lflux_done:
    add     $400, %rsp

    lea     2(%rbx), %rax
    imul    $120, %rax, %rcx
    add     $64, %rcx
    add     $15, %rcx
    and     $-16, %rcx
    add     %rcx, %rsp

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
.Labsmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:     .quad 0x8000000000000000, 0x8000000000000000
    .align 8
.Lone:          .double 1.0
.Lhalf:         .double 0.5
.Lc085:         .double 0.85
.Lc010:         .double 0.10
.Lc075:         .double 0.75
.Lc050:         .double 0.50
.Ltiny99:       .double 1e-99
.Lc7:           .double 7.0
.Lc11:          .double 11.0
.Lc6:           .double 6.0
.Lc5:           .double 5.0
.Lc4:           .double 4.0
.Lc3:           .double 3.0
.Lc1312:        .double 1.0833333333333333
.Lc025:         .double 0.25
.Lc1em36:       .double 1e-36
.Lc01:          .double 0.1
.Lc06:          .double 0.6
.Lc03:          .double 0.3

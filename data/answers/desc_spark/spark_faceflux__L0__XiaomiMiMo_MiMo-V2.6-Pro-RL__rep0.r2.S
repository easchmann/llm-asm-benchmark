/*
 * void spark_faceflux(long n, const double *q, const long *shock,
 *                     long hybrid, double tiny, double smalldens,
 *                     double smallpres, double cvisc, double *flux);
 *
 * System V AMD64:  rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *                  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres,
 *                  xmm3 = cvisc, r8 = flux
 *
 * Everything is inlined; no call instruction is used.  The helper blocks
 * are entered with a plain jmp and return to their single call site with
 * a jmp.
 *
 * space assignments (offsets from %rsp):
 *      0 ..  55   prevp[7]
 *     56 .. 111   qm[7]      (reconstruct: left state)
 *    112 .. 167   qp[7]      (reconstruct: right state)
 *    168 .. 207   UL[5]      208..247 UR[5]    248..287 FL[5]
 *    288 .. 327   FR[5]      328..367 US[5]
 *    368 .. 423   constants made at run time
 *    424          f          432      1-f      440      scratch
 */

        .section .rodata
        .align 8
.LC1:   .double 1.0
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC11:  .double 11.0
.LC12:  .double 12.0
.LC13:  .double 13.0
.LCm1:  .double -1.0
.LCm7:  .double -7.0
.LC05:  .double 0.5
.LC025: .double 0.25
.LC01:  .double 0.1
.LC03:  .double 0.3
.LC06:  .double 0.6
.LC075: .double 0.75
.LC085: .double 0.85
.LC1em36: .double 1e-36
.LC1em99: .double 1e-99
.LCabs: .quad   0x7fffffffffffffff

        .text
        .globl  spark_faceflux
        .type   spark_faceflux,@function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $448, %rsp

        movq    %rdi, %rbx              /* n */
        movq    %rsi, %r15              /* q */
        movq    %rdx, %r13              /* shock */
        movq    %rcx, %r12              /* hybrid */
        movq    %r8,  %r14              /* flux */
        movsd   %xmm0, %xmm12           /* tiny */
        movsd   %xmm1, %xmm13           /* smalldens */
        movsd   %xmm2, %xmm14           /* smallpres */
        movsd   %xmm3, %xmm15           /* cvisc */

        /* constants, formed at run time exactly as the C constant folding */
        movsd   .LC13(%rip), %xmm0
        divsd   .LC12(%rip), %xmm0
        movsd   %xmm0, 368(%rsp)        /* 13/12 */
        movsd   .LC2(%rip), %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 376(%rsp)        /* 2/6 */
        movsd   .LCm7(%rip), %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 384(%rsp)        /* -7/6 */
        movsd   .LC11(%rip), %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 392(%rsp)        /* 11/6 */
        movsd   .LCm1(%rip), %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 400(%rsp)        /* -1/6 */
        movsd   .LC5(%rip), %xmm0
        divsd   .LC6(%rip), %xmm0
        movsd   %xmm0, 408(%rsp)        /* 5/6 */
        movsd   .LC085(%rip), %xmm0
        subsd   .LC075(%rip), %xmm0
        movsd   %xmm0, 416(%rsp)        /* 0.85-0.75 */

        /* ------------- main loop: c = -1 .. n ------------- */
        movq    $-1, %rbp
.Lmain:
        movq    %rbp, %rdi              /* i = c */
        jmp     .Lflat                  /* f = flattening(q, c) */
.Lflat_back:
        movq    %rbp, %rdi
        jmp     .Lrecon                 /* reconstruct(q, c, f, ...) -> qm,qp */
.Lrecon_back:
        testq   %rbp, %rbp
        js      .Lnoflux                /* c < 0 : no face flux yet */

        /* hll = (hybrid != 0) && (shock[c] != 0 || shock[c+1] != 0) */
        xorl    %edx, %edx
        testq   %r12, %r12
        jz      .Lnohll
        movq    (%r13,%rbp,8), %rax
        orq     8(%r13,%rbp,8), %rax
        setne   %dl
.Lnohll:

        /* riemann(prevp, qm, hll, tiny, F) */
        movq    %rsp, %rdi              /* L = prevp */
        leaq    56(%rsp), %rsi          /* R = qm */
        imulq   $40, %rbp, %rcx
        addq    %r14, %rcx              /* F = flux + 5*c */
        jmp     .Lriem
.Lriem_back:
        /* ---------------- artificial viscosity ---------------- */
        imulq   $56, %rbp, %rax
        leaq    168(%r15,%rax), %r8     /* a = &Q(c-1, 0) */
        imulq   $40, %rbp, %r9
        addq    %r14, %r9               /* F */

        /* d = -(b[VELX] - a[VELX]) = a[VELX] - b[VELX] */
        movsd   8(%r8), %xmm7
        subsd   64(%r8), %xmm7
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm7            /* d ? 0.0 */
        ja      .Lviscok
        xorpd   %xmm7, %xmm7            /* d = 0.0 */
.Lviscok:
        mulsd   %xmm15, %xmm7           /* avisc */

        /* ea */
        movsd   0(%r8), %xmm0
        movsd   8(%r8), %xmm1
        movsd   16(%r8), %xmm2
        movsd   24(%r8), %xmm3
        movsd   48(%r8), %xmm4
        mulsd   %xmm1, %xmm1
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        mulsd   .LC05(%rip), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   %xmm4, %xmm0            /* ea */
        movsd   %xmm0, 440(%rsp)

        /* eb */
        movsd   56(%r8), %xmm0
        movsd   64(%r8), %xmm1
        movsd   72(%r8), %xmm2
        movsd   80(%r8), %xmm3
        movsd   104(%r8), %xmm4
        mulsd   %xmm1, %xmm1
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        mulsd   .LC05(%rip), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   %xmm4, %xmm0            /* eb (xmm0) */

        /* F[0] */
        movsd   0(%r8), %xmm1
        subsd   56(%r8), %xmm1
        mulsd   %xmm7, %xmm1
        movsd   0(%r9), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, 0(%r9)

        /* F[1] */
        movsd   0(%r8), %xmm1
        mulsd   8(%r8), %xmm1
        movsd   56(%r8), %xmm2
        mulsd   64(%r8), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   8(%r9), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, 8(%r9)

        /* F[2] */
        movsd   0(%r8), %xmm1
        mulsd   16(%r8), %xmm1
        movsd   56(%r8), %xmm2
        mulsd   72(%r8), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   16(%r9), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, 16(%r9)

        /* F[3] */
        movsd   0(%r8), %xmm1
        mulsd   24(%r8), %xmm1
        movsd   56(%r8), %xmm2
        mulsd   80(%r8), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        movsd   24(%r9), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, 24(%r9)

        /* F[4] */
        movsd   440(%rsp), %xmm1
        subsd   %xmm0, %xmm1            /* ea - eb */
        mulsd   %xmm7, %xmm1
        movsd   32(%r9), %xmm2
        addsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r9)

.Lnoflux:
        /* prevp = qp */
        movdqu  112(%rsp), %xmm0
        movdqu  %xmm0, 0(%rsp)
        movdqu  128(%rsp), %xmm1
        movdqu  %xmm1, 16(%rsp)
        movdqu  144(%rsp), %xmm2
        movdqu  %xmm2, 32(%rsp)
        movsd   160(%rsp), %xmm3
        movsd   %xmm3, 48(%rsp)

        incq    %rbp
        cmpq    %rbx, %rbp
        jle     .Lmain

        addq    $448, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

/*------------------------------------------------------------------*/
/* flattening(q, i) -> xmm0      uses %rax,%r8,%r9, %xmm0..%xmm8     */
/*------------------------------------------------------------------*/
.Lflat:
        imulq   $56, %rdi, %rax
        leaq    168(%r15,%rax), %r9     /* &Q(i-1, 0) */
        movsd   .LC1(%rip), %xmm8       /* m = 1.0 */
        movl    $3, %r8d

.Lflat_loop:
        movsd   88(%r9), %xmm0          /* Q(ii+1,PRES) */
        subsd   -24(%r9), %xmm0         /* dp */
        movsd   144(%r9), %xmm1         /* Q(ii+2,PRES) */
        subsd   -80(%r9), %xmm1         /* dp2 */
        movsd   .LCabs(%rip), %xmm6
        movapd  %xmm0, %xmm2
        andpd   %xmm6, %xmm2            /* ad */
        movapd  %xmm1, %xmm3
        andpd   %xmm6, %xmm3            /* ad2 */

        /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
        movsd   .LC1em99(%rip), %xmm5
        movapd  %xmm3, %xmm4
        ucomisd %xmm5, %xmm4            /* ad2 ? 1e-99 */
        ja      .Lflat_den
        movapd  %xmm5, %xmm4
.Lflat_den:
        movapd  %xmm2, %xmm1
        divsd   %xmm4, %xmm1            /* beta */

        /* z = ad / (GAMC * PRES) */
        movsd   40(%r9), %xmm4
        mulsd   32(%r9), %xmm4
        movapd  %xmm2, %xmm0
        divsd   %xmm4, %xmm0            /* z */

        /* f = (0.85 - beta) / (0.85 - 0.75) */
        movsd   .LC085(%rip), %xmm5
        subsd   %xmm1, %xmm5
        movsd   416(%rsp), %xmm6
        divsd   %xmm6, %xmm5

        /* f = f < 1.0 ? f : 1.0 */
        movsd   .LC1(%rip), %xmm6
        ucomisd %xmm6, %xmm5            /* f ? 1.0 */
        jp      .Lflat_c1
        jb      .Lflat_c1k
.Lflat_c1:
        movsd   .LC1(%rip), %xmm5
.Lflat_c1k:
        /* f = f > 0.0 ? f : 0.0 */
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm5
        ja      .Lflat_c2k
        xorpd   %xmm5, %xmm5
.Lflat_c2k:
        movsd   64(%r9), %xmm6          /* Q(ii+1,VELX) */
        ucomisd -48(%r9), %xmm6         /* ? Q(ii-1,VELX) */
        jp      .Lflat_velE
        jb      .Lflat_velC
.Lflat_velE:
        movsd   .LC1(%rip), %xmm5       /* f = 1.0 */
        jmp     .Lflat_mmin
.Lflat_velC:
        movsd   .LC075(%rip), %xmm6
        subsd   %xmm0, %xmm6            /* 0.75 - z */
        movsd   .LC075(%rip), %xmm7
        subsd   .LC025(%rip), %xmm7     /* 0.75 - 0.25 */
        divsd   %xmm7, %xmm6            /* fz */
        /* fz = fz < 1.0 ? fz : 1.0 */
        movsd   .LC1(%rip), %xmm7
        ucomisd %xmm7, %xmm6
        jp      .Lflat_fz1
        jb      .Lflat_fz1k
.Lflat_fz1:
        movsd   .LC1(%rip), %xmm6
.Lflat_fz1k:
        /* fz = fz > 0.0 ? fz : 0.0 */
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm6
        ja      .Lflat_fz2k
        xorpd   %xmm6, %xmm6
.Lflat_fz2k:
        /* f = f > fz ? f : fz */
        ucomisd %xmm6, %xmm5
        jp      .Lflat_fzset
        ja      .Lflat_mmin
.Lflat_fzset:
        movapd  %xmm6, %xmm5
.Lflat_mmin:
        /* m = m < f ? m : f */
        ucomisd %xmm5, %xmm8            /* m ? f */
        jp      .Lflat_mset
        jb      .Lflat_mnext
.Lflat_mset:
        movapd  %xmm5, %xmm8
.Lflat_mnext:
        addq    $56, %r9
        decq    %r8
        jnz     .Lflat_loop
        movapd  %xmm8, %xmm0
        jmp     .Lflat_back

/*------------------------------------------------------------------*/
/* reconstruct(q, i, f, smalldens, smallpres)                       */
/* %rdi = i, %xmm0 = f ; result in qm[56(%rsp)], qp[112(%rsp)]      */
/*------------------------------------------------------------------*/
.Lrecon:
        movsd   %xmm0, 424(%rsp)        /* f */
        movsd   .LC1(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, 432(%rsp)        /* 1-f */
        imulq   $56, %rdi, %rax
        leaq    112(%r15,%rax), %r9     /* &Q(i-2, 0) */
        xorl    %r11d, %r11d
        movl    $7, %r8d

.Lrecon_loop:
        /* ---------------- b1 ---------------- */
        movsd   56(%r9,%r11), %xmm8     /* s1 */
        mulsd   .LC2(%rip), %xmm8
        movsd   (%r9,%r11), %xmm9       /* s0 */
        subsd   %xmm8, %xmm9
        addsd   112(%r9,%r11), %xmm9    /* t */
        movsd   56(%r9,%r11), %xmm8
        mulsd   .LC4(%rip), %xmm8
        movsd   (%r9,%r11), %xmm10
        subsd   %xmm8, %xmm10
        movsd   112(%r9,%r11), %xmm8
        mulsd   .LC3(%rip), %xmm8
        addsd   %xmm8, %xmm10           /* u */
        mulsd   %xmm9, %xmm9
        mulsd   %xmm10, %xmm10
        movsd   368(%rsp), %xmm5
        mulsd   %xmm9, %xmm5
        movsd   .LC025(%rip), %xmm8
        mulsd   %xmm10, %xmm8
        addsd   %xmm8, %xmm5            /* b1 */

        /* ---------------- b2 ---------------- */
        movsd   112(%r9,%r11), %xmm8
        mulsd   .LC2(%rip), %xmm8
        movsd   56(%r9,%r11), %xmm9
        subsd   %xmm8, %xmm9
        addsd   168(%r9,%r11), %xmm9    /* t */
        movsd   56(%r9,%r11), %xmm10
        subsd   168(%r9,%r11), %xmm10   /* u */
        mulsd   %xmm9, %xmm9
        mulsd   %xmm10, %xmm10
        movsd   368(%rsp), %xmm6
        mulsd   %xmm9, %xmm6
        movsd   .LC025(%rip), %xmm8
        mulsd   %xmm10, %xmm8
        addsd   %xmm8, %xmm6            /* b2 */

        /* ---------------- b3 ---------------- */
        movsd   168(%r9,%r11), %xmm8
        mulsd   .LC2(%rip), %xmm8
        movsd   112(%r9,%r11), %xmm9
        subsd   %xmm8, %xmm9
        addsd   224(%r9,%r11), %xmm9    /* t */
        movsd   112(%r9,%r11), %xmm8
        mulsd   .LC3(%rip), %xmm8
        movsd   168(%r9,%r11), %xmm10
        mulsd   .LC4(%rip), %xmm10
        subsd   %xmm10, %xmm8
        addsd   224(%r9,%r11), %xmm8    /* u */
        mulsd   %xmm9, %xmm9
        mulsd   %xmm8, %xmm8
        movsd   368(%rsp), %xmm7
        mulsd   %xmm9, %xmm7
        movsd   .LC025(%rip), %xmm9
        mulsd   %xmm8, %xmm9
        addsd   %xmm9, %xmm7            /* b3 */

        /* tau = |b1 - b3| */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        movsd   .LCabs(%rip), %xmm9
        andpd   %xmm9, %xmm8

        movsd   .LC1em36(%rip), %xmm9   /* 1e-36 */
        /* b1' */
        movapd  %xmm5, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm11
        divsd   %xmm10, %xmm11
        movsd   .LC1(%rip), %xmm10
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm5
        /* b2' */
        movapd  %xmm6, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm11
        divsd   %xmm10, %xmm11
        movsd   .LC1(%rip), %xmm10
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm6
        /* b3' */
        movapd  %xmm7, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm11
        divsd   %xmm10, %xmm11
        movsd   .LC1(%rip), %xmm10
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm7

        /* ---------------- up ---------------- */
        movapd  %xmm5, %xmm8
        mulsd   .LC01(%rip), %xmm8      /* a1 */
        movapd  %xmm6, %xmm9
        mulsd   .LC06(%rip), %xmm9      /* a2 */
        movapd  %xmm7, %xmm10
        mulsd   .LC03(%rip), %xmm10     /* a3 */
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   .LC1(%rip), %xmm1
        divsd   %xmm11, %xmm1
        movapd  %xmm1, %xmm11           /* inv */

        /* X1 */
        movsd   376(%rsp), %xmm0        /* 2/6 */
        mulsd   (%r9,%r11), %xmm0
        movsd   384(%rsp), %xmm1        /* -7/6 */
        mulsd   56(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movsd   392(%rsp), %xmm1        /* 11/6 */
        mulsd   112(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm11, %xmm2
        mulsd   %xmm8, %xmm2
        mulsd   %xmm0, %xmm2            /* (inv*a1)*X1 */

        /* X2 */
        movsd   400(%rsp), %xmm0        /* -1/6 */
        mulsd   56(%r9,%r11), %xmm0
        movsd   408(%rsp), %xmm1        /* 5/6 */
        mulsd   112(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movsd   376(%rsp), %xmm1        /* 2/6 */
        mulsd   168(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm11, %xmm3
        mulsd   %xmm9, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2

        /* X3 */
        movsd   376(%rsp), %xmm0
        mulsd   112(%r9,%r11), %xmm0
        movsd   408(%rsp), %xmm1
        mulsd   168(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movsd   400(%rsp), %xmm1
        mulsd   224(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm11, %xmm3
        mulsd   %xmm10, %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm2            /* up */
        mulsd   424(%rsp), %xmm2        /* f*up */
        movsd   432(%rsp), %xmm3
        mulsd   112(%r9,%r11), %xmm3
        addsd   %xmm3, %xmm2            /* up */

        /* ---------------- um ---------------- */
        movapd  %xmm5, %xmm8
        mulsd   .LC03(%rip), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   .LC06(%rip), %xmm9
        movapd  %xmm7, %xmm10
        mulsd   .LC01(%rip), %xmm10
        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11
        movsd   .LC1(%rip), %xmm1
        divsd   %xmm11, %xmm1
        movapd  %xmm1, %xmm11           /* inv */

        /* Y1 */
        movsd   400(%rsp), %xmm0
        mulsd   (%r9,%r11), %xmm0
        movsd   408(%rsp), %xmm1
        mulsd   56(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movsd   376(%rsp), %xmm1
        mulsd   112(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm11, %xmm3
        mulsd   %xmm8, %xmm3
        mulsd   %xmm0, %xmm3

        /* Y2 */
        movsd   376(%rsp), %xmm0
        mulsd   56(%r9,%r11), %xmm0
        movsd   408(%rsp), %xmm1
        mulsd   112(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movsd   400(%rsp), %xmm1
        mulsd   168(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm11, %xmm4
        mulsd   %xmm9, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   %xmm4, %xmm3

        /* Y3 */
        movsd   392(%rsp), %xmm0
        mulsd   112(%r9,%r11), %xmm0
        movsd   384(%rsp), %xmm1
        mulsd   168(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movsd   376(%rsp), %xmm1
        mulsd   224(%r9,%r11), %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm11, %xmm4
        mulsd   %xmm10, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   %xmm4, %xmm3            /* um */
        mulsd   424(%rsp), %xmm3
        movsd   432(%rsp), %xmm4
        mulsd   112(%r9,%r11), %xmm4
        addsd   %xmm4, %xmm3            /* um */

        /* limit: if ((up-s2)*(s2-um) <= 0) up = um = s2 */
        movsd   112(%r9,%r11), %xmm0    /* s2 */
        movapd  %xmm2, %xmm1
        subsd   %xmm0, %xmm1            /* up - s2 */
        movapd  %xmm0, %xmm4
        subsd   %xmm3, %xmm4            /* s2 - um */
        mulsd   %xmm4, %xmm1
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm1            /* product ? 0 */
        ja      .Lrecon_keep
        jp      .Lrecon_keep
        movapd  %xmm0, %xmm2
        movapd  %xmm0, %xmm3
.Lrecon_keep:
        movsd   %xmm2, 112(%rsp,%r11)   /* qp[v] */
        movsd   %xmm3, 56(%rsp,%r11)    /* qm[v] */
        addq    $8, %r11
        decq    %r8
        jnz     .Lrecon_loop

        /* floors */
        movsd   112(%rsp), %xmm0        /* qp[DENS] */
        ucomisd %xmm13, %xmm0
        jp      .Lrecon_c1
        jnb     .Lrecon_c1
        movsd   %xmm13, 112(%rsp)
.Lrecon_c1:
        movsd   144(%rsp), %xmm0        /* qp[PRES] */
        ucomisd %xmm14, %xmm0
        jp      .Lrecon_c2
        jnb     .Lrecon_c2
        movsd   %xmm14, 144(%rsp)
.Lrecon_c2:
        movsd   56(%rsp), %xmm0         /* qm[DENS] */
        ucomisd %xmm13, %xmm0
        jp      .Lrecon_c3
        jnb     .Lrecon_c3
        movsd   %xmm13, 56(%rsp)
.Lrecon_c3:
        movsd   88(%rsp), %xmm0         /* qm[PRES] */
        ucomisd %xmm14, %xmm0
        jp      .Lrecon_c4
        jnb     .Lrecon_c4
        movsd   %xmm14, 88(%rsp)
.Lrecon_c4:
        jmp     .Lrecon_back

/*------------------------------------------------------------------*/
/* riemann(L, R, hll, tiny) -> F                                    */
/* %rdi = L, %rsi = R, %rdx = hll, %rcx = F                          */
/*------------------------------------------------------------------*/
.Lriem:
        movsd   (%rdi), %xmm0           /* rL */
        movsd   8(%rdi), %xmm5          /* uL */
        movsd   32(%rdi), %xmm4         /* pL */
        movsd   (%rsi), %xmm1           /* rR */
        movsd   8(%rsi), %xmm6          /* uR */
        movsd   32(%rsi), %xmm7         /* pR */
        xorpd   %xmm8, %xmm8

        ucomisd %xmm8, %xmm0            /* rL ? 0 */
        jbe     .Lriem_t2
        ucomisd %xmm12, %xmm0           /* rL ? tiny */
        jb      .Lriem_zero
.Lriem_t2:
        ucomisd %xmm8, %xmm1
        jbe     .Lriem_t3
        ucomisd %xmm12, %xmm1
        jb      .Lriem_zero
.Lriem_t3:
        ucomisd %xmm8, %xmm4
        jbe     .Lriem_t4
        ucomisd %xmm12, %xmm4
        jb      .Lriem_zero
.Lriem_t4:
        ucomisd %xmm8, %xmm7
        jbe     .Lriem_t5
        ucomisd %xmm12, %xmm7
        jb      .Lriem_zero
.Lriem_t5:
        movsd   40(%rdi), %xmm2
        mulsd   %xmm4, %xmm2
        divsd   %xmm0, %xmm2
        sqrtsd  %xmm2, %xmm2            /* cL */
        movsd   40(%rsi), %xmm3
        mulsd   %xmm7, %xmm3
        divsd   %xmm1, %xmm3
        sqrtsd  %xmm3, %xmm3            /* cR */

        /* SL = (uL-cL) < (uR-cR) ? uL-cL : uR-cR */
        movapd  %xmm5, %xmm8
        subsd   %xmm2, %xmm8
        movapd  %xmm6, %xmm9
        subsd   %xmm3, %xmm9
        ucomisd %xmm9, %xmm8            /* a ? b */
        jp      .Lriem_sltB
        jb      .Lriem_sltA
.Lriem_sltB:
        movapd  %xmm9, %xmm8
.Lriem_sltA:
        /* SR = (uL+cL) > (uR+cR) ? uL+cL : uR+cR */
        movapd  %xmm5, %xmm9
        addsd   %xmm2, %xmm9
        movapd  %xmm6, %xmm10
        addsd   %xmm3, %xmm10
        ucomisd %xmm10, %xmm9           /* a ? b */
        jp      .Lriem_srtB
        ja      .Lriem_srtA
.Lriem_srtB:
        movapd  %xmm10, %xmm9
.Lriem_srtA:

        /* ---------------- UL, FL ---------------- */
        movsd   (%rdi), %xmm0           /* rL */
        movsd   %xmm0, 168(%rsp)        /* UL[0] */
        movsd   8(%rdi), %xmm1          /* uL */
        movapd  %xmm1, %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 176(%rsp)        /* UL[1] */
        movsd   16(%rdi), %xmm3
        movapd  %xmm3, %xmm4
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 184(%rsp)        /* UL[2] */
        movsd   24(%rdi), %xmm4
        movapd  %xmm4, %xmm5
        mulsd   %xmm0, %xmm5
        movsd   %xmm5, 192(%rsp)        /* UL[3] */
        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5            /* u2L */
        mulsd   .LC05(%rip), %xmm0      /* 0.5*rL */
        mulsd   %xmm5, %xmm0
        addsd   48(%rdi), %xmm0
        movsd   %xmm0, 200(%rsp)        /* UL[4] */

        movsd   %xmm2, 248(%rsp)        /* FL[0] */
        movapd  %xmm2, %xmm7
        mulsd   8(%rdi), %xmm7
        addsd   32(%rdi), %xmm7
        movsd   %xmm7, 256(%rsp)        /* FL[1] */
        movapd  %xmm2, %xmm7
        mulsd   16(%rdi), %xmm7
        movsd   %xmm7, 264(%rsp)        /* FL[2] */
        movapd  %xmm2, %xmm7
        mulsd   24(%rdi), %xmm7
        movsd   %xmm7, 272(%rsp)        /* FL[3] */
        movsd   200(%rsp), %xmm7
        addsd   32(%rdi), %xmm7
        mulsd   8(%rdi), %xmm7
        movsd   %xmm7, 280(%rsp)        /* FL[4] */

        /* ---------------- UR, FR ---------------- */
        movsd   (%rsi), %xmm0           /* rR */
        movsd   %xmm0, 208(%rsp)        /* UR[0] */
        movsd   8(%rsi), %xmm1          /* uR */
        movapd  %xmm1, %xmm2
        mulsd   %xmm0, %xmm2
        movsd   %xmm2, 216(%rsp)        /* UR[1] */
        movsd   16(%rsi), %xmm3
        movapd  %xmm3, %xmm4
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 224(%rsp)        /* UR[2] */
        movsd   24(%rsi), %xmm4
        movapd  %xmm4, %xmm5
        mulsd   %xmm0, %xmm5
        movsd   %xmm5, 232(%rsp)        /* UR[3] */
        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5            /* u2R */
        mulsd   .LC05(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   48(%rsi), %xmm0
        movsd   %xmm0, 240(%rsp)        /* UR[4] */

        movsd   %xmm2, 288(%rsp)        /* FR[0] */
        movapd  %xmm2, %xmm7
        mulsd   8(%rsi), %xmm7
        addsd   32(%rsi), %xmm7
        movsd   %xmm7, 296(%rsp)        /* FR[1] */
        movapd  %xmm2, %xmm7
        mulsd   16(%rsi), %xmm7
        movsd   %xmm7, 304(%rsp)        /* FR[2] */
        movapd  %xmm2, %xmm7
        mulsd   24(%rsi), %xmm7
        movsd   %xmm7, 312(%rsp)        /* FR[3] */
        movsd   240(%rsp), %xmm7
        addsd   32(%rsi), %xmm7
        mulsd   8(%rsi), %xmm7
        movsd   %xmm7, 320(%rsp)        /* FR[4] */

        /* ---------------- HLL ---------------- */
        testq   %rdx, %rdx
        jz      .Lriem_nohll
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm8            /* SL ? 0 */
        jp      .Lriem_hll2
        ja      .Lriem_copyFL           /* SL > 0 */
.Lriem_hll2:
        ucomisd %xmm0, %xmm9            /* SR ? 0 */
        jp      .Lriem_hll3
        jb      .Lriem_copyFR           /* SR < 0 */
.Lriem_hll3:
        movapd  %xmm9, %xmm1
        subsd   %xmm8, %xmm1            /* SR - SL */
        movapd  %xmm9, %xmm2
        mulsd   %xmm8, %xmm2            /* SR*SL */
        xorl    %r10d, %r10d
.Lriem_hllloop:
        movsd   248(%rsp,%r10), %xmm3
        mulsd   %xmm9, %xmm3            /* SR*FL */
        movsd   288(%rsp,%r10), %xmm4
        mulsd   %xmm8, %xmm4            /* SL*FR */
        subsd   %xmm4, %xmm3
        movsd   208(%rsp,%r10), %xmm4
        subsd   168(%rsp,%r10), %xmm4   /* UR - UL */
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3
        divsd   %xmm1, %xmm3
        movsd   %xmm3, 0(%rcx,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jb      .Lriem_hllloop
        jmp     .Lriem_back

        /* ---------------- non-HLL ---------------- */
.Lriem_nohll:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm8            /* SL ? 0 */
        jae     .Lriem_copyFL           /* SL >= 0 */

        movsd   (%rsi), %xmm0           /* rR */
        movsd   8(%rsi), %xmm1          /* uR */
        movapd  %xmm9, %xmm2
        subsd   %xmm1, %xmm2            /* nR = SR-uR */
        movapd  %xmm0, %xmm3
        mulsd   %xmm1, %xmm3
        mulsd   %xmm2, %xmm3            /* rR*uR*(SR-uR) */
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4            /* rR*(SR-uR) */

        movsd   (%rdi), %xmm5           /* rL */
        movsd   8(%rdi), %xmm6          /* uL */
        movapd  %xmm8, %xmm11
        subsd   %xmm6, %xmm11           /* nL = SL-uL */
        movapd  %xmm5, %xmm10
        mulsd   %xmm6, %xmm10
        mulsd   %xmm11, %xmm10          /* rL*uL*(SL-uL) */
        movapd  %xmm5, %xmm7
        mulsd   %xmm11, %xmm7           /* rL*(SL-uL) */

        subsd   %xmm10, %xmm3
        addsd   32(%rdi), %xmm3         /* + pL */
        subsd   32(%rsi), %xmm3         /* - pR */
        subsd   %xmm7, %xmm4
        divsd   %xmm4, %xmm3            /* qs */

        /* ps = rL*nL*(qs-uL) + pL */
        movapd  %xmm3, %xmm1
        subsd   8(%rdi), %xmm1          /* qs - uL */
        mulsd   %xmm11, %xmm5           /* rL*nL */
        mulsd   %xmm1, %xmm5
        addsd   32(%rdi), %xmm5         /* ps */

        movapd  %xmm8, %xmm7
        subsd   %xmm3, %xmm7            /* dL = SL - qs */
        movapd  %xmm9, %xmm10
        subsd   %xmm3, %xmm10           /* dR = SR - qs */

        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm3            /* qs ? 0 */
        jae     .Lriem_qsleft
        ucomisd %xmm6, %xmm9            /* SR ? 0 */
        jae     .Lriem_qsright
        jmp     .Lriem_copyFR

.Lriem_qsleft:
        movapd  %xmm8, %xmm0            /* S = SL */
        leaq    168(%rsp), %r8          /* U  = UL */
        leaq    248(%rsp), %r9          /* FF = FL */
        movsd   0(%r8), %xmm1
        mulsd   %xmm11, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 328(%rsp)        /* US[0] */
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, 336(%rsp)        /* US[1] */
        movsd   16(%r8), %xmm1
        mulsd   %xmm11, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 344(%rsp)        /* US[2] */
        movsd   24(%r8), %xmm1
        mulsd   %xmm11, %xmm1
        divsd   %xmm7, %xmm1
        movsd   %xmm1, 352(%rsp)        /* US[3] */
        movsd   32(%r8), %xmm1
        mulsd   %xmm11, %xmm1
        divsd   %xmm7, %xmm1
        movapd  %xmm5, %xmm2
        mulsd   %xmm3, %xmm2            /* ps*qs */
        movsd   32(%rdi), %xmm6
        mulsd   8(%rdi), %xmm6          /* pL*uL */
        subsd   %xmm6, %xmm2
        divsd   %xmm7, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 360(%rsp)        /* US[4] */
        jmp     .Lriem_combine

.Lriem_qsright:
        movapd  %xmm9, %xmm0            /* S = SR */
        leaq    208(%rsp), %r8          /* U  = UR */
        leaq    288(%rsp), %r9          /* FF = FR */
        movsd   0(%r8), %xmm1
        mulsd   %xmm2, %xmm1
        divsd   %xmm10, %xmm1
        movsd   %xmm1, 328(%rsp)        /* US[0] */
        mulsd   %xmm3, %xmm1
        movsd   %xmm1, 336(%rsp)        /* US[1] */
        movsd   16(%r8), %xmm1
        mulsd   %xmm2, %xmm1
        divsd   %xmm10, %xmm1
        movsd   %xmm1, 344(%rsp)        /* US[2] */
        movsd   24(%r8), %xmm1
        mulsd   %xmm2, %xmm1
        divsd   %xmm10, %xmm1
        movsd   %xmm1, 352(%rsp)        /* US[3] */
        movsd   32(%r8), %xmm1
        mulsd   %xmm2, %xmm1
        divsd   %xmm10, %xmm1
        movapd  %xmm5, %xmm4
        mulsd   %xmm3, %xmm4            /* ps*qs */
        movsd   32(%rsi), %xmm6
        mulsd   8(%rsi), %xmm6          /* pR*uR */
        subsd   %xmm6, %xmm4
        divsd   %xmm10, %xmm4
        addsd   %xmm4, %xmm1
        movsd   %xmm1, 360(%rsp)        /* US[4] */

.Lriem_combine:
        xorl    %r10d, %r10d
.Lriem_combloop:
        movsd   328(%rsp,%r10), %xmm1
        subsd   0(%r8,%r10), %xmm1      /* US - U */
        mulsd   %xmm0, %xmm1            /* S*(US-U) */
        addsd   0(%r9,%r10), %xmm1      /* FF + ... */
        movsd   %xmm1, 0(%rcx,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jb      .Lriem_combloop
        jmp     .Lriem_back

.Lriem_copyFL:
        leaq    248(%rsp), %r8          /* FL */
        jmp     .Lriem_copy
.Lriem_copyFR:
        leaq    288(%rsp), %r8          /* FR */
.Lriem_copy:
        xorl    %r10d, %r10d
.Lriem_copyloop:
        movsd   0(%r8,%r10), %xmm0
        movsd   %xmm0, 0(%rcx,%r10)
        addq    $8, %r10
        cmpq    $40, %r10
        jb      .Lriem_copyloop
        jmp     .Lriem_back

.Lriem_zero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rcx)
        movsd   %xmm0, 8(%rcx)
        movsd   %xmm0, 16(%rcx)
        movsd   %xmm0, 24(%rcx)
        movsd   %xmm0, 32(%rcx)
        jmp     .Lriem_back

        .size   spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits

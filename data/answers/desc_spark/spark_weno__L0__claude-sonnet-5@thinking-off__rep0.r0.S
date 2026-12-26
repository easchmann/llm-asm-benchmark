/* spark_weno: WENO5 reconstruction
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * Args (SysV AMD64):
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */
    .text
    .globl spark_weno
    .type spark_weno,@function

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* save smalldens/smallpres on stack */
    subq    $32, %rsp
    movsd   %xmm0, 0(%rsp)   /* smalldens */
    movsd   %xmm1, 8(%rsp)   /* smallpres */

    movq    %rdi, %r15       /* n */
    movq    %rsi, %r14       /* q */
    movq    %rdx, %r13       /* flat */
    movq    %rcx, %r12       /* qm */
    movq    %r8,  %rbp       /* qp */

    xorq    %rbx, %rbx       /* i = 0 */

.Lloop_i:
    cmpq    %r15, %rbx
    jge     .Lloop_done

    /* load f = flat[i] */
    movsd   (%r13, %rbx, 8), %xmm15   /* f */

    /* compute base cell pointer for s2 = Q(i,0): offset = 7*(i+2)*8 */
    movq    %rbx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax      /* byte offset of cell i+2 (i.e. index i, G=2) */
    leaq    (%r14, %rax), %r9    /* r9 -> &Q(i,0) i.e. s2 base */
    /* s0 base = r9 - 2*56, s1 base = r9-56, s3 = r9+56, s4=r9+112 */

    xorl    %r10d, %r10d    /* v = 0 */

.Lloop_v:
    cmpl    $7, %r10d
    jge     .Lv_done

    movslq  %r10d, %rax
    leaq    (%rax,%rax,8), %rdx   /* v*9... not needed; just use *8 */
    /* offset in bytes for element v in a cell = v*8 */
    movq    %r10, %rax
    shlq    $3, %rax             /* rax = v*8 */

    movsd   -112(%r9,%rax), %xmm0   /* s0 */
    movsd   -56(%r9,%rax), %xmm1    /* s1 */
    movsd   (%r9,%rax), %xmm2       /* s2 */
    movsd   56(%r9,%rax), %xmm3     /* s3 */
    movsd   112(%r9,%rax), %xmm4    /* s4 */

    /* --- b1 --- */
    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6         /* 2*s1 */
    subsd   %xmm6, %xmm5         /* s0-2*s1 */
    addsd   %xmm2, %xmm5         /* t */
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc4(%rip), %xmm6    /* 4*s1 */
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7         /* s0-4*s1 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6    /* 3*s2 */
    addsd   %xmm6, %xmm7         /* u */
    /* b1 = 13/12*t*t + 0.25*u*u */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   .Lc025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm8         /* b1 in xmm8 */

    /* --- b2 --- */
    /* t = s1 - 2*s2 + s3 */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    /* u = s1 - s3 */
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   .Lc025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm9         /* b2 */

    /* --- b3 --- */
    /* t = s2 - 2*s3 + s4 */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    /* u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10        /* b3 */

    /* tau = |b1 - b3| */
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labs_mask(%rip), %xmm11   /* tau */

    /* b1 = 1 + tau/(b1+eps) */
    movsd   %xmm8, %xmm5
    addsd   .Leps(%rip), %xmm5
    movsd   %xmm11, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, %xmm8         /* new b1 */

    movsd   %xmm9, %xmm5
    addsd   .Leps(%rip), %xmm5
    movsd   %xmm11, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, %xmm9         /* new b2 */

    movsd   %xmm10, %xmm5
    addsd   .Leps(%rip), %xmm5
    movsd   %xmm11, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, %xmm10        /* new b3 */

    /* ---- up (plus) ---- */
    movsd   %xmm8, %xmm12
    mulsd   .Lc01(%rip), %xmm12  /* a1 = 0.1*b1 */
    movsd   %xmm9, %xmm13
    mulsd   .Lc06(%rip), %xmm13  /* a2 = 0.6*b2 */
    movsd   %xmm10, %xmm14
    mulsd   .Lc03(%rip), %xmm14  /* a3 = 0.3*b3 */

    movsd   %xmm12, %xmm5
    addsd   %xmm13, %xmm5
    addsd   %xmm14, %xmm5
    movsd   .Lone(%rip), %xmm6
    divsd   %xmm5, %xmm6         /* inv */

    /* poly1 = 2/6*s0 -7/6*s1 + 11/6*s2 */
    movsd   %xmm0, %xmm5
    mulsd   .Lp1_0(%rip), %xmm5
    movsd   %xmm1, %xmm7
    mulsd   .Lp1_1(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .Lp1_2(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm12        /* inv*a1 */
    mulsd   %xmm12, %xmm5        /* term1 */
    movsd   %xmm5, %xmm15_save_dummy_unused   /* placeholder, replaced below */

    /* we need xmm15 for f; use another register set carefully. Use xmm3-sources
       already loaded as s3,s4 in xmm3/xmm4 still fine; keep accumulation in xmm5 chain. */

    /* restart accumulation properly to avoid clobbering f (xmm15) */
    /* term1 computed in xmm5 above using inv*a1 (xmm12) */
    movsd   %xmm5, %xmm11        /* up_acc = term1 */

    /* poly2 = -1/6*s1 +5/6*s2 +2/6*s3 */
    movsd   %xmm1, %xmm5
    mulsd   .Lp2_0(%rip), %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .Lp2_1(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm3, %xmm7
    mulsd   .Lp2_2(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm13         /* inv*a2 */
    mulsd   %xmm13, %xmm5
    addsd   %xmm5, %xmm11

    /* poly3 = 2/6*s2 +5/6*s3 -1/6*s4 */
    movsd   %xmm2, %xmm5
    mulsd   .Lp3_0(%rip), %xmm5
    movsd   %xmm3, %xmm7
    mulsd   .Lp3_1(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm4, %xmm7
    mulsd   .Lp3_2(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm14         /* inv*a3 */
    mulsd   %xmm14, %xmm5
    addsd   %xmm5, %xmm11         /* up (raw) in xmm11 */

    /* up = f*up + (1-f)*s2 */
    movsd   %xmm11, %xmm5
    mulsd   %xmm15, %xmm5         /* f*up */
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm15, %xmm7         /* 1-f */
    mulsd   %xmm2, %xmm7          /* (1-f)*s2 */
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm11         /* final up */

    /* ---- um (minus) ---- */
    movsd   %xmm8, %xmm12
    mulsd   .Lc03(%rip), %xmm12   /* a1 = 0.3*b1 */
    movsd   %xmm9, %xmm13
    mulsd   .Lc06(%rip), %xmm13   /* a2 = 0.6*b2 */
    movsd   %xmm10, %xmm14
    mulsd   .Lc01(%rip), %xmm14   /* a3 = 0.1*b3 */

    movsd   %xmm12, %xmm5
    addsd   %xmm13, %xmm5
    addsd   %xmm14, %xmm5
    movsd   .Lone(%rip), %xmm6
    divsd   %xmm5, %xmm6          /* inv */

    /* poly1m = -1/6*s0 +5/6*s1 +2/6*s2 */
    movsd   %xmm0, %xmm5
    mulsd   .Lm1_0(%rip), %xmm5
    movsd   %xmm1, %xmm7
    mulsd   .Lm1_1(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .Lm1_2(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm12
    mulsd   %xmm12, %xmm5
    movsd   %xmm5, %xmm10         /* reuse xmm10 (b3 no longer needed) as um_acc */

    /* poly2m = 2/6*s1 +5/6*s2 -1/6*s3 */
    movsd   %xmm1, %xmm5
    mulsd   .Lm2_0(%rip), %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .Lm2_1(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm3, %xmm7
    mulsd   .Lm2_2(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm13
    mulsd   %xmm13, %xmm5
    addsd   %xmm5, %xmm10

    /* poly3m = 11/6*s2 -7/6*s3 +2/6*s4 */
    movsd   %xmm2, %xmm5
    mulsd   .Lm3_0(%rip), %xmm5
    movsd   %xmm3, %xmm7
    mulsd   .Lm3_1(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm4, %xmm7
    mulsd   .Lm3_2(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm14
    mulsd   %xmm14, %xmm5
    addsd   %xmm5, %xmm10          /* um raw in xmm10 */

    /* um = f*um + (1-f)*s2 */
    movsd   %xmm10, %xmm5
    mulsd   %xmm15, %xmm5
    movsd   .Lone(%rip), %xmm7
    subsd   %xmm15, %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm10          /* final um */

    /* condition: (up - s2)*(s2 - um) <= 0 -> up=s2, um=s2 */
    movsd   %xmm11, %xmm5
    subsd   %xmm2, %xmm5           /* up - s2 */
    movsd   %xmm2, %xmm6
    subsd   %xmm10, %xmm6          /* s2 - um */
    mulsd   %xmm6, %xmm5           /* product */
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5           /* compare product vs 0 */
    ja      .Lskip_clip            /* product > 0 -> keep */
    movsd   %xmm2, %xmm11
    movsd   %xmm2, %xmm10
.Lskip_clip:

    /* store qp[7*i+v] = up ; qm[7*i+v] = um */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax       /* byte offset 7*i*8 */
    movq    %r10, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax            /* offset + v*8 */
    movsd   %xmm11, (%rbp, %rax)
    movsd   %xmm10, (%r12, %rax)

    incl    %r10d
    jmp     .Lloop_v

.Lv_done:
    /* clamp density/pressure */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax       /* byte offset of cell i, v=0 */

    movsd   0(%rsp), %xmm0        /* smalldens */
    movsd   8(%rsp), %xmm1        /* smallpres */

    /* qp DENS (offset+0) */
    movsd   (%rbp, %rax), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbp, %rax)

    /* qp PRES (offset+32) */
    movsd   32(%rbp, %rax), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rbp, %rax)

    /* qm DENS */
    movsd   (%r12, %rax), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r12, %rax)

    /* qm PRES */
    movsd   32(%r12, %rax), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r12, %rax)

    incq    %rbx
    jmp     .Lloop_i

.Lloop_done:
    addq    $32, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Lone:      .double 1.0
.Lc4:       .double 4.0
.Lc3:       .double 3.0
.Lc1312:    .double 1.0833333333333333
.Lc025:     .double 0.25
.Lc01:      .double 0.1
.Lc06:      .double 0.6
.Lc03:      .double 0.3
.Leps:      .double 1e-36

.Lp1_0:     .double 0.3333333333333333   /* 2/6 */
.Lp1_1:     .double -1.1666666666666667  /* -7/6 */
.Lp1_2:     .double 1.8333333333333333   /* 11/6 */

.Lp2_0:     .double -0.16666666666666666 /* -1/6 */
.Lp2_1:     .double 0.8333333333333334   /* 5/6 */
.Lp2_2:     .double 0.3333333333333333   /* 2/6 */

.Lp3_0:     .double 0.3333333333333333   /* 2/6 */
.Lp3_1:     .double 0.8333333333333334   /* 5/6 */
.Lp3_2:     .double -0.16666666666666666 /* -1/6 */

.Lm1_0:     .double -0.16666666666666666 /* -1/6 */
.Lm1_1:     .double 0.8333333333333334   /* 5/6 */
.Lm1_2:     .double 0.3333333333333333   /* 2/6 */

.Lm2_0:     .double 0.3333333333333333   /* 2/6 */
.Lm2_1:     .double 0.8333333333333334   /* 5/6 */
.Lm2_2:     .double -0.16666666666666666 /* -1/6 */

.Lm3_0:     .double 1.8333333333333333   /* 11/6 */
.Lm3_1:     .double -1.1666666666666667  /* -7/6 */
.Lm3_2:     .double 0.3333333333333333   /* 2/6 */

    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

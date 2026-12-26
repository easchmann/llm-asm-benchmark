/* ni_faceflux: x86-64 SysV implementation
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * Persistent (callee-preserved) register usage across the whole function:
 *   r12 = q
 *   r13 = shock
 *   r14 = flux
 *   rbx = n
 *   r15 = hybrid
 *   rbp = frame_base (pointer to our scratch stack area, fixed for the
 *         whole function body)
 *   r9  = c (loop variable, signed long)
 *
 * All other integer registers (rax,rcx,rdx,rsi,rdi,r8,r10,r11) and all
 * xmm registers are used freely as scratch inside the loop body.
 */

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
const_3:        .double 3.0
const_4:        .double 4.0
const_5:        .double 5.0
const_6:        .double 6.0
const_7:        .double 7.0
const_11:       .double 11.0
const_13_12:    .double 1.0833333333333333
const_quarter:  .double 0.25
const_eps36:    .double 1e-36
const_0_1:      .double 0.1
const_0_3:      .double 0.3
const_0_6:      .double 0.6
const_one:      .double 1.0
const_half:     .double 0.5
const_0_85:     .double 0.85
const_0_10:     .double 0.10
const_0_75:     .double 0.75
const_0_50:     .double 0.50
const_1e_99:    .double 1e-99

        .text
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx      /* n */
        mov     %rsi, %r12      /* q */
        mov     %rdx, %r13      /* shock */
        mov     %rcx, %r15      /* hybrid */
        mov     %r8,  %r14      /* flux */

        sub     $480, %rsp
        mov     %rsp, %rbp

        movsd   %xmm0, 0(%rbp)    /* tiny */
        movsd   %xmm1, 8(%rbp)    /* smalldens */
        movsd   %xmm2, 16(%rbp)   /* smallpres */
        movsd   %xmm3, 24(%rbp)   /* cvisc */

        mov     $-1, %r9          /* c = -1 */

.Lloop:
        cmp     %rbx, %r9
        jg      .Lloop_end

        /* r10 = p0 = &Q(c-2,0) = q + (c+1)*56 */
        lea     1(%r9), %rax
        imul    $56, %rax
        lea     (%r12,%rax), %r10

        /* ---------------- flattening ---------------- */
        movsd   200(%r10), %xmm0      /* Q(i+1,PRES) */
        subsd   88(%r10), %xmm0        /* dp */
        movsd   256(%r10), %xmm1          /* Q(i+2,PRES) */
        subsd   32(%r10), %xmm1             /* dp2 */
        andpd   abs_mask(%rip), %xmm0
        andpd   abs_mask(%rip), %xmm1
        movsd   %xmm1, %xmm2
        maxsd   const_1e_99(%rip), %xmm2
        movsd   %xmm0, %xmm4            /* save dp */
        divsd   %xmm2, %xmm0              /* b */
        movsd   const_0_85(%rip), %xmm1
        subsd   %xmm0, %xmm1
        divsd   const_0_10(%rip), %xmm1
        minsd   const_one(%rip), %xmm1
        xorpd   %xmm2, %xmm2
        maxsd   %xmm2, %xmm1               /* a */
        movsd   152(%r10), %xmm2
        mulsd   144(%r10), %xmm2
        movsd   %xmm4, %xmm3
        divsd   %xmm2, %xmm3                /* z */
        movsd   176(%r10), %xmm5
        movsd   120(%r10), %xmm6
        movsd   const_one(%rip), %xmm7
        comisd  %xmm6, %xmm5
        jb      .Lflat_cond
        jmp     .Lflat_done
.Lflat_cond:
        movsd   const_0_75(%rip), %xmm2
        subsd   %xmm3, %xmm2
        divsd   const_0_50(%rip), %xmm2
        minsd   const_one(%rip), %xmm2
        movsd   %xmm1, %xmm7
        maxsd   %xmm2, %xmm7
.Lflat_done:
        minsd   const_one(%rip), %xmm7
        movsd   %xmm7, 200(%rbp)

        /* ---------------- reconstruct ---------------- */
.irp VOFF,0,8,16,24,32,40,48
        movsd   \VOFF(%r10), %xmm0
        movsd   56+\VOFF(%r10), %xmm1
        movsd   112+\VOFF(%r10), %xmm2
        movsd   168+\VOFF(%r10), %xmm3
        movsd   224+\VOFF(%r10), %xmm4

        /* cp1 */
        movsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm1, %xmm11
        mulsd   const_7(%rip), %xmm11
        subsd   %xmm11, %xmm5
        movsd   %xmm2, %xmm11
        mulsd   const_11(%rip), %xmm11
        addsd   %xmm11, %xmm5
        divsd   const_6(%rip), %xmm5

        /* cp2 */
        movsd   %xmm2, %xmm6
        mulsd   const_5(%rip), %xmm6
        subsd   %xmm1, %xmm6
        movsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm6
        divsd   const_6(%rip), %xmm6

        /* cp3 */
        movsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm7
        movsd   %xmm3, %xmm11
        mulsd   const_5(%rip), %xmm11
        addsd   %xmm11, %xmm7
        subsd   %xmm4, %xmm7
        divsd   const_6(%rip), %xmm7

        /* cm1 */
        movsd   %xmm1, %xmm8
        mulsd   const_5(%rip), %xmm8
        subsd   %xmm0, %xmm8
        movsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm8
        divsd   const_6(%rip), %xmm8

        /* cm2 */
        movsd   %xmm1, %xmm9
        addsd   %xmm9, %xmm9
        movsd   %xmm2, %xmm11
        mulsd   const_5(%rip), %xmm11
        addsd   %xmm11, %xmm9
        subsd   %xmm3, %xmm9
        divsd   const_6(%rip), %xmm9

        /* cm3 */
        movsd   %xmm2, %xmm10
        mulsd   const_11(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   const_7(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        divsd   const_6(%rip), %xmm10

        /* b1 */
        movsd   %xmm1, %xmm11
        addsd   %xmm11, %xmm11
        movsd   %xmm0, %xmm13
        subsd   %xmm11, %xmm13
        addsd   %xmm2, %xmm13
        movsd   %xmm1, %xmm11
        mulsd   const_4(%rip), %xmm11
        movsd   %xmm0, %xmm12
        subsd   %xmm11, %xmm12
        movsd   %xmm2, %xmm11
        mulsd   const_3(%rip), %xmm11
        addsd   %xmm11, %xmm12
        mulsd   %xmm13, %xmm13
        mulsd   const_13_12(%rip), %xmm13
        mulsd   %xmm12, %xmm12
        mulsd   const_quarter(%rip), %xmm12
        addsd   %xmm12, %xmm13

        /* b2 */
        movsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm11
        movsd   %xmm1, %xmm14
        subsd   %xmm11, %xmm14
        addsd   %xmm3, %xmm14
        movsd   %xmm1, %xmm11
        subsd   %xmm3, %xmm11
        mulsd   %xmm14, %xmm14
        mulsd   const_13_12(%rip), %xmm14
        mulsd   %xmm11, %xmm11
        mulsd   const_quarter(%rip), %xmm11
        addsd   %xmm11, %xmm14

        /* b3 */
        movsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm11
        movsd   %xmm2, %xmm15
        subsd   %xmm11, %xmm15
        addsd   %xmm4, %xmm15
        movsd   %xmm2, %xmm11
        mulsd   const_3(%rip), %xmm11
        movsd   %xmm3, %xmm12
        mulsd   const_4(%rip), %xmm12
        subsd   %xmm12, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm15, %xmm15
        mulsd   const_13_12(%rip), %xmm15
        mulsd   %xmm11, %xmm11
        mulsd   const_quarter(%rip), %xmm11
        addsd   %xmm11, %xmm15

        /* tau and weno weights */
        movsd   %xmm13, %xmm0
        subsd   %xmm15, %xmm0
        andpd   abs_mask(%rip), %xmm0

        movsd   %xmm13, %xmm1
        addsd   const_eps36(%rip), %xmm1
        movsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        addsd   const_one(%rip), %xmm3
        movsd   %xmm3, %xmm13

        movsd   %xmm14, %xmm1
        addsd   const_eps36(%rip), %xmm1
        movsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        addsd   const_one(%rip), %xmm3
        movsd   %xmm3, %xmm14

        movsd   %xmm15, %xmm1
        addsd   const_eps36(%rip), %xmm1
        movsd   %xmm0, %xmm3
        divsd   %xmm1, %xmm3
        addsd   const_one(%rip), %xmm3
        movsd   %xmm3, %xmm15

        /* up */
        movsd   %xmm13, %xmm0
        mulsd   const_0_1(%rip), %xmm0
        movsd   %xmm14, %xmm1
        mulsd   const_0_6(%rip), %xmm1
        movsd   %xmm15, %xmm3
        mulsd   const_0_3(%rip), %xmm3
        movsd   %xmm0, %xmm4
        addsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4
        mulsd   %xmm5, %xmm0
        mulsd   %xmm6, %xmm1
        mulsd   %xmm7, %xmm3
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, %xmm11          /* up */

        /* um */
        movsd   %xmm13, %xmm0
        mulsd   const_0_3(%rip), %xmm0
        movsd   %xmm14, %xmm1
        mulsd   const_0_6(%rip), %xmm1
        movsd   %xmm15, %xmm3
        mulsd   const_0_1(%rip), %xmm3
        movsd   %xmm0, %xmm4
        addsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4
        mulsd   %xmm8, %xmm0
        mulsd   %xmm9, %xmm1
        mulsd   %xmm10, %xmm3
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm0
        divsd   %xmm4, %xmm0           /* um */

        movsd   200(%rbp), %xmm1       /* f */
        movsd   const_one(%rip), %xmm3
        subsd   %xmm1, %xmm3             /* 1-f */

        movsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm2, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm4             /* um_final */

        movsd   %xmm11, %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm2, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm0              /* up_final */

        movsd   %xmm0, %xmm1
        subsd   %xmm2, %xmm1
        movsd   %xmm2, %xmm3
        subsd   %xmm4, %xmm3
        mulsd   %xmm3, %xmm1
        xorpd   %xmm3, %xmm3
        comisd  %xmm3, %xmm1
        jbe     .Lrec_clamp_\VOFF
        jmp     .Lrec_store_\VOFF
.Lrec_clamp_\VOFF:
        movsd   %xmm2, %xmm4
        movsd   %xmm2, %xmm0
.Lrec_store_\VOFF:
        movsd   %xmm4, 88+\VOFF(%rbp)
        movsd   %xmm0, 144+\VOFF(%rbp)
.endr

        /* clamp DENS/PRES */
        movsd   88(%rbp), %xmm0
        movsd   8(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 88(%rbp)

        movsd   120(%rbp), %xmm0
        movsd   16(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 120(%rbp)

        movsd   144(%rbp), %xmm0
        movsd   8(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 144(%rbp)

        movsd   176(%rbp), %xmm0
        movsd   16(%rbp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 176(%rbp)

        /* ---------------- riemann + viscosity (c>=0) ---------------- */
        cmp     $0, %r9
        jl      .Lskip_riemann

        mov     %r9, %rax
        imul    $40, %rax
        lea     (%r14,%rax), %r11

        xor     %r8d, %r8d
        test    %r15, %r15
        jz      .Lhll_skip
        mov     (%r13,%r9,8), %rax
        test    %rax, %rax
        jnz     .Lhll_set
        mov     8(%r13,%r9,8), %rax
        test    %rax, %rax
        jz      .Lhll_skip
.Lhll_set:
        mov     $1, %r8
.Lhll_skip:

        movsd   32(%rbp), %xmm0
        movsd   88(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   64(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   120(%rbp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   0(%rbp), %xmm1
        comisd  %xmm1, %xmm0
        jb      .Lriemann_zero

        movsd   72(%rbp), %xmm2
        mulsd   64(%rbp), %xmm2
        divsd   32(%rbp), %xmm2
        sqrtsd  %xmm2, %xmm2
        movsd   128(%rbp), %xmm3
        mulsd   120(%rbp), %xmm3
        divsd   88(%rbp), %xmm3
        sqrtsd  %xmm3, %xmm3

        movsd   40(%rbp), %xmm4
        subsd   %xmm2, %xmm4
        movsd   96(%rbp), %xmm5
        subsd   %xmm3, %xmm5
        minsd   %xmm5, %xmm4
        movsd   %xmm4, 208(%rbp)

        movsd   40(%rbp), %xmm4
        addsd   %xmm2, %xmm4
        movsd   96(%rbp), %xmm5
        addsd   %xmm3, %xmm5
        maxsd   %xmm5, %xmm4
        movsd   %xmm4, 216(%rbp)

        /* cons(L) -> UL */
        movsd   32(%rbp), %xmm0
        movsd   %xmm0, 240(%rbp)
        movsd   40(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 248(%rbp)
        movsd   48(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 256(%rbp)
        movsd   56(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 264(%rbp)
        movsd   40(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   48(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   56(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   const_half(%rip), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   80(%rbp), %xmm1
        movsd   %xmm1, 272(%rbp)

        /* cons(R) -> UR */
        movsd   88(%rbp), %xmm0
        movsd   %xmm0, 280(%rbp)
        movsd   96(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 288(%rbp)
        movsd   104(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 296(%rbp)
        movsd   112(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 304(%rbp)
        movsd   96(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   104(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   112(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   const_half(%rip), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   136(%rbp), %xmm1
        movsd   %xmm1, 312(%rbp)

        /* phys(L) -> FL */
        movsd   40(%rbp), %xmm0
        movsd   240(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 320(%rbp)
        movsd   248(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   64(%rbp), %xmm1
        movsd   %xmm1, 328(%rbp)
        movsd   256(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 336(%rbp)
        movsd   264(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 344(%rbp)
        movsd   272(%rbp), %xmm1
        addsd   64(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 352(%rbp)

        /* phys(R) -> FR */
        movsd   96(%rbp), %xmm0
        movsd   280(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 360(%rbp)
        movsd   288(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   120(%rbp), %xmm1
        movsd   %xmm1, 368(%rbp)
        movsd   296(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 376(%rbp)
        movsd   304(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 384(%rbp)
        movsd   312(%rbp), %xmm1
        addsd   120(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, 392(%rbp)

        test    %r8, %r8
        jnz     .Lriemann_hll
        jmp     .Lriemann_exact

.Lriemann_hll:
        xorpd   %xmm0, %xmm0
        movsd   208(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        ja      .Lset_F_fl
        movsd   216(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jb      .Lset_F_fr

        movsd   216(%rbp), %xmm1
        movsd   208(%rbp), %xmm6
        movsd   %xmm1, %xmm2
        subsd   %xmm6, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   %xmm6, %xmm3
.irp FOFF,0,8,16,24,32
        movsd   320+\FOFF(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   360+\FOFF(%rbp), %xmm5
        mulsd   %xmm6, %xmm5
        subsd   %xmm5, %xmm4
        movsd   280+\FOFF(%rbp), %xmm5
        subsd   240+\FOFF(%rbp), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, \FOFF(%r11)
.endr
        jmp     .Lriemann_store_done

.Lriemann_exact:
        xorpd   %xmm0, %xmm0
        movsd   208(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jae     .Lset_F_fl
        movsd   216(%rbp), %xmm1
        comisd  %xmm0, %xmm1
        jb      .Lset_F_fr

        movsd   208(%rbp), %xmm6
        movsd   %xmm6, %xmm2
        subsd   40(%rbp), %xmm2
        mulsd   32(%rbp), %xmm2
        movsd   216(%rbp), %xmm1
        movsd   %xmm1, %xmm3
        subsd   96(%rbp), %xmm3
        mulsd   88(%rbp), %xmm3

        movsd   %xmm3, %xmm4
        mulsd   96(%rbp), %xmm4
        movsd   %xmm2, %xmm5
        mulsd   40(%rbp), %xmm5
        subsd   %xmm5, %xmm4
        addsd   64(%rbp), %xmm4
        subsd   120(%rbp), %xmm4
        movsd   %xmm3, %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm5, %xmm4
        movsd   %xmm4, 224(%rbp)

        movsd   %xmm4, %xmm5
        subsd   40(%rbp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   64(%rbp), %xmm5
        movsd   %xmm5, 232(%rbp)

        xorpd   %xmm0, %xmm0
        comisd  %xmm0, %xmm4
        jae     .Lstar_left
        jmp     .Lstar_right

.Lset_F_fl:
        movsd   320(%rbp), %xmm0
        movsd   %xmm0, 0(%r11)
        movsd   328(%rbp), %xmm0
        movsd   %xmm0, 8(%r11)
        movsd   336(%rbp), %xmm0
        movsd   %xmm0, 16(%r11)
        movsd   344(%rbp), %xmm0
        movsd   %xmm0, 24(%r11)
        movsd   352(%rbp), %xmm0
        movsd   %xmm0, 32(%r11)
        jmp     .Lriemann_store_done

.Lset_F_fr:
        movsd   360(%rbp), %xmm0
        movsd   %xmm0, 0(%r11)
        movsd   368(%rbp), %xmm0
        movsd   %xmm0, 8(%r11)
        movsd   376(%rbp), %xmm0
        movsd   %xmm0, 16(%r11)
        movsd   384(%rbp), %xmm0
        movsd   %xmm0, 24(%r11)
        movsd   392(%rbp), %xmm0
        movsd   %xmm0, 32(%r11)
        jmp     .Lriemann_store_done

.Lstar_left:
        movsd   208(%rbp), %xmm0
        movsd   40(%rbp), %xmm2
        movsd   %xmm0, %xmm3
        subsd   %xmm2, %xmm3
        movsd   224(%rbp), %xmm4
        movsd   %xmm0, %xmm7
        subsd   %xmm4, %xmm7
        movsd   32(%rbp), %xmm8
        mulsd   %xmm3, %xmm8
        divsd   %xmm7, %xmm8
        movsd   256(%rbp), %xmm9
        mulsd   %xmm3, %xmm9
        divsd   %xmm7, %xmm9
        movsd   264(%rbp), %xmm10
        mulsd   %xmm3, %xmm10
        divsd   %xmm7, %xmm10
        movsd   %xmm8, %xmm11
        mulsd   %xmm4, %xmm11
        movsd   272(%rbp), %xmm12
        mulsd   %xmm3, %xmm12
        movsd   232(%rbp), %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm12
        movsd   64(%rbp), %xmm13
        mulsd   %xmm2, %xmm13
        subsd   %xmm13, %xmm12
        divsd   %xmm7, %xmm12

        movsd   %xmm8, %xmm13
        subsd   240(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   320(%rbp), %xmm13
        movsd   %xmm13, 0(%r11)

        movsd   %xmm11, %xmm13
        subsd   248(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   328(%rbp), %xmm13
        movsd   %xmm13, 8(%r11)

        movsd   %xmm9, %xmm13
        subsd   256(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   336(%rbp), %xmm13
        movsd   %xmm13, 16(%r11)

        movsd   %xmm10, %xmm13
        subsd   264(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   344(%rbp), %xmm13
        movsd   %xmm13, 24(%r11)

        movsd   %xmm12, %xmm13
        subsd   272(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   352(%rbp), %xmm13
        movsd   %xmm13, 32(%r11)
        jmp     .Lriemann_store_done

.Lstar_right:
        movsd   216(%rbp), %xmm0
        movsd   96(%rbp), %xmm2
        movsd   %xmm0, %xmm3
        subsd   %xmm2, %xmm3
        movsd   224(%rbp), %xmm4
        movsd   %xmm0, %xmm7
        subsd   %xmm4, %xmm7
        movsd   88(%rbp), %xmm8
        mulsd   %xmm3, %xmm8
        divsd   %xmm7, %xmm8
        movsd   296(%rbp), %xmm9
        mulsd   %xmm3, %xmm9
        divsd   %xmm7, %xmm9
        movsd   304(%rbp), %xmm10
        mulsd   %xmm3, %xmm10
        divsd   %xmm7, %xmm10
        movsd   %xmm8, %xmm11
        mulsd   %xmm4, %xmm11
        movsd   312(%rbp), %xmm12
        mulsd   %xmm3, %xmm12
        movsd   232(%rbp), %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm12
        movsd   120(%rbp), %xmm13
        mulsd   %xmm2, %xmm13
        subsd   %xmm13, %xmm12
        divsd   %xmm7, %xmm12

        movsd   %xmm8, %xmm13
        subsd   280(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   360(%rbp), %xmm13
        movsd   %xmm13, 0(%r11)

        movsd   %xmm11, %xmm13
        subsd   288(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   368(%rbp), %xmm13
        movsd   %xmm13, 8(%r11)

        movsd   %xmm9, %xmm13
        subsd   296(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   376(%rbp), %xmm13
        movsd   %xmm13, 16(%r11)

        movsd   %xmm10, %xmm13
        subsd   304(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   384(%rbp), %xmm13
        movsd   %xmm13, 24(%r11)

        movsd   %xmm12, %xmm13
        subsd   312(%rbp), %xmm13
        mulsd   %xmm0, %xmm13
        addsd   392(%rbp), %xmm13
        movsd   %xmm13, 32(%r11)
        jmp     .Lriemann_store_done

.Lriemann_zero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r11)
        movsd   %xmm0, 8(%r11)
        movsd   %xmm0, 16(%r11)
        movsd   %xmm0, 24(%r11)
        movsd   %xmm0, 32(%r11)

.Lriemann_store_done:
        movsd   24(%rbp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        je      .Lvisc_skip

        movsd   64(%r10), %xmm2
        subsd   120(%r10), %xmm2
        xorpd   %xmm3, %xmm3
        maxsd   %xmm3, %xmm2
        mulsd   24(%rbp), %xmm2

        movsd   56(%r10), %xmm4
        movsd   %xmm4, 400(%rbp)
        movsd   64(%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, 408(%rbp)
        movsd   72(%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, 416(%rbp)
        movsd   80(%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, 424(%rbp)
        movsd   64(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   72(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   80(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   const_half(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   104(%r10), %xmm5
        movsd   %xmm5, 432(%rbp)

        movsd   112(%r10), %xmm4
        movsd   %xmm4, 440(%rbp)
        movsd   120(%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, 448(%rbp)
        movsd   128(%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, 456(%rbp)
        movsd   136(%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   %xmm5, 464(%rbp)
        movsd   120(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        movsd   128(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movsd   136(%r10), %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   const_half(%rip), %xmm5
        mulsd   %xmm4, %xmm5
        addsd   160(%r10), %xmm5
        movsd   %xmm5, 472(%rbp)

.irp FOFF,0,8,16,24,32
        movsd   400+\FOFF(%rbp), %xmm3
        subsd   440+\FOFF(%rbp), %xmm3
        mulsd   %xmm2, %xmm3
        addsd   \FOFF(%r11), %xmm3
        movsd   %xmm3, \FOFF(%r11)
.endr
.Lvisc_skip:

.Lskip_riemann:
        /* prevp = qp */
.irp CVOFF,0,8,16,24,32,40,48
        movsd   144+\CVOFF(%rbp), %xmm0
        movsd   %xmm0, 32+\CVOFF(%rbp)
.endr

        inc     %r9
        jmp     .Lloop

.Lloop_end:
        add     $480, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size ni_faceflux, .-ni_faceflux

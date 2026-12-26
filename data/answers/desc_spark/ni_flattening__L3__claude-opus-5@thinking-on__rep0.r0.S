/* ni_flattening: flattening coefficients for a 7-variable primitive state array
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *   n    -> %rdi
 *   q    -> %rsi   (cells -2 .. n+1, 7 doubles each)
 *   flat -> %rdx   (n doubles)
 *
 * field layout per cell: 0 rho, 1 vx, 2 vy, 3 vz, 4 p, 5 gamma, 6 eint
 *
 * call-id: 382225
 */

        .section .rodata
        .align 32
.LC_abs:        .quad   0x7fffffffffffffff
.LC_one:        .double 1.0
.LC_tiny:       .double 1e-99
.LC_085:        .double 0.85
.LC_010:        .double 0.10
.LC_075:        .double 0.75

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    112(%rsi), %r8          /* base of cell 0 = q + 56*(0+2) */
        movq    %rdi, %rcx

        vbroadcastsd .LC_abs(%rip),  %ymm15     /* |x| mask      */
        vbroadcastsd .LC_one(%rip),  %ymm14     /* 1.0           */
        vbroadcastsd .LC_tiny(%rip), %ymm13     /* 1e-99         */
        vbroadcastsd .LC_085(%rip),  %ymm12     /* 0.85          */
        vbroadcastsd .LC_010(%rip),  %ymm11     /* 0.10          */
        vbroadcastsd .LC_075(%rip),  %ymm10     /* 0.75          */

        cmpq    $4, %rcx
        jb      .Ltail

/* ------------------------------------------------------------------ */
/* main loop: 4 cells at a time                                        */
/* ------------------------------------------------------------------ */
        .align  16
.Lloop4:
        /* pressure pairs (field offset 32), cells i-2 .. i+5 */
        vmovsd  -80(%r8), %xmm0
        vmovhpd -24(%r8), %xmm0, %xmm0          /* [p-2, p-1] */
        vmovsd   32(%r8), %xmm1
        vmovhpd  88(%r8), %xmm1, %xmm1          /* [p0 , p1 ] */
        vmovsd  144(%r8), %xmm2
        vmovhpd 200(%r8), %xmm2, %xmm2          /* [p2 , p3 ] */
        vmovsd  256(%r8), %xmm3
        vmovhpd 312(%r8), %xmm3, %xmm3          /* [p4 , p5 ] */

        vshufpd $1, %xmm1, %xmm0, %xmm4         /* [p-1, p0 ] */
        vshufpd $1, %xmm2, %xmm1, %xmm5         /* [p1 , p2 ] */
        vshufpd $1, %xmm3, %xmm2, %xmm6         /* [p3 , p4 ] */

        vinsertf128 $1, %xmm1, %ymm0, %ymm7     /* W0 = p(i-2) window */
        vinsertf128 $1, %xmm2, %ymm1, %ymm8     /* W2 = p(i)   window */
        vinsertf128 $1, %xmm3, %ymm2, %ymm9     /* W4 = p(i+2) window */
        vinsertf128 $1, %xmm6, %ymm5, %ymm6     /* W3 = p(i+1) window */
        vinsertf128 $1, %xmm5, %ymm4, %ymm4     /* W1 = p(i-1) window */

        /* d = |p(i+1) - p(i-1)| */
        vsubpd  %ymm4, %ymm6, %ymm0
        vandpd  %ymm15, %ymm0, %ymm0

        /* den = max(|p(i+2) - p(i-2)|, 1e-99) ; b = d/den */
        vsubpd  %ymm7, %ymm9, %ymm1
        vandpd  %ymm15, %ymm1, %ymm1
        vmaxpd  %ymm13, %ymm1, %ymm1
        vdivpd  %ymm1, %ymm0, %ymm2             /* b */

        /* z = d / (gamma(i) * p(i)) ; gamma at field offset 40 */
        vmovsd   40(%r8), %xmm3
        vmovhpd  96(%r8), %xmm3, %xmm3
        vmovsd  152(%r8), %xmm5
        vmovhpd 208(%r8), %xmm5, %xmm5
        vinsertf128 $1, %xmm5, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm3, %ymm3
        vdivpd  %ymm3, %ymm0, %ymm0             /* z */

        /* t1 = clamp((0.85 - b)/0.10, 0, 1) */
        vsubpd  %ymm2, %ymm12, %ymm2
        vdivpd  %ymm11, %ymm2, %ymm2
        vxorpd  %ymm1, %ymm1, %ymm1
        vmaxpd  %ymm1, %ymm2, %ymm2
        vminpd  %ymm14, %ymm2, %ymm2

        /* t2 = min((0.75 - z)/0.50, 1) ; /0.5 == *2 (exact) */
        vsubpd  %ymm0, %ymm10, %ymm0
        vaddpd  %ymm0, %ymm0, %ymm0
        vminpd  %ymm14, %ymm0, %ymm0

        /* res = min(max(t1,t2), 1) */
        vmaxpd  %ymm0, %ymm2, %ymm2
        vminpd  %ymm14, %ymm2, %ymm2

        /* select: res if u(i+1) < u(i) else 1.0 ; vx at field offset 8 */
        vmovsd    8(%r8), %xmm3
        vmovhpd  64(%r8), %xmm3, %xmm3          /* [u0, u1] */
        vmovsd  120(%r8), %xmm5
        vmovhpd 176(%r8), %xmm5, %xmm5          /* [u2, u3] */
        vmovsd  232(%r8), %xmm6                 /* [u4,  0] */
        vshufpd $1, %xmm5, %xmm3, %xmm7         /* [u1, u2] */
        vshufpd $1, %xmm6, %xmm5, %xmm6         /* [u3, u4] */
        vinsertf128 $1, %xmm5, %ymm3, %ymm3     /* U0 = u(i)   window */
        vinsertf128 $1, %xmm6, %ymm7, %ymm7     /* U1 = u(i+1) window */
        vcmpltpd %ymm3, %ymm7, %ymm7            /* mask = U1 < U0 */
        vblendvpd %ymm7, %ymm2, %ymm14, %ymm2

        vmovupd %ymm2, (%rdx)

        addq    $224, %r8                       /* 4 cells * 56 bytes */
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop4

/* ------------------------------------------------------------------ */
/* scalar tail                                                         */
/* ------------------------------------------------------------------ */
.Ltail:
        testq   %rcx, %rcx
        je      .Ldone

        .align  16
.Lloop1:
        /* d = |p(i+1) - p(i-1)| */
        vmovsd   88(%r8), %xmm0
        vsubsd  -24(%r8), %xmm0, %xmm0
        vandpd  %xmm15, %xmm0, %xmm0

        /* den = max(|p(i+2) - p(i-2)|, 1e-99) ; b = d/den */
        vmovsd  144(%r8), %xmm1
        vsubsd  -80(%r8), %xmm1, %xmm1
        vandpd  %xmm15, %xmm1, %xmm1
        vmaxsd  %xmm13, %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2             /* b */

        /* z = d / (gamma(i)*p(i)) */
        vmovsd   32(%r8), %xmm3
        vmulsd   40(%r8), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm0             /* z */

        /* t1 */
        vsubsd  %xmm2, %xmm12, %xmm2
        vdivsd  %xmm11, %xmm2, %xmm2
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm2, %xmm2
        vminsd  %xmm14, %xmm2, %xmm2

        /* t2 */
        vsubsd  %xmm0, %xmm10, %xmm0
        vaddsd  %xmm0, %xmm0, %xmm0
        vminsd  %xmm14, %xmm0, %xmm0

        /* res */
        vmaxsd  %xmm0, %xmm2, %xmm2
        vminsd  %xmm14, %xmm2, %xmm2

        /* select */
        vmovsd   64(%r8), %xmm4
        vcmpltsd  8(%r8), %xmm4, %xmm4
        vblendvpd %xmm4, %xmm2, %xmm14, %xmm2

        vmovsd  %xmm2, (%rdx)

        addq    $56, %r8
        addq    $8, %rdx
        decq    %rcx
        jne     .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   ni_flattening, .-ni_flattening
        .section .note.GNU-stack,"",@progbits

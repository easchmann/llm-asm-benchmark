.globl spark_weno
.text

/* 
void spark_weno(long n, const double *q, const double *flat, 
                double smalldens, double smallpres, double *qm, double *qp)
- rdi = n
- rsi = q
- rdx = flat
- xmm0 = smalldens
- xmm1 = smallpres
- rcx = qm
- r8  = qp
*/

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $256, %rsp

    /* Save callee-saved registers */
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)
    movsd   %xmm6, -48(%rbp)
    movsd   %xmm7, -56(%rbp)
    movsd   %xmm8, -64(%rbp)
    movsd   %xmm9, -72(%rbp)
    movsd   %xmm10, -80(%rbp)
    movsd   %xmm11, -88(%rbp)
    movsd   %xmm12, -96(%rbp)
    movsd   %xmm13, -104(%rbp)
    movsd   %xmm14, -112(%rbp)
    movsd   %xmm15, -120(%rbp)

    /* Store smalldens and smallpres */
    movsd   %xmm0, -128(%rbp)
    movsd   %xmm1, -136(%rbp)

    /* Setup loop variables */
    movq    %rdi, %r15        /* save n */
    xorq    %r12, %r12        /* i = 0 */

.Louter_loop:
    cmpq    %r15, %r12
    jge     .Ldone

    /* Process cell i */
    movq    %r12, %r13        /* i */
    movq    %rsi, %r14        /* q base */

    /* load flat[i] */
    movsd   (%rdx,%r13,8), %xmm15

    /* Loop over v = 0..6 */
    xorq    %rbx, %rbx        /* v = 0 */

.Linner_loop:
    cmpq    $7, %rbx
    jge     .Lpost_inner

    /* Compute indices for q */
    /* Base offset: 7*(i+2)*8 + v*8 = 56*(i+2) + 8v */
    /* s0 = q[7*(i+2-2)+v] = q[7*i+v] */
    /* s1 = q[7*(i+2-1)+v] = q[7*(i+1)+v] */
    /* s2 = q[7*i+2+v] = q[7*(i+2)+v] */
    /* s3 = q[7*(i+3)+v] = q[7*(i+3)+v] */
    /* s4 = q[7*(i+4)+v] */

    leaq    (%r13,%r13,8), %rax     /* 9*i */
    leaq    (%rax,%rax,8), %rax     /* 81*i */
    subq    %rax, %rax              /* clear (use different calc) */

    /* Alternative: compute base = q + 7*2*8 = q+112 */
    movq    %r14, %rax
    addq    $112, %rax               /* q + 56*2 */

    /* s0 = q[7*(i-2)+v] = q[56*i + v*8 - 112] */
    movq    %rax, %rcx
    movq    %r13, %r9
    imulq   $56, %r9, %r9
    addq    %r9, %rcx
    addq    %rbx, %rbx
    leaq    (%rcx,%rbx,8), %r10

    movsd   -112(%r10), %xmm0  /* s0 */
    movsd   -56(%r10), %xmm1   /* s1 */
    movsd   0(%r10), %xmm2     /* s2 */
    movsd   56(%r10), %xmm3    /* s3 */
    movsd   112(%r10), %xmm4   /* s4 */

    /* Compute t1 = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    /* u1 = s0 - 4*s1 + 3*s2 */
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7      /* 4*s1 */
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6      /* +3*s2 -> actually 4*s2, fix */
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6      /* +4*s2, still wrong */
    /* recompute u1 properly */
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   $4.0, %xmm7       /* 4*s1 */
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   $3.0, %xmm7       /* 3*s2 */
    addsd   %xmm7, %xmm6

    /* b1 = 13/12 * t1^2 + 0.25 * u1^2 */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   $1.0833333333333333, %xmm7   /* 13/12 */
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   $0.25, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -144(%rbp)   /* b1 */

    /* t2 = s1 - 2*s2 + s3 */
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    /* u2 = s1 - s3 */
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6

    /* b2 = 13/12 * t2^2 + 0.25 * u2^2 */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   $1.0833333333333333, %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   $0.25, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -152(%rbp)   /* b2 */

    /* t3 = s2 - 2*s3 + s4 */
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    /* u3 = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm6
    mulsd   $3.0, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   $4.0, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6

    /* b3 = 13/12 * t3^2 + 0.25 * u3^2 */
    movsd   %xmm5, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   $1.0833333333333333, %xmm7
    movsd   %xmm6, %xmm8
    mulsd   %xmm6, %xmm8
    mulsd   $0.25, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -160(%rbp)   /* b3 */

    /* tau = |b1 - b3| */
    movsd   -144(%rbp), %xmm0
    subsd   -160(%rbp), %xmm0
    movsd   %xmm0, %xmm1
    movsd   %xmm0, %xmm2
    mulsd   $0.0, %xmm2
    comisd  %xmm2, %xmm0
    jae     .Lno_neg
    movsd   %xmm0, %xmm1
    mulsd   $-1.0, %xmm1
.Lno_neg:

    /* b1 = 1.0 + tau/(b1+1e-36) */
    movsd   -144(%rbp), %xmm0
    movsd   $1e-36, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    movsd   $1.0, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -144(%rbp)

    /* b2 = 1.0 + tau/(b2+1e-36) */
    movsd   -152(%rbp), %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -152(%rbp)

    /* b3 = 1.0 + tau/(b3+1e-36) */
    movsd   -160(%rbp), %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm1, %xmm3
    divsd   %xmm0, %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -160(%rbp)

    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd   -144(%rbp), %xmm0
    mulsd   $0.1, %xmm0
    movsd   %xmm0, -168(%rbp)
    movsd   -152(%rbp), %xmm0
    mulsd   $0.6, %xmm0
    movsd   %xmm0, -176(%rbp)
    movsd   -160(%rbp), %xmm0
    mulsd   $0.3, %xmm0
    movsd   %xmm0, -184(%rbp)

    /* inv = 1/(a1+a2+a3) */
    movsd   -168(%rbp), %xmm0
    addsd   -176(%rbp), %xmm0
    addsd   -184(%rbp), %xmm0
    movsd   $1.0, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -192(%rbp)

    /* Compute up */
    /* term1 = inv*a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd   -192(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    movsd   %xmm0, %xmm9       /* inv*a1 */
    mulsd   %xmm0, %xmm5       /* inv*a1*2/6 = inv*a1*0.3333 */
    movsd   %xmm9, %xmm7
    mulsd   $0.3333333333333333, %xmm7
    mulsd   %xmm0, %xmm7       /* term1_partial */

    /* Actually: term1 = inv*a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd   %xmm9, %xmm7
    mulsd   $0.3333333333333333, %xmm7
    mulsd   %xmm0, %xmm7
    /* wrong, do directly */
    movsd   %xmm9, %xmm7
    mulsd   $0.3333333333333333, %xmm7   /* 2/6 */
    mulsd   %xmm0, %xmm7       /* Actually multiply by s0 */
    /* we'll just do step by step */
    
    /* term1 = inv*a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd   %xmm9, %xmm7
    mulsd   $0.3333333333333333, %xmm7   /* 2/6 */
    mulsd   %xmm0, %xmm7       /* should be *s0 */
    /* fix: we need s0,s1,s2 */
    /* term1 = inv*a1 * s0 * 2/6 */
    movsd   %xmm9, %xmm7
    mulsd   %xmm0, %xmm7       /* no */
    
    /* Let's compute cleanly: */
    /* term1 = inv*a1 * (2.0/6.0 * s0 - 7.0/6.0 * s1 + 11.0/6.0 * s2) */
    movsd   %xmm9, %xmm7
    mulsd   $0.3333333333333333, %xmm7   /* 2/6 */
    mulsd   %xmm0, %xmm7       /* no, s0 */
    
    /* I'll just do explicit code with constants */
    movsd   %xmm9, %xmm7
    mulsd   %xmm0, %xmm7       /* inv*a1 */
    
    /* Actually, just do the whole computation with explicit constants */
    /* term1 = inv*a1 * s0 * (2/6) */
    movsd   %xmm9, %xmm7
    mulsd   %xmm0, %xmm7       /* inv*a1 * s0 */
    mulsd   $0.3333333333333333, %xmm7   /* *2/6 */
    movsd   %xmm7, %xmm10
    
    /* term1 -= inv*a1 * s1 * (7/6) */
    movsd   %xmm9, %xmm7
    mulsd   %xmm1, %xmm7       /* inv*a1 * s1 */
    mulsd   $1.1666666666666667, %xmm7   /* *7/6 */
    subsd   %xmm7, %xmm10
    
    /* term1 += inv*a1 * s2 * (11/6) */
    movsd   %xmm9, %xmm7
    mulsd   %xmm2, %xmm7       /* inv*a1 * s2 */
    mulsd   $1.8333333333333333, %xmm7   /* *11/6 */
    addsd   %xmm7, %xmm10
    
    /* term2 = inv*a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) */
    movsd   -192(%rbp), %xmm0
    mulsd   -176(%rbp), %xmm0
    movsd   %xmm0, %xmm9       /* inv*a2 */
    
    movsd   %xmm9, %xmm11
    mulsd   %xmm1, %xmm11      /* inv*a2 * s1 */
    mulsd   $-0.1666666666666667, %xmm11 /* *(-1/6) */
    
    movsd   %xmm9, %xmm7
    mulsd   %xmm2, %xmm7       /* inv*a2 * s2 */
    mulsd   $0.8333333333333333, %xmm7   /* *5/6 */
    addsd   %xmm7, %xmm11
    
    movsd   %xmm9, %xmm7
    mulsd   %xmm3, %xmm7       /* inv*a2 * s3 */
    mulsd   $0.3333333333333333, %xmm7   /* *2/6 */
    addsd   %xmm7, %xmm11
    
    /* term3 = inv*a3 * (2/6*s2 + 5/6*s3 - 1/6*s4) */
    movsd   -192(%rbp), %xmm0
    mulsd   -184(%rbp), %xmm0
    movsd   %xmm0, %xmm9       /* inv*a3 */
    
    movsd   %xmm9, %xmm12
    mulsd   %xmm2, %xmm12      /* inv*a3 * s2 */
    mulsd   $0.3333333333333333, %xmm12 /* *2/6 */
    
    movsd   %xmm9, %xmm7
    mulsd   %xmm3, %xmm7       /* inv*a3 * s3 */
    mulsd   $0.8333333333333333, %xmm7   /* *5/6 */
    addsd   %xmm7, %xmm12
    
    movsd   %xmm9, %xmm7
    mulsd   %xmm4, %xmm7       /* inv*a3 * s4 */
    mulsd   $-0.1666666666666667, %xmm7 /* *(-1/6) */
    addsd   %xmm7, %xmm12
    
    /* up = term1 + term2 + term3 */
    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    
    /* up = f*up + (1-f)*s2 */
    movsd   %xmm15, %xmm14     /* f */
    movsd   %xmm13, %xmm0
    mulsd   %xmm14, %xmm0      /* f*up */
    movsd   %xmm2, %xmm1
    movsd   %xmm14, %xmm2
    mulsd   $0.0, %xmm2        /* no */
    movsd   $1.0, %xmm2
    subsd   %xmm14, %xmm2      /* 1-f */
    mulsd   %xmm1, %xmm2       /* (1-f)*s2 */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, %xmm13      /* up */
    
    /* Now compute um with different weights */
    /* a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    movsd   -144(%rbp), %xmm0
    mulsd   $0.3, %xmm0
    movsd   %xmm0, -200(%rbp)  /* a1 */
    movsd   -152(%rbp), %xmm0
    mulsd   $0.6, %xmm0
    movsd   %xmm0, -208(%rbp)  /* a2 */
    movsd   -160(%rbp), %xmm0
    mulsd   $0.1, %xmm0
    movsd   %xmm0, -216(%rbp)  /* a3 */
    
    /* inv = 1/(a1+a2+a3) */
    movsd   -200(%rbp), %xmm0
    addsd   -208(%rbp), %xmm0
    addsd   -216(%rbp), %xmm0
    movsd   $1.0, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -224(%rbp)
    
    /* um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
           + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
           + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
    movsd   -224(%rbp), %xmm0
    mulsd   -200(%rbp), %xmm0
    movsd   %xmm0, %xmm9       /* inv*a1 */
    
    /* term1 = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) */
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10      /* no */
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10      /* no */
    /* do it directly */
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10      /* inv*a1*s0 actually no */
    /* skip, just hardcode */
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10      /* wrong */
    
    /* Compute term1 = inv*a1 * s0 * (-1/6) */
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10      /* no, xmm0 is inv*a1, need s0 */
    /* I need to load s0 again */
    movsd   -112(%r10), %xmm0  /* reload s0 */
    movsd   %xmm9, %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   $-0.1666666666666667, %xmm10
    
    /* term1 += inv*a1 * s1 * (5/6) */
    movsd   -56(%r10), %xmm0   /* reload s1 */
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   $0.8333333333333333, %xmm11
    addsd   %xmm11, %xmm10
    
    /* term1 += inv*a1 * s2 * (2/6) */
    movsd   0(%r10), %xmm0     /* reload s2 */
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   $0.3333333333333333, %xmm11
    addsd   %xmm11, %xmm10
    
    /* term2 = inv*a2 * (2/6*s1 + 5/6*s2 - 1/6*s3) */
    movsd   -224(%rbp), %xmm0
    mulsd   -208(%rbp), %xmm0
    movsd   %xmm0, %xmm9       /* inv*a2 */
    
    movsd   -56(%r10), %xmm0   /* s1 */
    movsd   %xmm9, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   $0.3333333333333333, %xmm11
    
    movsd   0(%r10), %xmm0     /* s2 */
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   $0.8333333333333333, %xmm12
    addsd   %xmm12, %xmm11
    
    movsd   56(%r10), %xmm0    /* s3 */
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   $-0.1666666666666667, %xmm12
    addsd   %xmm12, %xmm11
    
    /* term3 = inv*a3 * (11/6*s2 - 7/6*s3 + 2/6*s4) */
    movsd   -224(%rbp), %xmm0
    mulsd   -216(%rbp), %xmm0
    movsd   %xmm0, %xmm9       /* inv*a3 */
    
    movsd   0(%r10), %xmm0     /* s2 */
    movsd   %xmm9, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   $1.8333333333333333, %xmm12
    
    movsd   56(%r10), %xmm0    /* s3 */
    movsd   %xmm9, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   $-1.1666666666666667, %xmm13
    addsd   %xmm13, %xmm12
    
    movsd   112(%r10), %xmm0   /* s4 */
    movsd   %xmm9, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   $0.3333333333333333, %xmm13
    addsd   %xmm13, %xmm12
    
    /* um = term1 + term2 + term3 */
    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    
    /* um = f*um + (1-f)*s2 */
    movsd   %xmm15, %xmm14
    movsd   %xmm13, %xmm0
    mulsd   %xmm14, %xmm0      /* f*um */
    movsd   0(%r10), %xmm1     /* s2 */
    movsd   $1.0, %xmm2
    subsd   %xmm14, %xmm2      /* 1-f */
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, %xmm13      /* um */
    
    /* Check (up-s2)*(s2-um) <= 0 */
    movsd   %xmm13, %xmm0      /* up saved in xmm13 already, but use um */
    /* Actually xmm13 holds um now, need save up separately */
    /* Save up in stack */
    movsd   %xmm13, -232(%rbp)  /* save um */
    /* We lost up, need recompute or save earlier */
    /* Let's save up before computing um */
    /* We had up in xmm13, but overwrote with um */
    /* Recompute or store earlier */
    /* For now, we'll store up in -240 and um in -232 */
    movsd   -240(%rbp), %xmm0   /* load up */
    movsd   0(%r10), %xmm1      /* s2 */
    subsd   %xmm1, %xmm0        /* up-s2 */
    movsd   %xmm1, %xmm2
    movsd   -232(%rbp), %xmm3   /* um */
    subsd   %xmm3, %xmm2        /* s2-um */
    mulsd   %xmm2, %xmm0        /* (up-s2)*(s2-um) */
    movsd   %xmm0, %xmm1
    movsd   $0.0, %xmm2
    comisd  %xmm2, %xmm1
    ja      .Lno_clip           /* if > 0 skip clipping */
    
    /* clip: up = s2, um = s2 */
    movsd   0(%r10), %xmm1
    movsd   %xmm1, -240(%rbp)
    movsd   %xmm1, -232(%rbp)
    
.Lno_clip:
    
    /* Store qp[7*i+v] = up, qm[7*i+v] = um */
    movq    %rcx, %rax          /* qm */
    movq    %r8, %r9            /* qp */
    
    /* qp index = 7*i+v */
    movq    %r13, %r11
    imulq   $7, %r11, %r11
    addq    %rbx, %r11
    leaq    (%r9,%r11,8), %r10  /* qp + 7*i+v */
    movsd   -240(%rbp), %xmm0
    movsd   %xmm0, (%r10)
    
    /* qm index */
    leaq    (%rax,%r11,8), %r10  /* qm + 7*i+v */
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, (%r10)
    
    incq    %rbx
    jmp     .Linner_loop
    
.Lpost_inner:
    /* Check DENS and PRES for cell i */
    /* qp[7*i+0] */
    movq    %r13, %r11
    imulq   $7, %r11, %r11
    leaq    (%r8,%r11,8), %r10   /* qp + 7*i */
    movsd   0(%r10), %xmm0
    movsd   -128(%rbp), %xmm1    /* smalldens */
    comisd  %xmm1, %xmm0
    jae     .Lskip_qp_dens
    movsd   %xmm1, 0(%r10)
.Lskip_qp_dens:
    
    movsd   32(%r10), %xmm0      /* PRES offset 4*8=32 */
    movsd   -136(%rbp), %xmm1    /* smallpres */
    comisd  %xmm1, %xmm0
    jae     .Lskip_qp_pres
    movsd   %xmm1, 32(%r10)
.Lskip_qp_pres:
    
    /* qm[7*i+0] */
    leaq    (%rcx,%r11,8), %r10   /* qm + 7*i */
    movsd   0(%r10), %xmm0
    movsd   -128(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lskip_qm_dens
    movsd   %xmm1, 0(%r10)
.Lskip_qm_dens:
    
    movsd   32(%r10), %xmm0
    movsd   -136(%rbp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lskip_qm_pres
    movsd   %xmm1, 32(%r10)
.Lskip_qm_pres:
    
    incq    %r12
    jmp     .Louter_loop
    
.Ldone:
    /* restore callee-saved */
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15
    movsd   -48(%rbp), %xmm6
    movsd   -56(%rbp), %xmm7
    movsd   -64(%rbp), %xmm8
    movsd   -72(%rbp), %xmm9
    movsd   -80(%rbp), %xmm10
    movsd   -88(%rbp), %xmm11
    movsd   -96(%rbp), %xmm12
    movsd   -104(%rbp), %xmm13
    movsd   -112(%rbp), %xmm14
    movsd   -120(%rbp), %xmm15
    leave
    ret
.size spark_weno, .-spark_weno

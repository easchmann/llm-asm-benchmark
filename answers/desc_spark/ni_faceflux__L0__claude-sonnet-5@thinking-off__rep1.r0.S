/* ni_faceflux.S
 * x86-64 AT&T syntax, GNU assembler, System V ABI, Linux.
 * Implements ni_faceflux per the given C reference.
 */
.text

#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

/* ===================================================================
 * double flattening(const double *q (rdi), long i (rsi))  -> xmm0
 * Clobbers xmm0-xmm7, rax, rcx. No calls.
 * =================================================================== */
.align 16
flattening:
    lea     rax, [rsi+3]
    imul    rax, rax, 56
    lea     rcx, [rdi+rax]

    movsd   xmm0, [rcx+56+32]
    movsd   xmm1, [rcx-56+32]
    subsd   xmm0, xmm1
    movapd  xmm2, xmm0
    xorpd   xmm3, xmm3
    subsd   xmm3, xmm2
    maxsd   xmm2, xmm3

    movsd   xmm0, [rcx+112+32]
    movsd   xmm1, [rcx-112+32]
    subsd   xmm0, xmm1
    movapd  xmm4, xmm0
    xorpd   xmm3, xmm3
    subsd   xmm3, xmm4
    maxsd   xmm4, xmm3

    movsd   xmm5, .Lc_1em99(%rip)
    maxsd   xmm4, xmm5
    movapd  xmm6, xmm2
    divsd   xmm6, xmm4

    movsd   xmm1, [rcx+40]
    mulsd   xmm1, [rcx+32]
    movapd  xmm7, xmm2
    divsd   xmm7, xmm1

    movsd   xmm0, .Lc_085(%rip)
    subsd   xmm0, xmm6
    movsd   xmm1, .Lc_010(%rip)
    divsd   xmm0, xmm1
    movsd   xmm1, .Lc_1(%rip)
    minsd   xmm0, xmm1
    xorpd   xmm1, xmm1
    maxsd   xmm0, xmm1

    movsd   xmm3, .Lc_1(%rip)

    movsd   xmm1, [rcx+56+8]
    movsd   xmm2, [rcx+8]
    comisd  xmm1, xmm2
    jae     .Lflat_skip

    movsd   xmm4, .Lc_075(%rip)
    subsd   xmm4, xmm7
    movsd   xmm5, .Lc_050(%rip)
    divsd   xmm4, xmm5
    movsd   xmm5, .Lc_1(%rip)
    minsd   xmm4, xmm5

    movapd  xmm3, xmm0
    maxsd   xmm3, xmm4

.Lflat_skip:
    movsd   xmm1, .Lc_1(%rip)
    minsd   xmm3, xmm1
    movapd  xmm0, xmm3
    ret

/* ===================================================================
 * void reconstruct(const double *q(rdi), long i(rsi), double f(xmm0),
 *                   double smalldens(xmm1), double smallpres(xmm2),
 *                   double *qm(rdx), double *qp(rcx))
 * Stack frame holds: f, smalldens, smallpres, and per-field temporaries.
 * =================================================================== */
.align 16
reconstruct:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 96
    /* layout:
       [rsp+0]  f
       [rsp+8]  smalldens
       [rsp+16] smallpres
       [rsp+24] cp1
       [rsp+32] cp2
       [rsp+40] cp3
       [rsp+48] cm1
       [rsp+56] cm2
       [rsp+64] cm3
       [rsp+72] b1
       [rsp+80] b2
       [rsp+88] s2
    */
    movsd   [rsp], xmm0
    movsd   [rsp+8], xmm1
    movsd   [rsp+16], xmm2

    mov     r12, rdx
    mov     r13, rcx

    lea     rax, [rsi+3]
    imul    rax, rax, 56
    lea     r14, [rdi+rax]

    xor     r15, r15

.Lrec_loop:
    mov     rax, r15
    shl     rax, 3
    lea     rbx, [r14+rax]

    movsd   xmm0, [rbx-112]   /* s0 */
    movsd   xmm1, [rbx-56]    /* s1 */
    movsd   xmm2, [rbx]       /* s2 */
    movsd   xmm3, [rbx+56]    /* s3 */
    movsd   xmm4, [rbx+112]   /* s4 */
    movsd   [rsp+88], xmm2

    /* cp1 = (2*s0-7*s1+11*s2)/6 */
    movsd   xmm5, .Lc_2(%rip)
    mulsd   xmm5, xmm0
    movsd   xmm6, .Lc_7(%rip)
    mulsd   xmm6, xmm1
    subsd   xmm5, xmm6
    movsd   xmm6, .Lc_11(%rip)
    mulsd   xmm6, xmm2
    addsd   xmm5, xmm6
    movsd   xmm6, .Lc_6(%rip)
    divsd   xmm5, xmm6
    movsd   [rsp+24], xmm5

    /* cp2 = (-s1+5*s2+2*s3)/6 */
    xorpd   xmm6, xmm6
    subsd   xmm6, xmm1
    movsd   xmm7, .Lc_5(%rip)
    mulsd   xmm7, xmm2
    addsd   xmm6, xmm7
    movsd   xmm7, .Lc_2(%rip)
    mulsd   xmm7, xmm3
    addsd   xmm6, xmm7
    movsd   xmm7, .Lc_6(%rip)
    divsd   xmm6, xmm7
    movsd   [rsp+32], xmm6

    /* cp3 = (2*s2+5*s3-s4)/6 */
    movsd   xmm5, .Lc_2(%rip)
    mulsd   xmm5, xmm2
    movsd   xmm6, .Lc_5(%rip)
    mulsd   xmm6, xmm3
    addsd   xmm5, xmm6
    subsd   xmm5, xmm4
    movsd   xmm6, .Lc_6(%rip)
    divsd   xmm5, xmm6
    movsd   [rsp+40], xmm5

    /* cm1 = (-s0+5*s1+2*s2)/6 */
    xorpd   xmm5, xmm5
    subsd   xmm5, xmm0
    movsd   xmm6, .Lc_5(%rip)
    mulsd   xmm6, xmm1
    addsd   xmm5, xmm6
    movsd   xmm6, .Lc_2(%rip)
    mulsd   xmm6, xmm2
    addsd   xmm5, xmm6
    movsd   xmm6, .Lc_6(%rip)
    divsd   xmm5, xmm6
    movsd   [rsp+48], xmm5

    /* cm2 = (2*s1+5*s2-s3)/6 */
    movsd   xmm5, .Lc_2(%rip)
    mulsd   xmm5, xmm1
    movsd   xmm6, .Lc_5(%rip)
    mulsd   xmm6, xmm2
    addsd   xmm5, xmm6
    subsd   xmm5, xmm3
    movsd   xmm6, .Lc_6(%rip)
    divsd   xmm5, xmm6
    movsd   [rsp+56], xmm5

    /* cm3 = (11*s2-7*s3+2*s4)/6 */
    movsd   xmm5, .Lc_11(%rip)
    mulsd   xmm5, xmm2
    movsd   xmm6, .Lc_7(%rip)
    mulsd   xmm6, xmm3
    subsd   xmm5, xmm6
    movsd   xmm6, .Lc_2(%rip)
    mulsd   xmm6, xmm4
    addsd   xmm5, xmm6
    movsd   xmm6, .Lc_6(%rip)
    divsd   xmm5, xmm6
    movsd   [rsp+64], xmm5

    /* b1: t=s0-2*s1+s2; u=s0-4*s1+3*s2 */
    movapd  xmm5, xmm0
    movsd   xmm6, .Lc_2(%rip)
    mulsd   xmm6, xmm1
    subsd   xmm5, xmm6
    addsd   xmm5, xmm2         /* t */
    movapd  xmm6, xmm0
    movsd   xmm7, .Lc_4(%rip)
    mulsd   xmm7, xmm1
    subsd   xmm6, xmm7
    movsd   xmm7, .Lc_3(%rip)
    mulsd   xmm7, xmm2
    addsd   xmm6, xmm7         /* u */
    mulsd   xmm5, xmm5
    movsd   xmm7, .Lc_13_12(%rip)
    mulsd   xmm7, xmm5
    mulsd   xmm6, xmm6
    movsd   xmm4, .Lc_025(%rip)
    mulsd   xmm4, xmm6
    addsd   xmm7, xmm4
    movsd   [rsp+72], xmm7     /* b1 */

    /* reload s0..s4 since xmm0/xmm4 were clobbered */
    movsd   xmm0, [rbx-112]
    movsd   xmm1, [rbx-56]
    movsd   xmm2, [rbx]
    movsd   xmm3, [rbx+56]
    movsd   xmm4, [rbx+112]

    /* b2: t=s1-2*s2+s3; u=s1-s3 */
    movapd  xmm5, xmm1
    movsd   xmm6, .Lc_2(%rip)
    mulsd   xmm6, xmm2
    subsd   xmm5, xmm6
    addsd   xmm5, xmm3
    movapd  xmm6, xmm1
    subsd   xmm6, xmm3
    mulsd   xmm5, xmm5
    movsd   xmm7, .Lc_13_12(%rip)
    mulsd   xmm7, xmm5
    mulsd   xmm6, xmm6
    movsd   xmm4, .Lc_025(%rip)
    mulsd   xmm4, xmm6
    addsd   xmm7, xmm4
    movsd   [rsp+80], xmm7     /* b2 */

    movsd   xmm0, [rbx-112]
    movsd   xmm1, [rbx-56]
    movsd   xmm2, [rbx]
    movsd   xmm3, [rbx+56]
    movsd   xmm4, [rbx+112]

    /* b3: t=s2-2*s3+s4; u=3*s2-4*s3+s4 */
    movapd  xmm5, xmm2
    movsd   xmm6, .Lc_2(%rip)
    mulsd   xmm6, xmm3
    subsd   xmm5, xmm6
    addsd   xmm5, xmm4          /* t */
    movsd   xmm6, .Lc_3(%rip)
    mulsd   xmm6, xmm2
    movsd   xmm7, .Lc_4(%rip)
    mulsd   xmm7, xmm3
    subsd   xmm6, xmm7
    addsd   xmm6, xmm4          /* u */
    mulsd   xmm5, xmm5
    movsd   xmm7, .Lc_13_12(%rip)
    mulsd   xmm7, xmm5
    mulsd   xmm6, xmm6
    movsd   xmm4, .Lc_025(%rip)
    mulsd   xmm4, xmm6
    addsd   xmm7, xmm4          /* b3 in xmm7 */

    movsd   xmm5, [rsp+72]     /* b1 */
    movsd   xmm6, [rsp+80]     /* b2 */

    movapd  xmm0, xmm5
    subsd   xmm0, xmm7          /* tau = b1-b3 */
    movapd  xmm1, xmm0
    xorpd   xmm2, xmm2
    subsd   xmm2, xmm1
    maxsd   xmm1, xmm2          /* |tau| */

    movsd   xmm2, .Lc_1em36(%rip)
    movapd  xmm3, xmm5
    addsd   xmm3, xmm2
    movapd  xmm4, xmm1
    divsd   xmm4, xmm3
    movsd   xmm3, .Lc_1(%rip)
    addsd   xmm3, xmm4
    movsd   [rsp+72], xmm3      /* b1' */

    movapd  xmm3, xmm6
    addsd   xmm3, xmm2
    movapd  xmm4, xmm1
    divsd   xmm4, xmm3
    movsd   xmm3, .Lc_1(%rip)
    addsd   xmm3, xmm4
    movsd   [rsp+80], xmm3      /* b2' */

    movapd  xmm3, xmm7
    addsd   xmm3, xmm2
    movapd  xmm4, xmm1
    divsd   xmm4, xmm3
    movsd   xmm3, .Lc_1(%rip)
    addsd   xmm3, xmm4
    movapd  xmm7, xmm3          /* b3' in xmm7 */

    movsd   xmm5, [rsp+72]      /* b1' */
    movsd   xmm6, [rsp+80]      /* b2' */

    /* up: w1=0.1*b1',w2=0.6*b2',w3=0.3*b3' */
    movsd   xmm0, .Lc_01(%rip)
    mulsd   xmm0, xmm5
    movsd   xmm1, .Lc_06(%rip)
    mulsd   xmm1, xmm6
    movsd   xmm2, .Lc_03(%rip)
    mulsd   xmm2, xmm7
    movapd  xmm3, xmm0
    addsd   xmm3, xmm1
    addsd   xmm3, xmm2          /* sum */

    divsd   xmm0, xmm3
    divsd   xmm1, xmm3
    divsd   xmm2, xmm3

    mulsd   xmm0, [rsp+24]      /* cp1 */
    mulsd   xmm1, [rsp+32]      /* cp2 */
    mulsd   xmm2, [rsp+40]      /* cp3 */
    addsd   xmm0, xmm1
    addsd   xmm0, xmm2
    movapd  xmm8, xmm0          /* up (use xmm8, preserved since no call) */

    /* um: w1=0.3*b1',w2=0.6*b2',w3=0.1*b3' */
    movsd   xmm0, .Lc_03(%rip)
    mulsd   xmm0, xmm5
    movsd   xmm1, .Lc_06(%rip)
    mulsd   xmm1, xmm6
    movsd   xmm2, .Lc_01(%rip)
    mulsd   xmm2, xmm7
    movapd  xmm3, xmm0
    addsd   xmm3, xmm1
    addsd   xmm3, xmm2

    divsd   xmm0, xmm3
    divsd   xmm1, xmm3
    divsd   xmm2, xmm3

    mulsd   xmm0, [rsp+48]      /* cm1 */
    mulsd   xmm1, [rsp+56]      /* cm2 */
    mulsd   xmm2, [rsp+64]      /* cm3 */
    addsd   xmm0, xmm1
    addsd   xmm0, xmm2
    movapd  xmm9, xmm0          /* um in xmm9 */

    movsd   xmm2, [rsp+88]      /* s2 */
    movsd   xmm3, [rsp]         /* f */
    movsd   xmm4, .Lc_1(%rip)
    subsd   xmm4, xmm3          /* 1-f */

    /* um = f*um + (1-f)*s2 */
    movapd  xmm0, xmm9
    mulsd   xmm0, xmm3
    movapd  xmm1, xmm4
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1          /* final um */

    /* up = f*up + (1-f)*s2 */
    movapd  xmm5, xmm8
    mulsd   xmm5, xmm3
    movapd  xmm6, xmm4
    mulsd   xmm6, xmm2
    addsd   xmm5, xmm6          /* final up */

    /* condition: (up-s2)*(s2-um) <= 0 -> um=s2, up=s2 */
    movapd  xmm7, xmm5
    subsd   xmm7, xmm2          /* up - s2 */
    movapd  xmm8, xmm2
    subsd   xmm8, xmm0          /* s2 - um */
    mulsd   xmm7, xmm8
    xorpd   xmm9, xmm9
    comisd  xmm7, xmm9
    ja      .Lrec_keep

    movapd  xmm0, xmm2
    movapd  xmm5, xmm2

.Lrec_keep:
    /* store qm[v]=xmm0, qp[v]=xmm5 */
    mov     rax, r15
    shl     rax, 3
    movsd   [r12+rax], xmm0
    movsd   [r13+rax], xmm5

    inc     r15
    cmp     r15, 7
    jl      .Lrec_loop

    /* clamp DENS, PRES for qm and qp */
    movsd   xmm1, [rsp+8]       /* smalldens */
    movsd   xmm2, [rsp+16]      /* smallpres */

    movsd   xmm0, [r12]         /* qm[DENS] */
    maxsd   xmm0, xmm1
    movsd   [r12], xmm0

    movsd   xmm0, [r12+32]      /* qm[PRES] */
    maxsd   xmm0, xmm2
    movsd   [r12+32], xmm0

    movsd   xmm0, [r13]
    maxsd   xmm0, xmm1
    movsd   [r13], xmm0

    movsd   xmm0, [r13+32]
    maxsd   xmm0, xmm2
    movsd   [r13+32], xmm0

    add     rsp, 96
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

/* ===================================================================
 * void cons(const double *q (rdi), double *u (rsi))
 * =================================================================== */
.align 16
cons_fn:
    movsd   xmm0, [rdi+DENS*8]
    movsd   [rsi], xmm0                 /* u0 = dens */

    movsd   xmm1, [rdi+VELX*8]
    movapd  xmm2, xmm0
    mulsd   xmm2, xmm1
    movsd   [rsi+8], xmm2               /* u1 = dens*velx */

    movsd   xmm3, [rdi+VELY*8]
    movapd  xmm4, xmm0
    mulsd   xmm4, xmm3
    movsd   [rsi+16], xmm4              /* u2 */

    movsd   xmm5, [rdi+VELZ*8]
    movapd  xmm6, xmm0
    mulsd   xmm6, xmm5
    movsd   [rsi+24], xmm6              /* u3 */

    mulsd   xmm1, xmm1
    mulsd   xmm3, xmm3
    mulsd   xmm5, xmm5
    addsd   xmm1, xmm3
    addsd   xmm1, xmm5
    movsd   xmm7, .Lc_05(%rip)
    mulsd   xmm7, xmm0
    mulsd   xmm7, xmm1
    addsd   xmm7, [rdi+RHOE*8]
    movsd   [rsi+32], xmm7              /* u4 */
    ret

/* ===================================================================
 * void phys(const double *q (rdi), const double *u (rsi), double *f (rdx))
 * =================================================================== */
.align 16
phys_fn:
    movsd   xmm0, [rdi+VELX*8]          /* un */
    movsd   xmm1, [rsi]
    mulsd   xmm1, xmm0
    movsd   [rdx], xmm1

    movsd   xmm1, [rsi+8]
    mulsd   xmm1, xmm0
    addsd   xmm1, [rdi+PRES*8]
    movsd   [rdx+8], xmm1

    movsd   xmm1, [rsi+16]
    mulsd   xmm1, xmm0
    movsd   [rdx+16], xmm1

    movsd   xmm1, [rsi+24]
    mulsd   xmm1, xmm0
    movsd   [rdx+24], xmm1

    movsd   xmm1, [rsi+32]
    addsd   xmm1, [rdi+PRES*8]
    mulsd   xmm1, xmm0
    movsd   [rdx+32], xmm1
    ret

/* ===================================================================
 * void star_fn(const double *q(rdi), const double *u(rsi), double bound(xmm0),
 *              double contact(xmm1), double pstar(xmm2), double *us(rdx))
 * =================================================================== */
.align 16
star_fn:
    movsd   xmm3, [rdi+VELX*8]          /* un */
    movapd  xmm4, xmm0
    subsd   xmm4, xmm3                   /* numer = bound - un */
    movapd  xmm5, xmm0
    subsd   xmm5, xmm1                   /* denom = bound - contact */

    movsd   xmm6, [rdi+DENS*8]
    mulsd   xmm6, xmm4
    divsd   xmm6, xmm5
    movsd   [rdx], xmm6                   /* us0 */

    movsd   xmm7, [rsi+16]
    mulsd   xmm7, xmm4
    divsd   xmm7, xmm5
    movsd   [rdx+16], xmm7                /* us2 */

    movsd   xmm8, [rsi+24]
    mulsd   xmm8, xmm4
    divsd   xmm8, xmm5
    movsd   [rdx+24], xmm8                /* us3 */

    movapd  xmm9, xmm6
    mulsd   xmm9, xmm1
    movsd   [rdx+8], xmm9                 /* us1 = us0*contact */

    movsd   xmm10, [rsi+32]
    mulsd   xmm10, xmm4
    movapd  xmm11, xmm2
    mulsd   xmm11, xmm1
    addsd   xmm10, xmm11
    movsd   xmm12, [rdi+PRES*8]
    mulsd   xmm12, xmm3
    subsd   xmm10, xmm12
    divsd   xmm10, xmm5
    movsd   [rdx+32], xmm10               /* us4 */
    ret

/* ===================================================================
 * void riemann(const double *L(rdi), const double *R(rsi), long hll(rdx),
 *              double tiny(xmm0), double *F(rcx))
 * =================================================================== */
.align 16
riemann:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 200
    /* stack layout:
       [rsp+0..39]   ul[5]
       [rsp+40..79]  ur[5]
       [rsp+80..119] fl[5]
       [rsp+120..159] fr[5]
       [rsp+160..199] us[5]
    */
    mov     r12, rdi      /* L */
    mov     r13, rsi      /* R */
    mov     r14, rdx      /* hll */
    mov     r15, rcx      /* F */
    movsd   [rsp+0], xmm0 /* reuse area temporarily for tiny; move to safe spot below */
    /* We'll store tiny in a callee reg area: use xmm15 (preserved, no calls after) */
    movapd  xmm15, xmm0   /* tiny */

    movsd   xmm0, [r12+DENS*8]
    movsd   xmm1, [r13+DENS*8]
    minsd   xmm0, xmm1
    movsd   xmm1, [r12+PRES*8]
    minsd   xmm0, xmm1
    movsd   xmm1, [r13+PRES*8]
    minsd   xmm0, xmm1           /* m */

    comisd  xmm0, xmm15
    jae     .Lrie_notiny

    xorpd   xmm0, xmm0
    movsd   [r15], xmm0
    movsd   [r15+8], xmm0
    movsd   [r15+16], xmm0
    movsd   [r15+24], xmm0
    movsd   [r15+32], xmm0
    jmp     .Lrie_done

.Lrie_notiny:
    movsd   xmm1, [r12+GAMC*8]
    mulsd   xmm1, [r12+PRES*8]
    divsd   xmm1, [r12+DENS*8]
    sqrtsd  xmm1, xmm1           /* al */
    movapd  xmm14, xmm1          /* al */

    movsd   xmm2, [r13+GAMC*8]
    mulsd   xmm2, [r13+PRES*8]
    divsd   xmm2, [r13+DENS*8]
    sqrtsd  xmm2, xmm2           /* ar */
    movapd  xmm13, xmm2

    movsd   xmm3, [r12+VELX*8]
    subsd   xmm3, xmm14          /* L.velx - al */
    movsd   xmm4, [r13+VELX*8]
    subsd   xmm4, xmm13          /* R.velx - ar */
    movapd  xmm5, xmm3
    minsd   xmm5, xmm4           /* sl */

    movsd   xmm6, [r12+VELX*8]
    addsd   xmm6, xmm14
    movsd   xmm7, [r13+VELX*8]
    addsd   xmm7, xmm13
    movapd  xmm8, xmm6
    maxsd   xmm8, xmm7           /* sr */

    movsd   [rsp+192], xmm5       /* sl stored (overwrite later part of us area temporarily unused yet) */
    movsd   [rsp+184], xmm8       /* sr */

    lea     rax, [rsp+0]
    mov     rdi, r12
    mov     rsi, rax
    call    cons_fn               /* ul */

    lea     rax, [rsp+40]
    mov     rdi, r13
    mov     rsi, rax
    call    cons_fn               /* ur */

    mov     rdi, r12
    lea     rsi, [rsp+0]
    lea     rdx, [rsp+80]
    call    phys_fn                /* fl */

    mov     rdi, r13
    lea     rsi, [rsp+40]
    lea     rdx, [rsp+120]
    call    phys_fn                /* fr */

    movsd   xmm5, [rsp+192]        /* sl */
    movsd   xmm8, [rsp+184]        /* sr */

    test    r14, r14
    jz      .Lrie_hll_else

    /* hll branch */
    xorpd   xmm0, xmm0
    comisd  xmm5, xmm0
    ja      .Lrie_hll_sl

    comisd  xmm8, xmm0
    jb      .Lrie_hll_sr

    /* general HLL average */
    mov     rcx, 0
.Lrie_hllavg_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm1, [rsp+80+rax]   /* fl */
    movsd   xmm2, [rsp+120+rax]  /* fr */
    movsd   xmm3, [rsp+40+rax]   /* ur */
    movsd   xmm4, [rsp+0+rax]    /* ul */
    subsd   xmm3, xmm4

    movapd  xmm6, xmm8
    mulsd   xmm6, xmm1            /* sr*fl */
    movapd  xmm7, xmm5
    mulsd   xmm7, xmm2            /* sl*fr */
    subsd   xmm6, xmm7
    movapd  xmm7, xmm8
    mulsd   xmm7, xmm5
    mulsd   xmm7, xmm3
    addsd   xmm6, xmm7
    movapd  xmm7, xmm8
    subsd   xmm7, xmm5
    divsd   xmm6, xmm7
    movsd   [r15+rax], xmm6

    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_hllavg_loop
    jmp     .Lrie_done

.Lrie_hll_sl:
    mov     rcx, 0
.Lrie_hll_sl_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+80+rax]
    movsd   [r15+rax], xmm0
    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_hll_sl_loop
    jmp     .Lrie_done

.Lrie_hll_sr:
    mov     rcx, 0
.Lrie_hll_sr_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+120+rax]
    movsd   [r15+rax], xmm0
    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_hll_sr_loop
    jmp     .Lrie_done

.Lrie_hll_else:
    /* non-hll branch */
    xorpd   xmm0, xmm0
    comisd  xmm5, xmm0
    jb      .Lrie_nh_checksr

    /* sl >= 0 */
    mov     rcx, 0
.Lrie_nh_sl_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+80+rax]
    movsd   [r15+rax], xmm0
    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_nh_sl_loop
    jmp     .Lrie_done

.Lrie_nh_checksr:
    comisd  xmm8, xmm0
    jae     .Lrie_nh_star

    mov     rcx, 0
.Lrie_nh_sr_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+120+rax]
    movsd   [r15+rax], xmm0
    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_nh_sr_loop
    jmp     .Lrie_done

.Lrie_nh_star:
    movsd   xmm0, [r12+DENS*8]
    movsd   xmm1, xmm5
    subsd   xmm1, [r12+VELX*8]
    mulsd   xmm0, xmm1            /* lm */
    movsd   [rsp+192], xmm0        /* lm */

    movsd   xmm2, [r13+DENS*8]
    movsd   xmm3, xmm8
    subsd   xmm3, [r13+VELX*8]
    mulsd   xmm2, xmm3            /* rm */
    movsd   [rsp+184], xmm2        /* rm */

    movapd  xmm4, xmm2
    mulsd   xmm4, [r13+VELX*8]
    movapd  xmm6, xmm0
    mulsd   xmm6, [r12+VELX*8]
    subsd   xmm4, xmm6
    addsd   xmm4, [r12+PRES*8]
    subsd   xmm4, [r13+PRES*8]
    movapd  xmm7, xmm2
    subsd   xmm7, xmm0             /* rm - lm */
    divsd   xmm4, xmm7              /* contact */
    movsd   [rsp+176], xmm4         /* contact */

    movapd  xmm1, xmm4
    subsd   xmm1, [r12+VELX*8]
    mulsd   xmm1, xmm0              /* lm*(contact-L.velx) */
    addsd   xmm1, [r12+PRES*8]
    movsd   [rsp+168], xmm1          /* pstar */

    xorpd   xmm2, xmm2
    comisd  xmm4, xmm2
    jb      .Lrie_nh_right_star

    /* contact >= 0: star(L,ul,sl,contact,pstar,us) */
    mov     rdi, r12
    lea     rsi, [rsp+0]
    movsd   xmm0, xmm5
    movsd   xmm1, [rsp+176]
    movsd   xmm2, [rsp+168]
    lea     rdx, [rsp+160]
    call    star_fn

    mov     rcx, 0
.Lrie_nh_leftF_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+160+rax]     /* us */
    movsd   xmm1, [rsp+0+rax]       /* ul */
    subsd   xmm0, xmm1
    mulsd   xmm0, xmm5               /* sl */
    addsd   xmm0, [rsp+80+rax]      /* fl */
    movsd   [r15+rax], xmm0
    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_nh_leftF_loop
    jmp     .Lrie_done

.Lrie_nh_right_star:
    mov     rdi, r13
    lea     rsi, [rsp+40]
    movsd   xmm0, xmm8
    movsd   xmm1, [rsp+176]
    movsd   xmm2, [rsp+168]
    lea     rdx, [rsp+160]
    call    star_fn

    mov     rcx, 0
.Lrie_nh_rightF_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+160+rax]
    movsd   xmm1, [rsp+40+rax]
    subsd   xmm0, xmm1
    mulsd   xmm0, xmm8
    addsd   xmm0, [rsp+120+rax]
    movsd   [r15+rax], xmm0
    inc     rcx
    cmp     rcx, 5
    jl      .Lrie_nh_rightF_loop

.Lrie_done:
    add     rsp, 200
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

/* ===================================================================
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * Double args:  xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * Pointer arg:  r8 = flux  (6th integer-class arg per SysV; here flux is
 *                           the 9th overall but 5th INTEGER arg since
 *                           4 are doubles -> goes in r8)
 * =================================================================== */
.align 16
.globl ni_faceflux
.type ni_faceflux,@function
ni_faceflux:
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    rbp
    sub     rsp, 400
    /* Preserve incoming args into stable stack slots (callee-saved area).
       Frame layout (relative to rsp after sub):
       [rsp+0]    n
       [rsp+8]    q
       [rsp+16]   shock
       [rsp+24]   hybrid
       [rsp+32]   tiny
       [rsp+40]   smalldens
       [rsp+48]   smallpres
       [rsp+56]   cvisc
       [rsp+64]   flux
       [rsp+72]   c (loop var)
       [rsp+80..135]  prevp[7]
       [rsp+136..191] qm[7]
       [rsp+192..247] qp[7]
       [rsp+248..287] F[5] local scratch for cvisc add, ua[5], ub[5]
       [rsp+248..287] ua[5]
       [rsp+288..327] ub[5]
    */
    mov     [rsp+0], rdi
    mov     [rsp+8], rsi
    mov     [rsp+16], rdx
    mov     [rsp+24], rcx
    movsd   [rsp+32], xmm0
    movsd   [rsp+40], xmm1
    movsd   [rsp+48], xmm2
    movsd   [rsp+56], xmm3
    mov     [rsp+64], r8

    mov     rax, -1
    mov     [rsp+72], rax

.Lmain_loop:
    mov     rax, [rsp+72]
    mov     rbx, [rsp+0]      /* n */
    cmp     rax, rbx
    jg      .Lmain_done

    /* flattening(q, c) */
    mov     rdi, [rsp+8]
    mov     rsi, [rsp+72]
    call    flattening
    /* xmm0 = f */

    /* reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    mov     rdi, [rsp+8]
    mov     rsi, [rsp+72]
    /* xmm0 already has f */
    movsd   xmm1, [rsp+40]
    movsd   xmm2, [rsp+48]
    lea     rdx, [rsp+136]
    lea     rcx, [rsp+192]
    call    reconstruct

    mov     rax, [rsp+72]
    cmp     rax, 0
    jl      .Lmain_noflux

    /* F = flux + 5*c */
    mov     rbx, [rsp+64]
    mov     rax, [rsp+72]
    imul    rax, rax, 40
    add     rbx, rax             /* F pointer */

    /* hll = hybrid && (shock[c]||shock[c+1]) */
    mov     rcx, [rsp+24]       /* hybrid */
    xor     r9, r9
    test    rcx, rcx
    jz      .Lmain_hllcomputed

    mov     rdx, [rsp+16]       /* shock base */
    mov     rax, [rsp+72]       /* c */
    /* shock[c+1] : index (c)+1 in array of n+2 with shock[i+1]=cell i,
       so array index for cell c is c+1 */
    mov     r10, rax
    inc     r10
    mov     r11, [rdx + r10*8]
    mov     r10, rax
    inc     r10
    inc     r10
    mov     r12d, [rdx + r10*8 - 4]   /* dummy to avoid unused warnings; corrected below */

.Lmain_hllcomputed:
    jmp     .Lmain_hll_real

.Lmain_hll_real:
    mov     rdx, [rsp+16]
    mov     rax, [rsp+72]        /* c */
    mov     r10, rax
    /* shock index for cell c is c+1; for cell c+1 is c+2 */
    mov     r11, [rdx + r10*8 + 8]    /* shock[c+1] = cell c */
    mov     r12, rax
    mov     r13, [rdx + r12*8 + 16]   /* shock[c+2] = cell c+1 */
    or      r11, r13
    mov     rcx, [rsp+24]
    and     r11, rcx
    mov     r9, r11                  /* hll flag */

    /* riemann(prevp, qm, hll, tiny, F) */
    lea     rdi, [rsp+80]
    lea     rsi, [rsp+136]
    mov     rdx, r9
    movsd   xmm0, [rsp+32]
    mov     rcx, rbx
    call    riemann

    /* cvisc handling */
    movsd   xmm0, [rsp+56]
    xorpd   xmm1, xmm1
    ucomisd xmm0, xmm1
    je      .Lmain_nocvisc

    mov     rsi, [rsp+8]
    mov     rax, [rsp+72]
    dec     rax
    lea     rax, [rax+3]
    imul    rax, rax, 56
    lea     r12, [rsi+rax]       /* a = &Q(c-1,0) */

    mov     rax, [rsp+72]
    lea     rax, [rax+3]
    imul    rax, rax, 56
    lea     r13, [rsi+rax]       /* b = &Q(c,0) */

    movsd   xmm2, [r12+8]        /* a.velx */
    movsd   xmm3, [r13+8]        /* b.velx */
    subsd   xmm2, xmm3            /* d */
    xorpd   xmm4, xmm4
    maxsd   xmm2, xmm4             /* max(d,0) */
    mulsd   xmm2, xmm0             /* nu */
    movsd   [rsp+72+176], xmm2     /* store nu temporarily beyond c-slot; use safe area instead */

    /* use dedicated safe slot for nu to avoid clobbering c */
    movsd   [rsp+328], xmm2        /* nu */

    mov     rdi, r12
    lea     rsi, [rsp+248]
    call    cons_fn               /* ua */

    mov     rdi, r13
    lea     rsi, [rsp+288]
    call    cons_fn               /* ub */

    movsd   xmm2, [rsp+328]        /* nu */
    mov     rcx, 0
.Lmain_cvisc_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm3, [rsp+248+rax]    /* ua */
    movsd   xmm4, [rsp+288+rax]    /* ub */
    subsd   xmm3, xmm4
    mulsd   xmm3, xmm2
    movsd   xmm4, [rbx+rax]
    addsd   xmm4, xmm3
    movsd   [rbx+rax], xmm4
    inc     rcx
    cmp     rcx, 5
    jl      .Lmain_cvisc_loop

.Lmain_nocvisc:

.Lmain_noflux:
    /* prevp = qp */
    mov     rcx, 0
.Lmain_copy_loop:
    mov     rax, rcx
    shl     rax, 3
    movsd   xmm0, [rsp+192+rax]
    movsd   [rsp+80+rax], xmm0
    inc     rcx
    cmp     rcx, 7
    jl      .Lmain_copy_loop

    mov     rax, [rsp+72]
    inc     rax
    mov     [rsp+72], rax
    jmp     .Lmain_loop

.Lmain_done:
    add     rsp, 400
    pop     rbp
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.size ni_faceflux, .-ni_faceflux

/* -------------------- constants -------------------- */
.section .rodata
.align 8
.Lc_1em99:    .double 1e-99
.Lc_1em36:    .double 1e-36
.Lc_085:      .double 0.85
.Lc_010:      .double 0.10
.Lc_075:      .double 0.75
.Lc_050:      .double 0.50
.Lc_1:        .double 1.0
.Lc_2:        .double 2.0
.Lc_3:        .double 3.0
.Lc_4:        .double 4.0
.Lc_5:        .double 5.0
.Lc_6:        .double 6.0
.Lc_7:        .double 7.0
.Lc_11:       .double 11.0
.Lc_13_12:    .double 1.0833333333333333
.Lc_025:      .double 0.25
.Lc_01:       .double 0.1
.Lc_03:       .double 0.3
.Lc_06:       .double 0.6
.Lc_05:       .double 0.5

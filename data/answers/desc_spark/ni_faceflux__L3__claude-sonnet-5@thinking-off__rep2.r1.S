/* call-id: 907023 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/*
void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                  double tiny, double smalldens, double smallpres,
                  double cvisc, double *flux)

SysV classification:
 n          -> rdi
 q          -> rsi
 shock      -> rdx
 hybrid     -> rcx
 tiny       -> xmm0
 smalldens  -> xmm1
 smallpres  -> xmm2
 cvisc      -> xmm3
 flux       -> r8
*/

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    /* reserve fixed local area; use rbx as stable frame base for these */
    sub $640, %rsp
    movq %rsp, %rbx          /* rbx = frame base for fixed locals, never changes */

    /* save args at fixed offsets from rbx */
    movq %rdi, 0(%rbx)     /* n */
    movq %rsi, 8(%rbx)     /* q */
    movq %rdx, 16(%rbx)    /* shock */
    movq %rcx, 24(%rbx)    /* hybrid */
    movsd %xmm0, 32(%rbx)  /* tiny */
    movsd %xmm1, 40(%rbx)  /* smalldens */
    movsd %xmm2, 48(%rbx)  /* smallpres */
    movsd %xmm3, 56(%rbx)  /* cvisc */
    movq %r8, 64(%rbx)     /* flux */

    /* ncells = n+2 */
    movq 0(%rbx), %rax
    add $2, %rax
    movq %rax, 72(%rbx)    /* ncells */

    /* allocate dynamic buffer for L/R reconstruction arrays: 2 * ncells * 56 bytes */
    movq 72(%rbx), %rax
    imulq $56, %rax
    movq %rax, %r10          /* size per array */
    leaq (%r10,%r10), %r11
    addq $31, %r11
    andq $-16, %r11
    subq %r11, %rsp          /* this moves rsp but NOT rbx; rbx still valid base */
    movq %rsp, 80(%rbx)      /* base of L array (right-face states) */
    movq 80(%rbx), %rax
    addq %r10, %rax
    movq %rax, 88(%rbx)      /* base of R array (left-face states) */

    /* Layout of fixed locals from rbx (offsets in bytes):
       0   n
       8   q
       16  shock
       24  hybrid
       32  tiny
       40  smalldens
       48  smallpres
       56  cvisc
       64  flux
       72  ncells
       80  Lbase
       88  Rbase
       96  flatten coeff scratch
       104 b1
       112 b2
       120 b3
       128 tau
       136 c1
       144 c2
       152 c3
       160 r1
       168 r2
       176 r3
       184 right(premix)
       192 l1
       200 l2
       208 l3
       216 left(premix)
       224 csL
       232 cL0
       240 cL1
       248 cL2
       256 cL3
       264 cL4
       272 fL0
       280 fL1
       288 fL2
       296 fL3
       304 fL4
       312 csR
       320 cR0
       328 cR1
       336 cR2
       344 cR3
       352 cR4
       360 fR0
       368 fR1
       376 fR2
       384 fR3
       392 fR4
       400 SL
       408 SR
       416 shockflag
       424 resultflux[0..4] (40 bytes) -> 424..464
       464 mL
       472 mR
       480 qs
       488 ps
       496 S (chosen)
       504 side_sel
       512 star0
       520 star1
       528 star2
       536 star3
       544 star4
       552 nu
       560 A0..A4 (40 bytes) 560..600
       600 B0..B4 (40 bytes) 600..640
       (total used: 640, matches our sub $640)
    */

    /* ============ STEP 1 & 2: flattening + reconstruction ============ */
    movq $-1, %r12          /* c */
.recon_loop:
    movq 0(%rbx), %rax
    cmpq %rax, %r12
    jg .recon_done

    movq 8(%rbx), %r13    /* q base */

    /* offset of cell c (bytes) = (c+3)*56 */
    movq %r12, %rax
    addq $3, %rax
    imulq $56, %rax
    movq %rax, %r14         /* cell c offset */

    /* pressure offsets: +32 */
    movq %r14, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm10    /* p[c] */

    movq %r14, %rax
    subq $56, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm11    /* p[c-1] */

    movq %r14, %rax
    addq $56, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm12    /* p[c+1] */

    movq %r14, %rax
    subq $112, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm13    /* p[c-2] */

    movq %r14, %rax
    addq $112, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm14    /* p[c+2] */

    movsd %xmm12, %xmm1
    subsd %xmm11, %xmm1
    movapd %xmm1, %xmm2
    andpd .LABS_MASK(%rip), %xmm2   /* d */

    movsd %xmm14, %xmm3
    subsd %xmm13, %xmm3
    andpd .LABS_MASK(%rip), %xmm3
    movsd .LTINY99(%rip), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5       /* b */

    movq %r14, %rax
    addq $40, %rax
    addq %r13, %rax
    movsd (%rax), %xmm6      /* gamma[c] */

    movsd %xmm6, %xmm7
    mulsd %xmm10, %xmm7
    movsd %xmm2, %xmm8
    divsd %xmm7, %xmm8       /* z */

    movq %r14, %rax
    addq $8, %rax
    addq %r13, %rax
    movsd (%rax), %xmm9      /* u[c] */

    movq %r14, %rax
    addq $56, %rax
    addq $8, %rax
    addq %r13, %rax
    movsd (%rax), %xmm15     /* u[c+1] */

    comisd %xmm9, %xmm15
    jae .flat_one

    movsd .LC085(%rip), %xmm1
    subsd %xmm5, %xmm1
    mulsd .LINV010(%rip), %xmm1
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm1
    movsd .LONE(%rip), %xmm4
    minsd %xmm4, %xmm1

    movsd .LC075(%rip), %xmm2
    subsd %xmm8, %xmm2
    mulsd .LINV050(%rip), %xmm2
    minsd %xmm4, %xmm2

    maxsd %xmm2, %xmm1
    minsd %xmm4, %xmm1
    jmp .flat_store

.flat_one:
    movsd .LONE(%rip), %xmm1

.flat_store:
    movsd %xmm1, 96(%rbx)

    xorq %r15, %r15          /* var index 0..6 */
.var_loop:
    movq %r14, %rax
    subq $112, %rax
    leaq (%r13,%rax), %rax
    leaq (%rax,%r15,8), %rax
    movsd (%rax), %xmm0      /* s0 */

    movq %r14, %rax
    subq $56, %rax
    leaq (%r13,%rax), %rax
    leaq (%rax,%r15,8), %rax
    movsd (%rax), %xmm1      /* s1 */

    leaq (%r13,%r14), %rax
    leaq (%rax,%r15,8), %rax
    movsd (%rax), %xmm2      /* s2 */

    movq %r14, %rax
    addq $56, %rax
    leaq (%r13,%rax), %rax
    leaq (%rax,%r15,8), %rax
    movsd (%rax), %xmm3      /* s3 */

    movq %r14, %rax
    addq $112, %rax
    leaq (%r13,%rax), %rax
    leaq (%rax,%r15,8), %rax
    movsd (%rax), %xmm4      /* s4 */

    /* b1 */
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LFOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LTHREE(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 104(%rbx)   /* b1 */

    /* b2 */
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 112(%rbx)   /* b2 */

    /* b3 */
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm5

    movsd %xmm2, %xmm6
    mulsd .LTHREE(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .LFOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 120(%rbx)   /* b3 */

    movsd 104(%rbx), %xmm5
    subsd 120(%rbx), %xmm5
    andpd .LABS_MASK(%rip), %xmm5
    movsd %xmm5, 128(%rbx)   /* tau */

    movsd 104(%rbx), %xmm6
    addsd .LEPS36(%rip), %xmm6
    movsd 128(%rbx), %xmm7
    divsd %xmm6, %xmm7
    addsd .LONE(%rip), %xmm7
    movsd %xmm7, 136(%rbx)   /* c1 */

    movsd 112(%rbx), %xmm6
    addsd .LEPS36(%rip), %xmm6
    movsd 128(%rbx), %xmm7
    divsd %xmm6, %xmm7
    addsd .LONE(%rip), %xmm7
    movsd %xmm7, 144(%rbx)   /* c2 */

    movsd 120(%rbx), %xmm6
    addsd .LEPS36(%rip), %xmm6
    movsd 128(%rbx), %xmm7
    divsd %xmm6, %xmm7
    addsd .LONE(%rip), %xmm7
    movsd %xmm7, 152(%rbx)   /* c3 */

    /* right candidates */
    movsd %xmm0, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LSEVEN(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LELEVEN(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, 160(%rbx)   /* r1 */

    movsd %xmm1, %xmm5
    xorpd .LNEGMASK(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, 168(%rbx)   /* r2 */

    movsd %xmm2, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, 176(%rbx)   /* r3 */

    movsd 136(%rbx), %xmm5
    mulsd .LP1(%rip), %xmm5
    movsd 144(%rbx), %xmm6
    mulsd .LP6(%rip), %xmm6
    movsd 152(%rbx), %xmm7
    mulsd .LP3(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    movsd 160(%rbx), %xmm8
    mulsd %xmm5, %xmm8
    movsd 168(%rbx), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    movsd 176(%rbx), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 184(%rbx)   /* right premix */

    /* left candidates */
    movsd %xmm0, %xmm5
    xorpd .LNEGMASK(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, 192(%rbx)   /* l1 */

    movsd %xmm1, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, 200(%rbx)   /* l2 */

    movsd %xmm2, %xmm5
    mulsd .LELEVEN(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LSEVEN(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, 208(%rbx)   /* l3 */

    movsd 136(%rbx), %xmm5
    mulsd .LP3(%rip), %xmm5
    movsd 144(%rbx), %xmm6
    mulsd .LP6(%rip), %xmm6
    movsd 152(%rbx), %xmm7
    mulsd .LP1(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    movsd 192(%rbx), %xmm8
    mulsd %xmm5, %xmm8
    movsd 200(%rbx), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    movsd 208(%rbx), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 216(%rbx)   /* left premix */

    /* mix */
    movsd 96(%rbx), %xmm10   /* coeff */
    movsd .LONE(%rip), %xmm11
    subsd %xmm10, %xmm11

    movsd 184(%rbx), %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12      /* right mixed */

    movsd 216(%rbx), %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13      /* left mixed */

    movsd %xmm12, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm13, %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    ja .mono_ok
    movsd %xmm2, %xmm12
    movsd %xmm2, %xmm13
.mono_ok:

    cmpq $0, %r15
    jne .not_dens
    movsd 40(%rbx), %xmm14
    maxsd %xmm14, %xmm12
    maxsd %xmm14, %xmm13
    jmp .store_vals
.not_dens:
    cmpq $4, %r15
    jne .store_vals
    movsd 48(%rbx), %xmm14
    maxsd %xmm14, %xmm12
    maxsd %xmm14, %xmm13
.store_vals:

    /* storage offset = (c+1)*56 + var*8 */
    movq %r12, %r9
    addq $1, %r9
    imulq $56, %r9
    leaq (%r9,%r15,8), %r9

    movq 80(%rbx), %rax
    addq %r9, %rax
    movsd %xmm12, (%rax)     /* L array (right-face) */

    movq 88(%rbx), %rax
    addq %r9, %rax
    movsd %xmm13, (%rax)     /* R array (left-face) */

    incq %r15
    cmpq $7, %r15
    jl .var_loop

    incq %r12
    jmp .recon_loop
.recon_done:

    /* ============ STEP 3 & 4 ============ */
    xorq %rbp, %rbp          /* face f, 0..n */
.face_loop:
    movq 0(%rbx), %rax
    cmpq %rax, %rbp
    jg .face_done

    movq %rbp, %r12
    imulq $56, %r12
    movq 80(%rbx), %r13
    addq %r12, %r13           /* left state pointer */

    movq %rbp, %r14
    addq $1, %r14
    imulq $56, %r14
    movq 88(%rbx), %r15
    addq %r14, %r15           /* right state pointer */

    movsd 0(%r13), %xmm0
    movsd 32(%r13), %xmm1
    movsd 0(%r15), %xmm2
    movsd 32(%r15), %xmm3

    movsd %xmm0, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm1, %xmm4
    minsd %xmm3, %xmm4
    movsd 32(%rbx), %xmm5     /* tiny */
    comisd %xmm5, %xmm4
    jae .do_riemann

    movq 64(%rbx), %rax
    movq %rbp, %rcx
    imulq $40, %rcx
    addq %rcx, %rax
    xorpd %xmm0, %xmm0
    movapd %xmm0, (%rax)
    movapd %xmm0, 16(%rax)
    movsd %xmm0, 32(%rax)
    jmp .after_riemann

.do_riemann:
    movsd 0(%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd 16(%r13), %xmm2
    movsd 24(%r13), %xmm3
    movsd 32(%r13), %xmm4
    movsd 40(%r13), %xmm5
    movsd 48(%r13), %xmm6

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, 224(%rbx)    /* csL */

    movsd %xmm0, 232(%rbx)
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 240(%rbx)
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    movsd %xmm8, 248(%rbx)
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 256(%rbx)
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    mulsd .LHALF(%rip), %xmm8
    mulsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, 264(%rbx)    /* cL4 */

    movsd 232(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 272(%rbx)    /* fL0 */
    movsd 240(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, 280(%rbx)    /* fL1 */
    movsd 248(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 288(%rbx)    /* fL2 */
    movsd 256(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 296(%rbx)    /* fL3 */
    movsd 264(%rbx), %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 304(%rbx)    /* fL4 */

    movsd 0(%r15), %xmm0
    movsd 8(%r15), %xmm1
    movsd 16(%r15), %xmm2
    movsd 24(%r15), %xmm3
    movsd 32(%r15), %xmm4
    movsd 40(%r15), %xmm5
    movsd 48(%r15), %xmm6

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, 312(%rbx)    /* csR */

    movsd %xmm0, 320(%rbx)
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 328(%rbx)
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    movsd %xmm8, 336(%rbx)
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 344(%rbx)
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    mulsd .LHALF(%rip), %xmm8
    mulsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, 352(%rbx)    /* cR4 */

    movsd 320(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 360(%rbx)    /* fR0 */
    movsd 328(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, 368(%rbx)    /* fR1 */
    movsd 336(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 376(%rbx)    /* fR2 */
    movsd 344(%rbx), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 384(%rbx)    /* fR3 */
    movsd 352(%rbx), %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, 392(%rbx)    /* fR4 */

    movsd 8(%r13), %xmm10
    movsd 224(%rbx), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd 8(%r15), %xmm13
    movsd 312(%rbx), %xmm14
    movsd %xmm13, %xmm15
    subsd %xmm14, %xmm15
    movsd %xmm12, %xmm0
    minsd %xmm15, %xmm0
    movsd %xmm0, 400(%rbx)    /* SL */

    movsd %xmm10, %xmm1
    addsd %xmm11, %xmm1
    movsd %xmm13, %xmm2
    addsd %xmm14, %xmm2
    movsd %xmm1, %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 408(%rbx)    /* SR */

    movq 16(%rbx), %rax       /* shock */
    movq %rbp, %rcx
    movq (%rax,%rcx,8), %rdx  /* shock[f] = cell f-1 */
    movq %rbp, %rcx
    addq $1, %rcx
    movq (%rax,%rcx,8), %r8
    orq %r8, %rdx
    movq %rdx, 416(%rbx)      /* shockflag */

    movq 24(%rbx), %rax
    cmpq $0, %rax
    je .not_hybrid_path
    cmpq $0, 416(%rbx)
    je .not_hybrid_path

    movsd 400(%rbx), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hll_left
    movsd 408(%rbx), %xmm0
    comisd %xmm1, %xmm0
    jb .hll_right

    movq $0, %r9
.hll_loop:
    movsd 272(%rbx,%r9,8), %xmm2
    movsd 360(%rbx,%r9,8), %xmm3
    movsd 408(%rbx), %xmm4
    movsd 400(%rbx), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm4, %xmm8
    mulsd %xmm5, %xmm8
    movsd 320(%rbx,%r9,8), %xmm9
    movsd 232(%rbx,%r9,8), %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6
    movsd %xmm4, %xmm11
    subsd %xmm5, %xmm11
    divsd %xmm11, %xmm6
    movsd %xmm6, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hll_loop
    jmp .store_riemann_flux

.hll_left:
    movq $0, %r9
.hllL_loop:
    movsd 272(%rbx,%r9,8), %xmm0
    movsd %xmm0, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllL_loop
    jmp .store_riemann_flux
.hll_right:
    movq $0, %r9
.hllR_loop:
    movsd 360(%rbx,%r9,8), %xmm0
    movsd %xmm0, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllR_loop
    jmp .store_riemann_flux

.not_hybrid_path:
    movsd 400(%rbx), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_mid
    movq $0, %r9
.hllc_left_loop:
    movsd 272(%rbx,%r9,8), %xmm0
    movsd %xmm0, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllc_left_loop
    jmp .store_riemann_flux

.hllc_mid:
    movsd 408(%rbx), %xmm0
    comisd %xmm1, %xmm0
    ja .hllc_cont
    movq $0, %r9
.hllc_right_loop:
    movsd 360(%rbx,%r9,8), %xmm0
    movsd %xmm0, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllc_right_loop
    jmp .store_riemann_flux

.hllc_cont:
    movsd 0(%r13), %xmm0
    movsd 400(%rbx), %xmm1
    movsd 8(%r13), %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 464(%rbx)    /* mL */

    movsd 0(%r15), %xmm0
    movsd 408(%rbx), %xmm1
    movsd 8(%r15), %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, 472(%rbx)    /* mR */

    movsd 472(%rbx), %xmm0
    movsd 8(%r15), %xmm1
    mulsd %xmm1, %xmm0
    movsd 464(%rbx), %xmm2
    movsd 8(%r13), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd 32(%r13), %xmm4
    addsd %xmm4, %xmm0
    movsd 32(%r15), %xmm5
    subsd %xmm5, %xmm0
    movsd 472(%rbx), %xmm6
    subsd 464(%rbx), %xmm6
    divsd %xmm6, %xmm0
    movsd %xmm0, 480(%rbx)    /* qs */

    movsd 480(%rbx), %xmm0
    movsd 8(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd 464(%rbx), %xmm0
    addsd 32(%r13), %xmm0
    movsd %xmm0, 488(%rbx)    /* ps */

    xorpd %xmm7, %xmm7
    movsd 480(%rbx), %xmm0
    comisd %xmm7, %xmm0
    jb .use_right_star

    movq %r13, %r14            /* side pointer in r14 (free now) */
    movsd 400(%rbx), %xmm1
    movsd %xmm1, 496(%rbx)     /* S */
    movq $0, 504(%rbx)         /* side selector 0=left */
    jmp .compute_star

.use_right_star:
    movq %r15, %r14
    movsd 408(%rbx), %xmm1
    movsd %xmm1, 496(%rbx)
    movq $1, 504(%rbx)

.compute_star:
    movsd 8(%r14), %xmm2        /* u of side */
    movsd 496(%rbx), %xmm3      /* S */
    movsd %xmm3, %xmm4
    subsd %xmm2, %xmm4           /* k */
    movsd %xmm3, %xmm5
    subsd 480(%rbx), %xmm5       /* d = S - qs */

    movsd 0(%r14), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, 512(%rbx)        /* star0 */

    movsd 480(%rbx), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, 520(%rbx)        /* star1 */

    movsd 16(%r14), %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, 528(%rbx)       /* star2 */

    movsd 24(%r14), %xmm12
    movsd %xmm7, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, 536(%rbx)       /* star3 */

    movq 504(%rbx), %rax
    cmpq $0, %rax
    jne .side_right_e
    movsd 264(%rbx), %xmm14       /* cL4 */
    jmp .side_e_done
.side_right_e:
    movsd 352(%rbx), %xmm14       /* cR4 */
.side_e_done:
    movsd %xmm14, %xmm15
    mulsd %xmm4, %xmm15
    movsd 488(%rbx), %xmm0
    mulsd 480(%rbx), %xmm0
    addsd %xmm0, %xmm15
    movsd 32(%r14), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm15
    divsd %xmm5, %xmm15
    movsd %xmm15, 544(%rbx)        /* star4 */

    movq 504(%rbx), %rax
    cmpq $0, %rax
    jne .use_right_data

    movq $0, %r9
.starL_loop:
    movsd 272(%rbx,%r9,8), %xmm0
    movsd 512(%rbx,%r9,8), %xmm1
    movsd 232(%rbx,%r9,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd 496(%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .starL_loop
    jmp .store_riemann_flux

.use_right_data:
    movq $0, %r9
.starR_loop:
    movsd 360(%rbx,%r9,8), %xmm0
    movsd 512(%rbx,%r9,8), %xmm1
    movsd 320(%rbx,%r9,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd 496(%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 424(%rbx,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .starR_loop

.store_riemann_flux:
    movq 64(%rbx), %rax
    movq %rbp, %rcx
    imulq $40, %rcx
    addq %rcx, %rax
    movq $0, %r9
.store_flux_loop:
    movsd 424(%rbx,%r9,8), %xmm0
    movsd %xmm0, (%rax,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .store_flux_loop

.after_riemann:
    movsd 56(%rbx), %xmm0     /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .face_next

    movq 8(%rbx), %r13        /* q */
    movq %rbp, %rax
    addq $2, %rax
    imulq $56, %rax
    addq %r13, %rax           /* ptr to cell A (f-1) */

    movq %rbp, %rcx
    addq $3, %rcx
    imulq $56, %rcx
    addq %r13, %rcx           /* ptr to cell B (f) */

    movsd 8(%rax), %xmm2
    movsd 8(%rcx), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, 552(%rbx)    /* nu */

    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 48(%rax), %xmm6

    movsd %xmm0, 560(%rbx)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 568(%rbx)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 576(%rbx)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 584(%rbx)
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd .LHALF(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 592(%rbx)    /* A4 */

    movsd 0(%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    movsd 16(%rcx), %xmm2
    movsd 24(%rcx), %xmm3
    movsd 48(%rcx), %xmm9

    movsd %xmm0, 600(%rbx)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 608(%rbx)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 616(%rbx)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 624(%rbx)
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd .LHALF(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm9, %xmm7
    movsd %xmm7, 632(%rbx)    /* B4 */

    movq 64(%rbx), %rax
    movq %rbp, %rcx
    imulq $40, %rcx
    addq %rcx, %rax

    movq $0, %r9
.visc_loop:
    movsd 560(%rbx,%r9,8), %xmm0
    movsd 600(%rbx,%r9,8), %xmm1
    subsd %xmm1, %xmm0
    mulsd 552(%rbx), %xmm0
    movsd (%rax,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .visc_loop

.face_next:
    incq %rbp
    jmp .face_loop
.face_done:

    movq %r11, %r10            /* restore rsp: need original frame */
    addq $640, %rbx
    movq %rbx, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 16
.LABS_MASK:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.align 16
.LNEGMASK:     .quad 0x8000000000000000, 0x0000000000000000
.align 8
.LTINY99:      .double 1e-99
.LC085:        .double 0.85
.LC075:        .double 0.75
.LINV010:      .double 10.0
.LINV050:      .double 2.0
.LONE:         .double 1.0
.L13_12:       .double 1.0833333333333333
.LQUARTER:     .double 0.25
.LFOUR:        .double 4.0
.LTHREE:       .double 3.0
.LTWO:         .double 2.0
.LSEVEN:       .double 7.0
.LELEVEN:      .double 11.0
.LFIVE:        .double 5.0
.LINV6:        .double 0.16666666666666666
.LP1:          .double 0.1
.LP6:          .double 0.6
.LP3:          .double 0.3
.LEPS36:       .double 1e-36
.LHALF:        .double 0.5

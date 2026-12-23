/* call-id: 835495 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/*
void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                  double tiny, double smalldens, double smallpres,
                  double cvisc, double *flux)

Args (SysV):
  rdi = n
  rsi = q
  rdx = shock
  rcx = hybrid
  xmm0 = tiny
  xmm1 = smalldens
  xmm2 = smallpres
  xmm3 = cvisc
  r9 = flux  (actually flux is 9th arg, passed on stack since first 6 int/ptr regs used:
     rdi,rsi,rdx,rcx used for n,q,shock,hybrid; xmm0-3 for doubles;
     flux is next pointer arg -> goes in r8? Let's recompute classification.)
*/

/*
SysV x86-64 argument classification:
 n          -> INTEGER -> rdi
 q          -> INTEGER -> rsi
 shock      -> INTEGER -> rdx
 hybrid     -> INTEGER -> rcx
 tiny       -> SSE -> xmm0
 smalldens  -> SSE -> xmm1
 smallpres  -> SSE -> xmm2
 cvisc      -> SSE -> xmm3
 flux       -> INTEGER -> r8
*/

.equ CELLOFF, 3   /* cell -3 maps to index 0 */

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp

    /* save args */
    movq %rdi, -8(%rsp)    /* n */
    movq %rsi, -16(%rsp)   /* q */
    movq %rdx, -24(%rsp)   /* shock */
    movq %rcx, -32(%rsp)   /* hybrid */
    movsd %xmm0, -40(%rsp) /* tiny */
    movsd %xmm1, -48(%rsp) /* smalldens */
    movsd %xmm2, -56(%rsp) /* smallpres */
    movsd %xmm3, -64(%rsp) /* cvisc */
    movq %r8, -72(%rsp)    /* flux */

    /* We need storage for per-cell right/left reconstructed states
       for cells -1..n (n+2 cells), 7 doubles each, for L and R. */
    movq -8(%rsp), %rax
    add $2, %rax           /* n+2 cells: indices -1..n */
    movq %rax, -80(%rsp)   /* ncells */

    /* allocate on stack: need 7*ncells*8 *2 (L and R) bytes.
       Use malloc-free approach: just use a big stack buffer via sub rsp with runtime size. */
    movq -80(%rsp), %rax
    imulq $56, %rax        /* 7*8 per cell */
    movq %rax, %r10
    /* we'll allocate 2*r10 bytes for L and R arrays, 16-aligned */
    leaq (%r10,%r10), %r11
    addq $31, %r11
    andq $-16, %r11
    subq %r11, %rsp
    movq %rsp, -88(%rsp)    /* base of L array (right-face states), cell idx offset -1 => base */
    movq -88(%rsp), %rax
    addq %r10, %rax
    movq %rax, -96(%rsp)    /* base of R array (left-face states) */

    /* ============ STEP 1 & 2 combined: compute flattening coeff, reconstruct, store L/R ============ */
    /* loop c from -1 to n inclusive */
    movq $-1, %r12          /* c */
.recon_loop:
    movq -8(%rsp), %rax
    cmpq %rax, %r12
    jg .recon_done

    /* --- Step 1: flattening coefficient for cell c --- */
    /* need pressure of c-2,c-1,c,c+1,c+2 and gamma of c, and xvel of c, c+1 */
    movq -16(%rsp), %r13    /* q base */

    /* index helper: cell idx -> byte offset = (idx+3)*56 */
    movq %r12, %rax
    addq $3, %rax
    imulq $56, %rax
    movq %rax, %rbx         /* offset of cell c */

    /* pressure offset = +32 (idx4: density0,xv1,yv2,zv3,pres4,gamma5,ie6) => 4*8=32 */
    movq %rbx, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm10    /* p[c] */

    /* p[c-1] */
    movq %rbx, %rax
    subq $56, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm11

    /* p[c+1] */
    movq %rbx, %rax
    addq $56, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm12

    /* p[c-2] */
    movq %rbx, %rax
    subq $112, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm13

    /* p[c+2] */
    movq %rbx, %rax
    addq $112, %rax
    addq $32, %rax
    addq %r13, %rax
    movsd (%rax), %xmm14

    /* d = |p[c+1]-p[c-1]| */
    movsd %xmm12, %xmm1
    subsd %xmm11, %xmm1
    movapd %xmm1, %xmm2
    andpd .LABS_MASK(%rip), %xmm2   /* xmm2 = d */

    /* denom = |p[c+2]-p[c-2]|, at least 1e-99 */
    movsd %xmm14, %xmm3
    subsd %xmm13, %xmm3
    andpd .LABS_MASK(%rip), %xmm3
    movsd .LTINY99(%rip), %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5       /* b */

    /* gamma[c] offset +40 */
    movq %rbx, %rax
    addq $40, %rax
    addq %r13, %rax
    movsd (%rax), %xmm6      /* gamma */

    movsd %xmm6, %xmm7
    mulsd %xmm10, %xmm7      /* gamma * p[c] */
    movsd %xmm2, %xmm8
    divsd %xmm7, %xmm8       /* z */

    /* xvel offset +8 */
    movq %rbx, %rax
    addq $8, %rax
    addq %r13, %rax
    movsd (%rax), %xmm9      /* u[c] */

    movq %rbx, %rax
    addq $56, %rax
    addq $8, %rax
    addq %r13, %rax
    movsd (%rax), %xmm15     /* u[c+1] */

    /* compare u[c+1] < u[c] */
    comisd %xmm9, %xmm15
    jae .flat_one

    /* term1 = clamp01((0.85-b)/0.10) */
    movsd .LC085(%rip), %xmm1
    subsd %xmm5, %xmm1
    mulsd .LINV010(%rip), %xmm1
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm1
    movsd .LONE(%rip), %xmm4
    minsd %xmm4, %xmm1       /* term1 clamped 0..1 */

    /* term2 = min((0.75-z)/0.50, 1.0)  -- "capped at 1" only, per spec */
    movsd .LC075(%rip), %xmm2
    subsd %xmm8, %xmm2
    mulsd .LINV050(%rip), %xmm2
    minsd %xmm4, %xmm2       /* term2 capped at 1 */

    /* coeff = max(term1,term2), capped at 1 */
    maxsd %xmm2, %xmm1
    minsd %xmm4, %xmm1
    jmp .flat_store

.flat_one:
    movsd .LONE(%rip), %xmm1

.flat_store:
    movsd %xmm1, -104(%rsp)  /* flatten coeff for this c */

    /* --- Step 2: reconstruction for each of 7 vars --- */
    xorq %r14, %r14          /* var index 0..6 */
.var_loop:
    /* load s0..s4 = var at cells c-2..c+2 */
    movq %rbx, %rax
    subq $112, %rax
    addq %r14, %rax
    imulq $1, %r14           /* no-op */
    /* compute addresses: base = q + offset_of_cell + var*8 */
    movq %rbx, %r15
    subq $112, %r15
    leaq (%r13,%r15), %rax
    leaq (%rax,%r14,8), %rax
    movsd (%rax), %xmm0      /* s0 */

    movq %rbx, %r15
    subq $56, %r15
    leaq (%r13,%r15), %rax
    leaq (%rax,%r14,8), %rax
    movsd (%rax), %xmm1      /* s1 */

    leaq (%r13,%rbx), %rax
    leaq (%rax,%r14,8), %rax
    movsd (%rax), %xmm2      /* s2 */

    movq %rbx, %r15
    addq $56, %r15
    leaq (%r13,%r15), %rax
    leaq (%rax,%r14,8), %rax
    movsd (%rax), %xmm3      /* s3 */

    movq %rbx, %r15
    addq $112, %r15
    leaq (%r13,%r15), %rax
    leaq (%rax,%r14,8), %rax
    movsd (%rax), %xmm4      /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5       /* s0-2s1+s2 */
    mulsd %xmm5, %xmm5
    mulsd .L13_12(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .LFOUR(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .LTHREE(%rip), %xmm7
    addsd %xmm7, %xmm6       /* s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd .LQUARTER(%rip), %xmm6
    addsd %xmm6, %xmm5       /* b1 */
    movsd %xmm5, -112(%rsp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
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
    addsd %xmm6, %xmm5       /* b2 */
    movsd %xmm5, -120(%rsp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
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
    addsd %xmm6, %xmm5       /* b3 */
    movsd %xmm5, -128(%rsp)

    /* tau = |b1-b3| */
    movsd -112(%rsp), %xmm5
    subsd -128(%rsp), %xmm5
    andpd .LABS_MASK(%rip), %xmm5
    movsd %xmm5, -136(%rsp)  /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    movsd -112(%rsp), %xmm6
    addsd .LEPS36(%rip), %xmm6
    movsd -136(%rsp), %xmm7
    divsd %xmm6, %xmm7
    addsd .LONE(%rip), %xmm7
    movsd %xmm7, -144(%rsp)  /* c1 */

    movsd -120(%rsp), %xmm6
    addsd .LEPS36(%rip), %xmm6
    movsd -136(%rsp), %xmm7
    divsd %xmm6, %xmm7
    addsd .LONE(%rip), %xmm7
    movsd %xmm7, -152(%rsp)  /* c2 */

    movsd -128(%rsp), %xmm6
    addsd .LEPS36(%rip), %xmm6
    movsd -136(%rsp), %xmm7
    divsd %xmm6, %xmm7
    addsd .LONE(%rip), %xmm7
    movsd %xmm7, -160(%rsp)  /* c3 */

    /* Right side candidates */
    /* r1 = (2s0 -7s1 +11s2)/6 */
    movsd %xmm0, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LSEVEN(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LELEVEN(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, -168(%rsp)  /* r1 */

    /* r2 = (-s1+5s2+2s3)/6 */
    movsd %xmm1, %xmm5
    xorpd .LNEGMASK(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, -176(%rsp)  /* r2 */

    /* r3 = (2s2+5s3-s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, -184(%rsp)  /* r3 */

    /* weights wr1=0.1*c1, wr2=0.6*c2, wr3=0.3*c3, normalize */
    movsd -144(%rsp), %xmm5
    mulsd .LP1(%rip), %xmm5    /* wr1 */
    movsd -152(%rsp), %xmm6
    mulsd .LP6(%rip), %xmm6    /* wr2 */
    movsd -160(%rsp), %xmm7
    mulsd .LP3(%rip), %xmm7    /* wr3 */
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8         /* sum */
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    /* right = r1*wr1+r2*wr2+r3*wr3 */
    movsd -168(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    movsd -176(%rsp), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    movsd -184(%rsp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8       /* right (pre-mix) */
    movsd %xmm8, -192(%rsp)

    /* Left side candidates */
    /* l1 = (-s0+5s1+2s2)/6 */
    movsd %xmm0, %xmm5
    xorpd .LNEGMASK(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, -200(%rsp)  /* l1 */

    /* l2 = (2s1+5s2-s3)/6 */
    movsd %xmm1, %xmm5
    mulsd .LTWO(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .LFIVE(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, -208(%rsp)  /* l2 */

    /* l3 = (11s2-7s3+2s4)/6 */
    movsd %xmm2, %xmm5
    mulsd .LELEVEN(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .LSEVEN(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .LTWO(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LINV6(%rip), %xmm5
    movsd %xmm5, -216(%rsp)  /* l3 */

    /* weights wl1=0.3*c1, wl2=0.6*c2, wl3=0.1*c3, normalize */
    movsd -144(%rsp), %xmm5
    mulsd .LP3(%rip), %xmm5
    movsd -152(%rsp), %xmm6
    mulsd .LP6(%rip), %xmm6
    movsd -160(%rsp), %xmm7
    mulsd .LP1(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7
    movsd -200(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    movsd -208(%rsp), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    movsd -216(%rsp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8       /* left (pre-mix) */
    movsd %xmm8, -224(%rsp)

    /* mix with flatten coeff: value = coef*value + (1-coef)*s2 */
    movsd -104(%rsp), %xmm10  /* coeff */
    movsd .LONE(%rip), %xmm11
    subsd %xmm10, %xmm11      /* 1-coeff */

    movsd -192(%rsp), %xmm12  /* right pre-mix */
    mulsd %xmm10, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12      /* right mixed */

    movsd -224(%rsp), %xmm13  /* left pre-mix */
    mulsd %xmm10, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm13      /* left mixed */

    /* monotonic check: (right-s2)*(s2-left) <= 0 -> both = s2 */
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

    /* density clamp (var 0) and pressure clamp (var 4) */
    cmpq $0, %r14
    jne .not_dens
    movsd -48(%rsp), %xmm14   /* smalldens */
    maxsd %xmm14, %xmm12
    maxsd %xmm14, %xmm13
    jmp .store_vals
.not_dens:
    cmpq $4, %r14
    jne .store_vals
    movsd -56(%rsp), %xmm14   /* smallpres */
    maxsd %xmm14, %xmm12
    maxsd %xmm14, %xmm13
.store_vals:

    /* store into L array (right-face val) and R array (left-face val)
       cell index for storage: (c - (-1)) -> position = c+1, each cell 7 doubles */
    movq %r12, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %r14, %rax
    imulq $1, %r14
    /* offset_in_bytes = (c+1)*56 + var*8 */
    movq %r12, %r15
    addq $1, %r15
    imulq $56, %r15
    leaq (%r15,%r14,8), %r15

    movq -88(%rsp), %rax
    addq %r15, %rax
    movsd %xmm12, (%rax)     /* L (right-face) array */

    movq -96(%rsp), %rax
    addq %r15, %rax
    movsd %xmm13, (%rax)     /* R (left-face) array */

    incq %r14
    cmpq $7, %r14
    jl .var_loop

    incq %r12
    jmp .recon_loop
.recon_done:

    /* ============ STEP 3 & 4: per-face Riemann solve + viscosity ============ */
    xorq %rbp, %rbp          /* face f, 0..n */
.face_loop:
    movq -8(%rsp), %rax
    cmpq %rax, %rbp
    jg .face_done

    /* left state = L array entry for cell f-1  -> storage pos = (f-1+1)=f */
    movq %rbp, %r12
    imulq $56, %r12
    movq -88(%rsp), %r13
    addq %r12, %r13           /* pointer to left state (7 doubles) */

    /* right state = R array entry for cell f -> storage pos = f+1 */
    movq %rbp, %r14
    addq $1, %r14
    imulq $56, %r14
    movq -96(%rsp), %r15
    addq %r14, %r15           /* pointer to right state */

    /* load densities/pressures */
    movsd 0(%r13), %xmm0    /* rhoL */
    movsd 32(%r13), %xmm1   /* pL */
    movsd 0(%r15), %xmm2    /* rhoR */
    movsd 32(%r15), %xmm3   /* pR */

    movsd %xmm0, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm1, %xmm4
    minsd %xmm3, %xmm4       /* min of 4 */
    movsd -40(%rsp), %xmm5   /* tiny */
    comisd %xmm5, %xmm4
    jae .do_riemann

    /* flux = 0 */
    movq -72(%rsp), %rax
    movq %rbp, %rcx
    imulq $40, %rcx
    addq %rcx, %rax
    xorpd %xmm0, %xmm0
    movapd %xmm0, (%rax)
    movapd %xmm0, 16(%rax)
    movsd %xmm0, 32(%rax)
    jmp .after_riemann

.do_riemann:
    /* compute left side quantities */
    movsd 0(%r13), %xmm0    /* rhoL */
    movsd 8(%r13), %xmm1    /* uL */
    movsd 16(%r13), %xmm2   /* vL */
    movsd 24(%r13), %xmm3   /* wL */
    movsd 32(%r13), %xmm4   /* pL */
    movsd 40(%r13), %xmm5   /* gammaL */
    movsd 48(%r13), %xmm6   /* ieL */

    /* soundL = sqrt(gamma*p/rho) */
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7      /* csL */
    movsd %xmm7, -232(%rsp)

    /* conserved left: c0=rho,c1=rho*u,c2=rho*v,c3=rho*w,c4=0.5rho(u^2+v^2+w^2)+ie */
    movsd %xmm0, -240(%rsp)         /* cL0 */
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -248(%rsp)         /* cL1 */
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    movsd %xmm8, -256(%rsp)         /* cL2 */
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, -264(%rsp)         /* cL3 */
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
    movsd %xmm8, -272(%rsp)         /* cL4 (energy) */

    /* physical flux left: f0=c0*u, f1=c1*u+p, f2=c2*u, f3=c3*u, f4=(E+p)*u */
    movsd -240(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -280(%rsp)        /* fL0 */
    movsd -248(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, -288(%rsp)        /* fL1 */
    movsd -256(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -296(%rsp)        /* fL2 */
    movsd -264(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -304(%rsp)        /* fL3 */
    movsd -272(%rsp), %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -312(%rsp)        /* fL4 */

    /* right side */
    movsd 0(%r15), %xmm0    /* rhoR */
    movsd 8(%r15), %xmm1    /* uR */
    movsd 16(%r15), %xmm2   /* vR */
    movsd 24(%r15), %xmm3   /* wR */
    movsd 32(%r15), %xmm4   /* pR */
    movsd 40(%r15), %xmm5   /* gammaR */
    movsd 48(%r15), %xmm6   /* ieR */

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, -320(%rsp)   /* csR */

    movsd %xmm0, -328(%rsp)
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -336(%rsp)
    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    movsd %xmm8, -344(%rsp)
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, -352(%rsp)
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
    movsd %xmm8, -360(%rsp)   /* cR4 */

    movsd -328(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -368(%rsp)   /* fR0 */
    movsd -336(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, -376(%rsp)   /* fR1 */
    movsd -344(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -384(%rsp)   /* fR2 */
    movsd -352(%rsp), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -392(%rsp)   /* fR3 */
    movsd -360(%rsp), %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, -400(%rsp)   /* fR4 */

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd 8(%r13), %xmm10    /* uL */
    movsd -232(%rsp), %xmm11 /* csL */
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12     /* uL-csL */
    movsd 8(%r15), %xmm13    /* uR */
    movsd -320(%rsp), %xmm14 /* csR */
    movsd %xmm13, %xmm15
    subsd %xmm14, %xmm15     /* uR-csR */
    movsd %xmm12, %xmm0
    minsd %xmm15, %xmm0
    movsd %xmm0, -408(%rsp)  /* SL */

    movsd %xmm10, %xmm1
    addsd %xmm11, %xmm1      /* uL+csL */
    movsd %xmm13, %xmm2
    addsd %xmm14, %xmm2      /* uR+csR */
    movsd %xmm1, %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, -416(%rsp)  /* SR */

    /* determine shock flag: shock[f-1+1] or shock[f+1] -> shock array index for cell i is i+1 */
    movq -24(%rsp), %rax     /* shock */
    movq %rbp, %rcx          /* f-1 +1 = f */
    movq (%rax,%rcx,8), %rdx /* shock[f] = shock flag of cell f-1 */
    movq %rbp, %rcx
    addq $1, %rcx            /* f+1+1? cell f -> index f+1 */
    movq (%rax,%rcx,8), %r8
    orq %r8, %rdx
    movq %rdx, -424(%rsp)    /* shockflag */

    movq -32(%rsp), %rax     /* hybrid */
    cmpq $0, %rax
    je .not_hybrid_path
    cmpq $0, -424(%rsp)
    je .not_hybrid_path

    /* HLL hybrid branch */
    movsd -408(%rsp), %xmm0  /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hll_left             /* SL > 0 */
    movsd -416(%rsp), %xmm0  /* SR */
    comisd %xmm1, %xmm0
    jb .hll_right            /* SR < 0 */

    /* HLL average */
    movq $0, %r9
.hll_loop:
    movsd -280(%rsp,%r9,8), %xmm2   /* fL[r9] */
    movsd -368(%rsp,%r9,8), %xmm3   /* fR[r9] */
    movsd -416(%rsp), %xmm4         /* SR */
    movsd -408(%rsp), %xmm5         /* SL */
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6               /* SR*fL */
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7               /* SL*fR */
    subsd %xmm7, %xmm6
    movsd %xmm4, %xmm8
    mulsd %xmm5, %xmm8                /* SR*SL */
    movsd -328(%rsp,%r9,8), %xmm9     /* cR[r9] (densities array base -328 aligns with cR0..cR4 at offsets 0,8,16,24,32)*/
    movsd -240(%rsp,%r9,8), %xmm10    /* cL[r9] */
    subsd %xmm10, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6
    movsd %xmm4, %xmm11
    subsd %xmm5, %xmm11
    divsd %xmm11, %xmm6
    movsd %xmm6, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hll_loop
    jmp .store_riemann_flux

.hll_left:
    movq $0, %r9
.hllL_loop:
    movsd -280(%rsp,%r9,8), %xmm0
    movsd %xmm0, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllL_loop
    jmp .store_riemann_flux
.hll_right:
    movq $0, %r9
.hllR_loop:
    movsd -368(%rsp,%r9,8), %xmm0
    movsd %xmm0, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllR_loop
    jmp .store_riemann_flux

.not_hybrid_path:
    /* HLLC */
    movsd -408(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_mid
    /* SL >= 0 : left flux */
    movq $0, %r9
.hllc_left_loop:
    movsd -280(%rsp,%r9,8), %xmm0
    movsd %xmm0, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllc_left_loop
    jmp .store_riemann_flux

.hllc_mid:
    movsd -416(%rsp), %xmm0
    comisd %xmm1, %xmm0
    ja .hllc_cont
    /* SR < 0: right flux */
    movq $0, %r9
.hllc_right_loop:
    movsd -368(%rsp,%r9,8), %xmm0
    movsd %xmm0, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .hllc_right_loop
    jmp .store_riemann_flux

.hllc_cont:
    /* mL = rhoL*(SL-uL), mR = rhoR*(SR-uR) */
    movsd 0(%r13), %xmm0     /* rhoL */
    movsd -408(%rsp), %xmm1  /* SL */
    movsd 8(%r13), %xmm2     /* uL */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -440(%rsp)  /* mL */

    movsd 0(%r15), %xmm0     /* rhoR */
    movsd -416(%rsp), %xmm1  /* SR */
    movsd 8(%r15), %xmm2     /* uR */
    movsd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -448(%rsp)  /* mR */

    /* qs = (mR*uR - mL*uL + pL - pR)/(mR-mL) */
    movsd -448(%rsp), %xmm0
    movsd 8(%r15), %xmm1
    mulsd %xmm1, %xmm0        /* mR*uR */
    movsd -440(%rsp), %xmm2
    movsd 8(%r13), %xmm3
    mulsd %xmm3, %xmm2         /* mL*uL */
    subsd %xmm2, %xmm0
    movsd 32(%r13), %xmm4      /* pL */
    addsd %xmm4, %xmm0
    movsd 32(%r15), %xmm5      /* pR */
    subsd %xmm5, %xmm0
    movsd -448(%rsp), %xmm6
    subsd -440(%rsp), %xmm6
    divsd %xmm6, %xmm0
    movsd %xmm0, -456(%rsp)    /* qs */

    /* ps = mL*(qs-uL)+pL */
    movsd -456(%rsp), %xmm0
    movsd 8(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd -440(%rsp), %xmm0
    addsd 32(%r13), %xmm0
    movsd %xmm0, -464(%rsp)    /* ps */

    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0        /* placeholder not used */
    movsd -456(%rsp), %xmm0
    comisd %xmm7, %xmm0
    jb .use_right_star

    /* use left side, S=SL */
    movq %r13, %rbx            /* side pointer */
    movsd -408(%rsp), %xmm1    /* S = SL */
    movsd %xmm1, -472(%rsp)
    movq $0, %r10               /* side selector: 0=left */
    jmp .compute_star

.use_right_star:
    movq %r15, %rbx
    movsd -416(%rsp), %xmm1
    movsd %xmm1, -472(%rsp)
    movq $1, %r10

.compute_star:
    /* k = S-u ; d = S-qs */
    movsd 8(%rbx), %xmm2        /* u of side */
    movsd -472(%rsp), %xmm3     /* S */
    movsd %xmm3, %xmm4
    subsd %xmm2, %xmm4          /* k */
    movsd %xmm3, %xmm5
    subsd -456(%rsp), %xmm5     /* d = S - qs */

    movsd 0(%rbx), %xmm6         /* rho */
    movsd %xmm6, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm5, %xmm7
    movsd %xmm7, -480(%rsp)      /* star0 = rho*k/d */

    movsd -456(%rsp), %xmm8      /* qs */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, -488(%rsp)      /* star1 */

    movsd 16(%rbx), %xmm10        /* v */
    movsd %xmm7, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, -496(%rsp)      /* star2 */

    movsd 24(%rbx), %xmm12        /* w */
    movsd %xmm7, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, -504(%rsp)      /* star3 */

    /* energy of side (cL4 or cR4) */
    cmpq $0, %r10
    jne .side_right_e
    movsd -272(%rsp), %xmm14       /* cL4 */
    jmp .side_e_done
.side_right_e:
    movsd -360(%rsp), %xmm14       /* cR4 */
.side_e_done:
    /* star4 = (E*k + ps*qs - p*u)/d */
    movsd %xmm14, %xmm15
    mulsd %xmm4, %xmm15             /* E*k */
    movsd -464(%rsp), %xmm0
    mulsd -456(%rsp), %xmm0          /* ps*qs */
    addsd %xmm0, %xmm15
    movsd 32(%rbx), %xmm1            /* p of side */
    mulsd %xmm2, %xmm1                /* p*u */
    subsd %xmm1, %xmm15
    divsd %xmm5, %xmm15
    movsd %xmm15, -512(%rsp)          /* star4 */

    /* flux = side flux + S*(star - side conserved) */
    cmpq $0, %r10
    jne .use_right_data
    /* left: flux base -280.., conserved base -240.. */
    movq $0, %r9
.starL_loop:
    movsd -280(%rsp,%r9,8), %xmm0   /* fL[r9] */
    movsd -480(%rsp,%r9,8), %xmm1   /* star[r9] */
    movsd -240(%rsp,%r9,8), %xmm2   /* cL[r9] */
    subsd %xmm2, %xmm1
    mulsd -472(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .starL_loop
    jmp .store_riemann_flux

.use_right_data:
    movq $0, %r9
.starR_loop:
    movsd -368(%rsp,%r9,8), %xmm0
    movsd -480(%rsp,%r9,8), %xmm1
    movsd -328(%rsp,%r9,8), %xmm2
    subsd %xmm2, %xmm1
    mulsd -472(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -432(%rsp,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .starR_loop

.store_riemann_flux:
    movq -72(%rsp), %rax
    movq %rbp, %rcx
    imulq $40, %rcx
    addq %rcx, %rax
    movq $0, %r9
.store_flux_loop:
    movsd -432(%rsp,%r9,8), %xmm0
    movsd %xmm0, (%rax,%r9,8)
    incq %r9
    cmpq $5, %r9
    jl .store_flux_loop

.after_riemann:
    /* ============ Step 4: viscosity ============ */
    movsd -64(%rsp), %xmm0   /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .face_next

    /* cell A = f-1, cell B = f, using q array raw cell values */
    movq -16(%rsp), %r13      /* q */
    movq %rbp, %rax
    addq $2, %rax              /* (f-1)+3 */
    imulq $56, %rax
    addq %r13, %rax            /* ptr to cell A */

    movq %rbp, %rcx
    addq $3, %rcx               /* f+3 */
    imulq $56, %rcx
    addq %r13, %rcx              /* ptr to cell B */

    movsd 8(%rax), %xmm2   /* uA */
    movsd 8(%rcx), %xmm3   /* uB */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4      /* uA-uB */
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4      /* max(uA-uB,0) */
    mulsd %xmm0, %xmm4      /* nu */
    movsd %xmm4, -520(%rsp)

    /* conserved A: rho,rho*u,rho*v,rho*w,0.5rho(u^2+v^2+w^2)+ie */
    movsd 0(%rax), %xmm0    /* rhoA */
    movsd 8(%rax), %xmm1    /* uA */
    movsd 16(%rax), %xmm2   /* vA */
    movsd 24(%rax), %xmm3   /* wA */
    movsd 48(%rax), %xmm6   /* ieA */

    movsd %xmm0, -528(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -536(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -544(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -552(%rsp)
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
    movsd %xmm7, -560(%rsp)

    movsd 0(%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    movsd 16(%rcx), %xmm2
    movsd 24(%rcx), %xmm3
    movsd 48(%rcx), %xmm9

    movsd %xmm0, -568(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -576(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -584(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -592(%rsp)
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
    movsd %xmm7, -600(%rsp)

    movq -72(%rsp), %rax
    movq %rbp, %rcx
    imulq $40, %rcx
    addq %rcx, %rax

    movq $0, %r9
.visc_loop:
    movsd -528(%rsp,%r9,8), %xmm0   /* A[r9] */
    movsd -568(%rsp,%r9,8), %xmm1   /* B[r9] */
    subsd %xmm1, %xmm0
    mulsd -520(%rsp), %xmm0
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

    add $512, %rsp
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

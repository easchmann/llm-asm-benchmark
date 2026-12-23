.text
.globl ni_faceflux
.type ni_faceflux,@function

/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 * q layout: cell i (range -3..n+2) at q + 56*(i+3), 7 doubles:
 *   0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 e
 *
 * Strategy: use a fixed-size stack frame for all persistent state
 * (the "context"), pointed to by callee-saved %r12 for the whole
 * function's lifetime, so nested helper calls (which push/pop other
 * registers) never invalidate offset arithmetic.
 */

.equ CTX_N,        0
.equ CTX_Q,        8
.equ CTX_SHOCK,    16
.equ CTX_HYBRID,   24
.equ CTX_TINY,     32
.equ CTX_SMALLD,   40
.equ CTX_SMALLP,   48
.equ CTX_CVISC,    56
.equ CTX_FLUX,     64
.equ CTX_F,        72
.equ CTX_FLATC,    80       /* flatten coeff scratch */
.equ CTX_S0,       96       /* 5 doubles s0..s4 = 40 bytes */
.equ CTX_POLY,     144      /* 6 doubles: poly1,poly2,poly3,poly1L,poly2L,poly3L = 48 */
.equ CTX_CW,       192      /* 3 doubles c1,c2,c3 = 24 */
.equ CTX_RIGHTVAL, 216      /* raw right value, raw left value = 16 */
.equ CTX_RIGHT,    232      /* 7 doubles right-face state */
.equ CTX_LEFT,     288      /* 7 doubles left-face state */
.equ CTX_LSTATE,   344      /* 7 doubles Riemann-left state */
.equ CTX_RSTATE,   400      /* 7 doubles Riemann-right state */
.equ CTX_FLUXBUF,  456      /* 5 doubles */
.equ CTX_CELLIDX,  496      /* long: cell index for reconstruct_cell */
.equ CTX_SIZE,     512

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $CTX_SIZE, %rsp
    mov %rsp, %r12          /* r12 = context base pointer, fixed for whole function */

    movsd %xmm0, CTX_TINY(%r12)
    movsd %xmm1, CTX_SMALLD(%r12)
    movsd %xmm2, CTX_SMALLP(%r12)
    movsd %xmm3, CTX_CVISC(%r12)
    mov %rdi, CTX_N(%r12)
    mov %rsi, CTX_Q(%r12)
    mov %rdx, CTX_SHOCK(%r12)
    mov %rcx, CTX_HYBRID(%r12)
    mov %r8,  CTX_FLUX(%r12)

    movq $0, CTX_F(%r12)

.face_loop:
    mov CTX_F(%r12), %rax
    cmp CTX_N(%r12), %rax
    jg .done_faces

    /* right-face of cell f-1 -> LSTATE */
    mov %rax, %rbx
    dec %rbx
    mov %rbx, CTX_CELLIDX(%r12)
    call reconstruct_cell
    lea CTX_RIGHT(%r12), %rsi
    lea CTX_LSTATE(%r12), %rdi
    mov $7, %ecx
1:  movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %ecx
    jnz 1b

    /* left-face of cell f -> RSTATE */
    mov CTX_F(%r12), %rax
    mov %rax, CTX_CELLIDX(%r12)
    call reconstruct_cell
    lea CTX_LEFT(%r12), %rsi
    lea CTX_RSTATE(%r12), %rdi
    mov $7, %ecx
2:  movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %ecx
    jnz 2b

    call riemann_solve
    call viscosity_add

    mov CTX_FLUX(%r12), %rax
    mov CTX_F(%r12), %rcx
    imul $40, %rcx, %rcx
    add %rcx, %rax
    lea CTX_FLUXBUF(%r12), %rsi
    mov $5, %ecx
3:  movsd (%rsi), %xmm0
    movsd %xmm0, (%rax)
    add $8, %rsi
    add $8, %rax
    dec %ecx
    jnz 3b

    mov CTX_F(%r12), %rax
    inc %rax
    mov %rax, CTX_F(%r12)
    jmp .face_loop

.done_faces:
    add $CTX_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

/* ============================================================
   flatten_coeff: input cell index in %rbx (c). Returns coeff in xmm0.
   Uses only %r12 (context ptr, untouched) plus scratch regs/xmm.
   Needs q values of cells c-2,c-1,c,c+1,c+2 for p,u,gamma.
   d = |p(c+1)-p(c-1)|
   b = d / max(|p(c+2)-p(c-2)|, 1e-99)
   z = d / (gamma(c)*p(c))
   if u(c+1) < u(c):
       t1 = clamp((0.85-b)/0.10, 0, 1)
       t2 = min((0.75-z)/0.50, 1)      [then whole max capped at 1 too]
       coeff = min(max(t1,t2), 1)
   else:
       coeff = 1
   ============================================================ */
reconstruct_cell:
    push %rbp
    push %r13
    push %r14
    push %r15
    push %rbx

    mov CTX_CELLIDX(%r12), %rbx
    call flatten_coeff
    movsd %xmm0, CTX_FLATC(%r12)

    xor %r15d, %r15d        /* var index 0..6 */
.rc_var_loop:
    mov CTX_CELLIDX(%r12), %r14
    sub $2, %r14             /* starting cell = c-2 */
    xor %r13d, %r13d         /* k = 0..4 */
.rc_load_s:
    mov %r14, %rax
    add %r13, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    mov %r15, %rdx
    imul $8, %rdx, %rdx
    add %rdx, %rax
    movsd (%rax), %xmm0
    mov %r13, %rdx
    imul $8, %rdx, %rdx
    lea CTX_S0(%r12), %rcx
    add %rdx, %rcx
    movsd %xmm0, (%rcx)
    inc %r13
    cmp $5, %r13
    jl .rc_load_s

    call weno_combine        /* reads CTX_S0.., writes CTX_RIGHTVAL(raw right,left) and CTX_CW(c1,c2,c3) */

    /* mix with flatten coeff and apply monotonicity */
    lea CTX_S0(%r12), %rbp
    movsd 16(%rbp), %xmm3        /* s2 */
    movsd CTX_FLATC(%r12), %xmm2 /* coeff */
    movsd CTX_RIGHTVAL(%r12), %xmm1      /* raw right */
    movsd CTX_RIGHTVAL+8(%r12), %xmm0    /* raw left */

    movsd .Lone(%rip), %xmm5
    subsd %xmm2, %xmm5           /* 1-coeff */

    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm4            /* mixed right */

    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm7            /* mixed left */

    movsd %xmm4, %xmm8
    subsd %xmm3, %xmm8
    movsd %xmm3, %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm9, %xmm8
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm8
    ja .rc_mono_ok
    movsd %xmm3, %xmm4
    movsd %xmm3, %xmm7
.rc_mono_ok:

    mov %r15, %rax
    imul $8, %rax, %rax
    lea CTX_RIGHT(%r12), %rcx
    add %rax, %rcx
    movsd %xmm4, (%rcx)
    lea CTX_LEFT(%r12), %rcx
    add %rax, %rcx
    movsd %xmm7, (%rcx)

    inc %r15
    cmp $7, %r15
    jl .rc_var_loop

    /* floors */
    lea CTX_RIGHT(%r12), %rbx
    movsd 0(%rbx), %xmm0
    movsd CTX_SMALLD(%r12), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbx)
    movsd 32(%rbx), %xmm0
    movsd CTX_SMALLP(%r12), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx)

    lea CTX_LEFT(%r12), %rbx
    movsd 0(%rbx), %xmm0
    movsd CTX_SMALLD(%r12), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbx)
    movsd 32(%rbx), %xmm0
    movsd CTX_SMALLP(%r12), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbx)

    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %rbp
    ret

/* weno_combine: reads CTX_S0 (s0..s4, 5 doubles), writes
   CTX_RIGHTVAL(raw right), CTX_RIGHTVAL+8(raw left), and CTX_CW(c1,c2,c3). */
weno_combine:
    lea CTX_S0(%r12), %rax
    movsd 0(%rax), %xmm0   /* s0 */
    movsd 8(%rax), %xmm1   /* s1 */
    movsd 16(%rax), %xmm2  /* s2 */
    movsd 24(%rax), %xmm3  /* s3 */
    movsd 32(%rax), %xmm4  /* s4 */

    /* b1 */
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, CTX_CW(%r12)        /* temp store b1 */

    /* b2 */
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, CTX_CW+8(%r12)      /* temp store b2 */

    /* b3 */
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, CTX_CW+16(%r12)     /* temp store b3 */

    movsd CTX_CW(%r12), %xmm8        /* b1 */
    movsd CTX_CW+8(%r12), %xmm9      /* b2 */
    movsd CTX_CW+16(%r12), %xmm10    /* b3 */

    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .Labsmask(%rip), %xmm11    /* tau */

    movsd %xmm8, %xmm12
    addsd .Leps36(%rip), %xmm12
    movsd %xmm11, %xmm13
    divsd %xmm12, %xmm13
    addsd .Lone(%rip), %xmm13        /* c1 */
    movsd %xmm13, CTX_CW(%r12)

    movsd %xmm9, %xmm12
    addsd .Leps36(%rip), %xmm12
    movsd %xmm11, %xmm14
    divsd %xmm12, %xmm14
    addsd .Lone(%rip), %xmm14        /* c2 */
    movsd %xmm14, CTX_CW+8(%r12)

    movsd %xmm10, %xmm12
    addsd .Leps36(%rip), %xmm12
    movsd %xmm11, %xmm15
    divsd %xmm12, %xmm15
    addsd .Lone(%rip), %xmm15        /* c3 */
    movsd %xmm15, CTX_CW+16(%r12)

    /* reload s0..s4 (xmm0-4 still valid, untouched above) */
    /* right polys */
    movsd %xmm0, %xmm5
    mulsd .Lc2const(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_POLY(%r12)       /* poly1 */

    movsd %xmm1, %xmm5
    negsd %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc2const(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_POLY+8(%r12)     /* poly2 */

    movsd %xmm2, %xmm5
    mulsd .Lc2const(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_POLY+16(%r12)    /* poly3 */

    /* left polys */
    movsd %xmm0, %xmm5
    negsd %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc2const(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_POLY+24(%r12)    /* poly1L */

    movsd %xmm1, %xmm5
    mulsd .Lc2const(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_POLY+32(%r12)    /* poly2L */

    movsd %xmm2, %xmm5
    mulsd .Lc11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc2const(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_POLY+40(%r12)    /* poly3L */

    /* right weighted sum: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 normalized */
    movsd CTX_CW(%r12), %xmm13
    movsd CTX_CW+8(%r12), %xmm14
    movsd CTX_CW+16(%r12), %xmm15

    movsd %xmm13, %xmm5
    mulsd .Lw01(%rip), %xmm5
    movsd %xmm14, %xmm6
    mulsd .Lw06(%rip), %xmm6
    movsd %xmm15, %xmm7
    mulsd .Lw03(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7

    movsd CTX_POLY(%r12), %xmm0
    mulsd %xmm5, %xmm0
    movsd CTX_POLY+8(%r12), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd CTX_POLY+16(%r12), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, CTX_RIGHTVAL(%r12)      /* raw right */

    /* left weighted sum: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 normalized */
    movsd %xmm13, %xmm5
    mulsd .Lw03(%rip), %xmm5
    movsd %xmm14, %xmm6
    mulsd .Lw06(%rip), %xmm6
    movsd %xmm15, %xmm7
    mulsd .Lw01(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm5
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7

    movsd CTX_POLY+24(%r12), %xmm0
    mulsd %xmm5, %xmm0
    movsd CTX_POLY+32(%r12), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd CTX_POLY+40(%r12), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, CTX_RIGHTVAL+8(%r12)    /* raw left */

    ret

/* flatten_coeff: input cell index c in %rbx. Output coeff in xmm0.
   q addressing: cell idx -> offset = CTX_Q + 56*(idx+3) + 8*var */
flatten_coeff:
    /* pressure(c-1): */
    mov %rbx, %rax
    dec %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    movsd 32(%rax), %xmm0    /* p(c-1) */

    mov %rbx, %rax
    inc %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    movsd 32(%rax), %xmm1    /* p(c+1) */

    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    andpd .Labsmask(%rip), %xmm2    /* d = |p(c+1)-p(c-1)| */

    mov %rbx, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    movsd 32(%rax), %xmm3    /* p(c-2) */

    mov %rbx, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    movsd 32(%rax), %xmm4    /* p(c+2) */

    movsd %xmm4, %xmm5
    subsd %xmm3, %xmm5
    andpd .Labsmask(%rip), %xmm5    /* |p(c+2)-p(c-2)| */
    movsd .Leps99(%rip), %xmm6
    maxsd %xmm6, %xmm5              /* denom, at least 1e-99 */

    movsd %xmm2, %xmm7
    divsd %xmm5, %xmm7               /* b */

    /* z = d / (gamma(c)*p(c)) */
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    movsd 32(%rax), %xmm8     /* p(c) */
    movsd 40(%rax), %xmm9     /* gamma(c) */
    mulsd %xmm9, %xmm8        /* gamma*p */
    movsd %xmm2, %xmm10
    divsd %xmm8, %xmm10        /* z */

    /* u(c), u(c+1) */
    movsd 8(%rax), %xmm11     /* u(c) */
    mov %rbx, %rdx
    inc %rdx
    add $3, %rdx
    imul $56, %rdx, %rdx
    add CTX_Q(%r12), %rdx
    movsd 8(%rdx), %xmm12     /* u(c+1) */

    comisd %xmm11, %xmm12
    jae .fc_one                /* if u(c+1) >= u(c): coeff = 1 */

    /* t1 = clamp((0.85-b)/0.10, 0, 1) */
    movsd .Lp85(%rip), %xmm13
    subsd %xmm7, %xmm13
    mulsd .Linv010(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    movsd .Lone(%rip), %xmm14
    minsd %xmm14, %xmm13        /* t1 */

    /* t2 = min((0.75-z)/0.50, 1) */
    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    mulsd .Linv050(%rip), %xmm15
    movsd .Lone(%rip), %xmm0
    minsd %xmm0, %xmm15          /* t2 */

    maxsd %xmm15, %xmm13         /* max(t1,t2) */
    movsd .Lone(%rip), %xmm0
    minsd %xmm13, %xmm0          /* min(.,1) */
    ret

.fc_one:
    movsd .Lone(%rip), %xmm0
    ret

/* ============================================================
   riemann_solve: reads CTX_LSTATE, CTX_RSTATE (7 doubles each),
   CTX_F (face index) for shock lookup, CTX_HYBRID, CTX_TINY.
   Writes 5-double flux to CTX_FLUXBUF.
   State layout: 0 rho,1 u,2 v,3 w,4 p,5 gamma,6 e
   ============================================================ */
riemann_solve:
    push %rbx
    push %r13
    push %r14
    push %r15
    push %rbp

    lea CTX_LSTATE(%r12), %r13
    lea CTX_RSTATE(%r12), %r14

    movsd 0(%r13), %xmm0    /* rhoL */
    movsd 0(%r14), %xmm1    /* rhoR */
    movsd 32(%r13), %xmm2   /* pL */
    movsd 32(%r14), %xmm3   /* pR */

    movsd %xmm0, %xmm4
    minsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4      /* min of 4 */

    movsd CTX_TINY(%r12), %xmm5
    comisd %xmm5, %xmm4
    jae .rs_proceed

    /* flux is zero */
    lea CTX_FLUXBUF(%r12), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .rs_done

.rs_proceed:
    /* Left side quantities */
    movsd 0(%r13), %xmm0     /* rhoL */
    movsd 8(%r13), %xmm1     /* uL */
    movsd 16(%r13), %xmm2    /* vL */
    movsd 24(%r13), %xmm3    /* wL */
    movsd 32(%r13), %xmm4    /* pL */
    movsd 40(%r13), %xmm5    /* gammaL */
    movsd 48(%r13), %xmm6    /* eL (internal energy per volume) */

    /* soundspeedL = sqrt(gamma*p/rho) */
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7       /* csL */

    /* conserved L: rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2)+e */
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8        /* u^2 */
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8        /* u^2+v^2+w^2 */
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8        /* EL (energy) */

    /* store consL[5] at CTX_POLY (reuse scratch area, 5*8=40 bytes) */
    lea CTX_POLY(%r12), %rbp
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 8(%rbp)     /* rho*u */
    movsd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 16(%rbp)    /* rho*v */
    movsd %xmm0, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, 24(%rbp)    /* rho*w */
    movsd %xmm8, 32(%rbp)     /* EL */

    /* physical flux L at CTX_POLY+40 (reuse area after, size 40 bytes: CTX_CW..) */
    lea CTX_CW(%r12), %rsi
    movsd 0(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 0(%rsi)              /* mass flux = rho*u */
    movsd 8(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 8(%rsi)              /* xmom flux = rho*u*u + p */
    movsd 16(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 16(%rsi)             /* ymom flux */
    movsd 24(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 24(%rsi)             /* zmom flux */
    movsd %xmm8, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 32(%rsi)             /* energy flux = (E+p)*u */

    /* Save uL, csL for SL/SR computation */
    movsd %xmm1, CTX_RIGHTVAL(%r12)    /* reuse: uL */
    movsd %xmm7, CTX_RIGHTVAL+8(%r12)  /* csL */

    /* Right side quantities */
    movsd 0(%r14), %xmm0     /* rhoR */
    movsd 8(%r14), %xmm1     /* uR */
    movsd 16(%r14), %xmm2    /* vR */
    movsd 24(%r14), %xmm3    /* wR */
    movsd 32(%r14), %xmm4    /* pR */
    movsd 40(%r14), %xmm5    /* gammaR */
    movsd 48(%r14), %xmm6    /* eR */

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7       /* csR */

    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8        /* ER */

    /* consR stored at CTX_CW+40 (next free 40 bytes within our scratch block CTX_CW..CTX_LSTATE) */
    lea CTX_CW(%r12), %rbp
    add $40, %rbp
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 8(%rbp)
    movsd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 16(%rbp)
    movsd %xmm0, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, 24(%rbp)
    movsd %xmm8, 32(%rbp)       /* ER */

    /* physical flux R, stored at CTX_RIGHTVAL+16 .. need 40 bytes free.
       Use CTX_RIGHTVAL+16 through +56 (we've used +0,+8 for uL/csL). That's
       fine, CTX_RIGHT starts at 232, CTX_RIGHTVAL=216, so we have 16 bytes
       slack before CTX_RIGHT; not enough for 40. Use CTX_FLUXBUF area instead
       (we haven't written final flux yet), 5*8=40 bytes, safe scratch. */
    lea CTX_FLUXBUF(%r12), %rsi
    movsd 0(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 0(%rsi)
    movsd 8(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 8(%rsi)
    movsd 16(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 16(%rsi)
    movsd 24(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 24(%rsi)
    movsd %xmm8, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 32(%rsi)

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd CTX_RIGHTVAL(%r12), %xmm11    /* uL */
    movsd CTX_RIGHTVAL+8(%r12), %xmm12  /* csL */
    movsd %xmm11, %xmm13
    subsd %xmm12, %xmm13      /* uL-csL */
    movsd %xmm1, %xmm14
    subsd %xmm7, %xmm14       /* uR-csR */
    movsd %xmm13, %xmm15
    minsd %xmm14, %xmm15      /* SL */

    movsd %xmm11, %xmm13
    addsd %xmm12, %xmm13      /* uL+csL */
    movsd %xmm1, %xmm14
    addsd %xmm7, %xmm14       /* uR+csR */
    movsd %xmm13, %xmm0
    maxsd %xmm14, %xmm0       /* SR */

    /* stash SL,SR */
    movsd %xmm15, CTX_RIGHTVAL(%r12)   /* reuse slot for SL now (uL no longer needed beyond this) */
    movsd %xmm0,  CTX_RIGHTVAL+8(%r12) /* SR, overwrite csL slot */

    /* check hybrid+shock */
    mov CTX_HYBRID(%r12), %rax
    test %rax, %rax
    jz .rs_hllc

    mov CTX_F(%r12), %rbx
    mov CTX_SHOCK(%r12), %rdx
    /* shock[f-1+1] = shock[f], shock[f+1] */
    mov %rbx, %rcx
    mov (%rdx,%rcx,8), %rax      /* shock[f] corresponds to cell f-1 */
    mov %rbx, %rcx
    inc %rcx
    mov (%rdx,%rcx,8), %rcx      /* shock[f+1] corresponds to cell f */
    or %rcx, %rax
    test %rax, %rax
    jz .rs_hllc

    /* HLL */
    movsd CTX_RIGHTVAL(%r12), %xmm15   /* SL */
    movsd CTX_RIGHTVAL+8(%r12), %xmm0  /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    ja .rs_hll_left           /* SL > 0 */
    comisd %xmm1, %xmm0
    jb .rs_hll_right          /* SR < 0 */

    /* HLL middle: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    lea CTX_CW(%r12), %rsi        /* FL */
    lea CTX_FLUXBUF(%r12), %rdi   /* FR (temporarily; will overwrite with result into CTX_LEFT scratch) */
    lea CTX_POLY(%r12), %rbx      /* UL */
    lea CTX_CW(%r12), %rdx
    add $40, %rdx                 /* UR */

    lea CTX_LSTATE(%r12), %rbp    /* reuse LSTATE as temp result buffer (already copied out of use) */
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hll_loop:
    movsd (%rsi,%r8,8), %xmm2     /* FL[i] */
    movsd (%rdi,%r8,8), %xmm3     /* FR[i] */
    movsd (%rdx,%r8,8), %xmm4     /* UR[i] */
    movsd (%rbx,%r8,8), %xmm5     /* UL[i] */
    subsd %xmm5, %xmm4            /* UR-UL */
    movsd %xmm0, %xmm6
    mulsd %xmm15, %xmm6           /* SR*SL */
    mulsd %xmm6, %xmm4            /* SR*SL*(UR-UL) */
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6            /* SR*FL */
    movsd %xmm15, %xmm7
    mulsd %xmm3, %xmm7            /* SL*FR */
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm0, %xmm7
    subsd %xmm15, %xmm7           /* SR-SL */
    divsd %xmm7, %xmm6
    movsd %xmm6, (%rbp,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hll_loop

    lea CTX_FLUXBUF(%r12), %rax
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hll_copy:
    movsd (%rbp,%r8,8), %xmm0
    movsd %xmm0, (%rax,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hll_copy
    jmp .rs_done

.rs_hll_left:
    lea CTX_CW(%r12), %rsi
    lea CTX_FLUXBUF(%r12), %rax
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hll_left_loop:
    movsd (%rsi,%r8,8), %xmm0
    movsd %xmm0, (%rax,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hll_left_loop
    jmp .rs_done

.rs_hll_right:
    /* FR currently at CTX_FLUXBUF itself; it's already correct in place */
    jmp .rs_done

.rs_hllc:
    movsd CTX_RIGHTVAL(%r12), %xmm15   /* SL */
    movsd CTX_RIGHTVAL+8(%r12), %xmm0  /* SR */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    jae .rs_hllc_left                  /* SL >= 0 */
    comisd %xmm1, %xmm0
    jb .rs_hllc_right                   /* SR < 0 */

    /* compute contact wave */
    movsd 32(%r13), %xmm2   /* pL */
    movsd 32(%r14), %xmm3   /* pR */
    movsd 0(%r13), %xmm4    /* rhoL */
    movsd 0(%r14), %xmm5    /* rhoR */
    movsd 8(%r13), %xmm6    /* uL */
    movsd 8(%r14), %xmm7    /* uR */

    movsd %xmm15, %xmm8
    subsd %xmm6, %xmm8      /* SL-uL */
    mulsd %xmm4, %xmm8       /* mL */

    movsd %xmm0, %xmm9
    subsd %xmm7, %xmm9      /* SR-uR */
    mulsd %xmm5, %xmm9       /* mR */

    /* qs = (mR*uR - mL*uL + pL - pR) / (mR - mL) */
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10      /* mR*uR */
    movsd %xmm8, %xmm11
    mulsd %xmm6, %xmm11      /* mL*uL */
    subsd %xmm11, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm3, %xmm10
    movsd %xmm9, %xmm12
    subsd %xmm8, %xmm12      /* mR-mL */
    divsd %xmm12, %xmm10     /* qs */

    /* ps = mL*(qs-uL) + pL */
    movsd %xmm10, %xmm13
    subsd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm2, %xmm13      /* ps */

    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm10
    jae .rs_hllc_use_left

    /* use right side with S=SR */
    lea CTX_CW(%r12), %rsi
    add $40, %rsi             /* flux R */
    lea CTX_CW(%r12), %rdx
    add $40, %rdx              /* UR (cons R) */
    movsd %xmm0, %xmm2          /* S = SR */
    movsd 8(%r14), %xmm3         /* u = uR */
    movsd 16(%r14), %xmm4        /* v = vR */
    movsd 24(%r14), %xmm5        /* w = wR */
    movsd 0(%r14), %xmm6         /* rho = rhoR */
    jmp .rs_hllc_star

.rs_hllc_use_left:
    lea CTX_CW(%r12), %rsi      /* flux L */
    lea CTX_POLY(%r12), %rdx     /* UL (cons L) */
    movsd %xmm15, %xmm2          /* S = SL */
    movsd 8(%r13), %xmm3         /* u = uL */
    movsd 16(%r13), %xmm4        /* v = vL */
    movsd 24(%r13), %xmm5        /* w = wL */
    movsd 0(%r13), %xmm6         /* rho = rhoL */

.rs_hllc_star:
    /* k = S-u, d = S-qs */
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7           /* k */
    movsd %xmm2, %xmm8
    subsd %xmm10, %xmm8          /* d */

    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm8, %xmm9           /* rho*k/d = star rho */

    movsd %xmm9, %xmm11
    mulsd %xmm10, %xmm11         /* star rho * qs = star xmom */

    movsd %xmm9, %xmm12
    mulsd %xmm4, %xmm12          /* star rho * v = star ymom */

    movsd %xmm9, %xmm14
    mulsd %xmm5, %xmm14          /* star rho * w = star zmom */

    /* energy: (E*k + ps*qs - p*u)/d */
    /* get E and p of chosen side */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm2
    /* we need to know which side: reuse branch outcome by checking address of rsi vs known.
       Simplify: recompute E,p depending on side by checking qs sign again. */
    movsd %xmm10, %xmm15
    comisd %xmm1, %xmm15
    jae .rs_hllc_E_left

    movsd 32(%rdx), %xmm0        /* ER (cons stored at offset 32 of UR block) */
    movsd 32(%r14), %xmm1        /* pR */
    jmp .rs_hllc_E_common
.rs_hllc_E_left:
    movsd 32(%rdx), %xmm0        /* EL */
    movsd 32(%r13), %xmm1        /* pL */
.rs_hllc_E_common:
    mulsd %xmm7, %xmm0           /* E*k */
    movsd %xmm13, %xmm6          /* ps */
    mulsd %xmm10, %xmm6          /* ps*qs */
    addsd %xmm6, %xmm0
    movsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6           /* p*u */
    subsd %xmm6, %xmm0
    divsd %xmm8, %xmm0           /* star energy */

    /* flux = physflux + S*(star - cons) */
    lea CTX_FLUXBUF(%r12), %rbp
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm6
    movsd %xmm9, %xmm15
    subsd %xmm6, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 0(%rbp)

    movsd 8(%rsi), %xmm1
    movsd 8(%rdx), %xmm6
    movsd %xmm11, %xmm15
    subsd %xmm6, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 8(%rbp)

    movsd 16(%rsi), %xmm1
    movsd 16(%rdx), %xmm6
    movsd %xmm12, %xmm15
    subsd %xmm6, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 16(%rbp)

    movsd 24(%rsi), %xmm1
    movsd 24(%rdx), %xmm6
    movsd %xmm14, %xmm15
    subsd %xmm6, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 24(%rbp)

    movsd 32(%rsi), %xmm1
    movsd 32(%rdx), %xmm6
    movsd %xmm0, %xmm15
    subsd %xmm6, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm1
    movsd %xmm1, 32(%rbp)

    jmp .rs_done

.rs_hllc_left:
    lea CTX_CW(%r12), %rsi
    lea CTX_FLUXBUF(%r12), %rax
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hllc_left_loop:
    movsd (%rsi,%r8,8), %xmm0
    movsd %xmm0, (%rax,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hllc_left_loop
    jmp .rs_done

.rs_hllc_right:
    /* FR already at CTX_FLUXBUF */
    jmp .rs_done

.rs_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    ret

/* ============================================================
   viscosity_add: if cvisc != 0, add viscosity flux based on cell
   values of q at cells f-1 (A) and f (B).
   nu = cvisc * max(uA - uB, 0)
   consA/B = (rho, rho*u, rho*v, rho*w, rho*(u^2+v^2+w^2)/2 + e)
   flux += nu * (consA - consB)
   ============================================================ */
viscosity_add:
    movsd CTX_CVISC(%r12), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .va_done

    mov CTX_F(%r12), %rax
    mov %rax, %rbx
    dec %rbx                 /* cell A = f-1 */
    add $3, %rbx
    imul $56, %rbx, %rbx
    add CTX_Q(%r12), %rbx     /* pointer to cell A */

    mov CTX_F(%r12), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax     /* pointer to cell B */
    mov %rax, %rcx            /* rcx = B ptr */

    movsd 8(%rbx), %xmm2      /* uA */
    movsd 8(%rcx), %xmm3      /* uB */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4        /* uA-uB */
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4        /* max(.,0) */
    mulsd %xmm0, %xmm4        /* nu */

    /* consA */
    movsd 0(%rbx), %xmm6      /* rhoA */
    movsd 16(%rbx), %xmm7     /* vA */
    movsd 24(%rbx), %xmm8     /* wA */
    movsd 48(%rbx), %xmm9     /* eA */

    movsd %xmm2, %xmm10
    mulsd %xmm10, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10       /* u^2+v^2+w^2 */
    mulsd %xmm6, %xmm10
    mulsd .Lhalf(%rip), %xmm10
    addsd %xmm9, %xmm10         /* EA */

    /* consB */
    movsd 0(%rcx), %xmm12      /* rhoB */
    movsd 16(%rcx), %xmm13     /* vB */
    movsd 24(%rcx), %xmm14     /* wB */
    movsd 48(%rcx), %xmm15     /* eB */

    movsd %xmm3, %xmm1
    mulsd %xmm1, %xmm1
    movsd %xmm13, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm1
    movsd %xmm14, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm1
    mulsd %xmm12, %xmm1
    mulsd .Lhalf(%rip), %xmm1
    addsd %xmm15, %xmm1         /* EB */

    lea CTX_FLUXBUF(%r12), %rdx

    /* mass */
    movsd %xmm6, %xmm5
    subsd %xmm12, %xmm5
    mulsd %xmm4, %xmm5
    movsd 0(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 0(%rdx)

    /* xmom */
    movsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5          /* rhoA*uA */
    movsd %xmm12, %xmm15
    mulsd %xmm3, %xmm15         /* rhoB*uB */
    subsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    movsd 8(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 8(%rdx)

    /* ymom */
    movsd %xmm6, %xmm5
    mulsd %xmm7, %xmm5
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15
    subsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    movsd 16(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 16(%rdx)

    /* zmom */
    movsd %xmm6, %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm12, %xmm15
    mulsd %xmm14, %xmm15
    subsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    movsd 24(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 24(%rdx)

    /* energy */
    movsd %xmm10, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm4, %xmm5
    movsd 32(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 32(%rdx)

.va_done:
    ret

.section .rodata
.align 16
.Labsmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Lone:      .double 1.0
.Lhalf:     .double 0.5
.Lc13_12:   .double 1.0833333333333333
.Lc1_4:     .double 0.25
.Lc4:       .double 4.0
.Lc3:       .double 3.0
.Lc5:       .double 5.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc2const:  .double 2.0
.Lsixth:    .double 0.16666666666666666
.Lw01:      .double 0.1
.Lw06:      .double 0.6
.Lw03:      .double 0.3
.Leps36:    .double 1e-36
.Leps99:    .double 1e-99
.Lp85:      .double 0.85
.Lp75:      .double 0.75
.Linv010:   .double 10.0
.Linv050:   .double 2.0

.size ni_faceflux, .-ni_faceflux

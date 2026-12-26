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
.equ CTX_FLATC,    80
.equ CTX_S0,       96        /* 5 doubles = 40 */
.equ CTX_POLY,     144       /* 6 doubles = 48 */
.equ CTX_CW,       192       /* 3 doubles = 24 */
.equ CTX_RIGHTVAL, 216       /* 2 doubles = 16 */
.equ CTX_RIGHT,    232       /* 7 doubles = 56 */
.equ CTX_LEFT,     288       /* 7 doubles = 56 */
.equ CTX_LSTATE,   344       /* 7 doubles = 56 */
.equ CTX_RSTATE,   400       /* 7 doubles = 56 */
.equ CTX_FLUXBUF,  456       /* 5 doubles = 40 */
.equ CTX_CELLIDX,  496
.equ CTX_CONSL,    512       /* 5 doubles */
.equ CTX_CONSR,    552       /* 5 doubles */
.equ CTX_FLUXL,    592       /* 5 doubles */
.equ CTX_FLUXR,    632       /* 5 doubles */
.equ CTX_SLSR,     672       /* 2 doubles: SL, SR */
.equ CTX_TMP,      688       /* 5 doubles scratch */
.equ CTX_SIZE,     736

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $CTX_SIZE, %rsp
    mov %rsp, %r12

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
   reconstruct_cell: input cell index in CTX_CELLIDX.
   Writes CTX_RIGHT, CTX_LEFT (7 doubles each).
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

    call weno_combine        /* reads CTX_S0.., writes CTX_RIGHTVAL(raw right,left) */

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
   CTX_RIGHTVAL(raw right), CTX_RIGHTVAL+8(raw left). */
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
    movsd %xmm5, CTX_POLY(%r12)        /* temp store b1 */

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
    movsd %xmm5, CTX_POLY+8(%r12)      /* temp store b2 */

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
    movsd %xmm5, CTX_POLY+16(%r12)     /* temp store b3 */

    movsd CTX_POLY(%r12), %xmm8        /* b1 */
    movsd CTX_POLY+8(%r12), %xmm9      /* b2 */
    movsd CTX_POLY+16(%r12), %xmm10    /* b3 */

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

    /* reload s0..s4 */
    lea CTX_S0(%r12), %rax
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4

    /* right polys -> use CTX_TMP as poly scratch to avoid clobbering CW/POLY */
    movsd %xmm0, %xmm5
    mulsd .Lc2const(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc11(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_TMP(%r12)        /* poly1 */

    xorpd %xmm5, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc2const(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_TMP+8(%r12)      /* poly2 */

    movsd %xmm2, %xmm5
    mulsd .Lc2const(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_TMP+16(%r12)     /* poly3 */

    /* left polys */
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc2const(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_TMP+24(%r12)    /* poly1L */

    movsd %xmm1, %xmm5
    mulsd .Lc2const(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    movsd %xmm5, CTX_TMP+32(%r12)    /* poly2L */

    movsd %xmm2, %xmm5
    mulsd .Lc11(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd .Lc2const(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lsixth(%rip), %xmm5
    /* poly3L needs 6th double; reuse local stack var via xmm only, store temporarily in xmm15 copy area */
    movsd %xmm5, -8(%rsp)             /* safe scratch below current rsp (red zone) */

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

    movsd CTX_TMP(%r12), %xmm0
    mulsd %xmm5, %xmm0
    movsd CTX_TMP+8(%r12), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd CTX_TMP+16(%r12), %xmm1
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

    movsd CTX_TMP+24(%r12), %xmm0
    mulsd %xmm5, %xmm0
    movsd CTX_TMP+32(%r12), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -8(%rsp), %xmm1             /* poly3L */
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, CTX_RIGHTVAL+8(%r12)    /* raw left */

    ret

/* flatten_coeff: input cell index c in %rbx. Output coeff in xmm0. */
flatten_coeff:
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
    maxsd %xmm6, %xmm5

    movsd %xmm2, %xmm7
    divsd %xmm5, %xmm7               /* b */

    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    movsd 32(%rax), %xmm8     /* p(c) */
    movsd 40(%rax), %xmm9     /* gamma(c) */
    mulsd %xmm9, %xmm8
    movsd %xmm2, %xmm10
    divsd %xmm8, %xmm10        /* z */

    movsd 8(%rax), %xmm11     /* u(c) */
    mov %rbx, %rdx
    inc %rdx
    add $3, %rdx
    imul $56, %rdx, %rdx
    add CTX_Q(%r12), %rdx
    movsd 8(%rdx), %xmm12     /* u(c+1) */

    comisd %xmm11, %xmm12
    jae .fc_one

    movsd .Lp85(%rip), %xmm13
    subsd %xmm7, %xmm13
    mulsd .Linv010(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    movsd .Lone(%rip), %xmm14
    minsd %xmm14, %xmm13        /* t1 */

    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    mulsd .Linv050(%rip), %xmm15
    movsd .Lone(%rip), %xmm0
    minsd %xmm0, %xmm15          /* t2 */

    maxsd %xmm15, %xmm13
    movsd .Lone(%rip), %xmm0
    minsd %xmm13, %xmm0
    ret

.fc_one:
    movsd .Lone(%rip), %xmm0
    ret

/* ============================================================
   riemann_solve
   ============================================================ */
riemann_solve:
    push %rbx
    push %r13
    push %r14
    push %r15
    push %rbp

    lea CTX_LSTATE(%r12), %r13
    lea CTX_RSTATE(%r12), %r14

    movsd 0(%r13), %xmm0
    movsd 0(%r14), %xmm1
    movsd 32(%r13), %xmm2
    movsd 32(%r14), %xmm3

    movsd %xmm0, %xmm4
    minsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4

    movsd CTX_TINY(%r12), %xmm5
    comisd %xmm5, %xmm4
    jae .rs_proceed

    lea CTX_FLUXBUF(%r12), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .rs_done

.rs_proceed:
    /* Left side */
    movsd 0(%r13), %xmm0     /* rhoL */
    movsd 8(%r13), %xmm1     /* uL */
    movsd 16(%r13), %xmm2    /* vL */
    movsd 24(%r13), %xmm3    /* wL */
    movsd 32(%r13), %xmm4    /* pL */
    movsd 40(%r13), %xmm5    /* gammaL */
    movsd 48(%r13), %xmm6    /* eL */

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7       /* csL */
    movsd %xmm7, CTX_TMP(%r12)   /* stash csL */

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
    addsd %xmm6, %xmm8        /* EL */

    lea CTX_CONSL(%r12), %rbp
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
    movsd %xmm8, 32(%rbp)

    lea CTX_FLUXL(%r12), %rsi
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

    movsd %xmm1, CTX_TMP+8(%r12)   /* uL */

    /* Right side */
    movsd 0(%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd 16(%r14), %xmm2
    movsd 24(%r14), %xmm3
    movsd 32(%r14), %xmm4
    movsd 40(%r14), %xmm5
    movsd 48(%r14), %xmm6

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7       /* csR */
    movsd %xmm7, CTX_TMP+16(%r12)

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

    lea CTX_CONSR(%r12), %rbp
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
    movsd %xmm8, 32(%rbp)

    lea CTX_FLUXR(%r12), %rsi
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

    movsd CTX_TMP(%r12), %xmm12     /* csL */
    movsd CTX_TMP+8(%r12), %xmm11   /* uL */
    movsd CTX_TMP+16(%r12), %xmm7   /* csR */
    /* xmm1 = uR */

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

    movsd %xmm15, CTX_SLSR(%r12)
    movsd %xmm0,  CTX_SLSR+8(%r12)

    mov CTX_HYBRID(%r12), %rax
    test %rax, %rax
    jz .rs_hllc

    mov CTX_F(%r12), %rbx
    mov CTX_SHOCK(%r12), %rdx
    mov %rbx, %rcx
    mov (%rdx,%rcx,8), %rax
    mov %rbx, %rcx
    inc %rcx
    mov (%rdx,%rcx,8), %rcx
    or %rcx, %rax
    test %rax, %rax
    jz .rs_hllc

    /* HLL */
    movsd CTX_SLSR(%r12), %xmm15
    movsd CTX_SLSR+8(%r12), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    ja .rs_hll_left
    comisd %xmm1, %xmm0
    jb .rs_hll_right

    lea CTX_FLUXL(%r12), %rsi
    lea CTX_FLUXR(%r12), %rdi
    lea CTX_CONSL(%r12), %rbx
    lea CTX_CONSR(%r12), %rdx
    lea CTX_FLUXBUF(%r12), %rbp
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hll_loop:
    movsd (%rsi,%r8,8), %xmm2
    movsd (%rdi,%r8,8), %xmm3
    movsd (%rdx,%r8,8), %xmm4
    movsd (%rbx,%r8,8), %xmm5
    subsd %xmm5, %xmm4
    movsd %xmm0, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm6, %xmm4
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm15, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm0, %xmm7
    subsd %xmm15, %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, (%rbp,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hll_loop
    jmp .rs_done

.rs_hll_left:
    lea CTX_FLUXL(%r12), %rsi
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
    lea CTX_FLUXR(%r12), %rsi
    lea CTX_FLUXBUF(%r12), %rax
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hll_right_loop:
    movsd (%rsi,%r8,8), %xmm0
    movsd %xmm0, (%rax,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hll_right_loop
    jmp .rs_done

.rs_hllc:
    movsd CTX_SLSR(%r12), %xmm15
    movsd CTX_SLSR+8(%r12), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    jae .rs_hllc_left
    comisd %xmm1, %xmm0
    jb .rs_hllc_right

    movsd 32(%r13), %xmm2
    movsd 32(%r14), %xmm3
    movsd 0(%r13), %xmm4
    movsd 0(%r14), %xmm5
    movsd 8(%r13), %xmm6
    movsd 8(%r14), %xmm7

    movsd %xmm15, %xmm8
    subsd %xmm6, %xmm8
    mulsd %xmm4, %xmm8        /* mL */

    movsd %xmm0, %xmm9
    subsd %xmm7, %xmm9
    mulsd %xmm5, %xmm9        /* mR */

    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm6, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm3, %xmm10
    movsd %xmm9, %xmm12
    subsd %xmm8, %xmm12
    divsd %xmm12, %xmm10      /* qs */

    movsd %xmm10, %xmm13
    subsd %xmm6, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm2, %xmm13       /* ps */

    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm10
    jae .rs_hllc_use_left

    lea CTX_FLUXR(%r12), %rsi
    lea CTX_CONSR(%r12), %rdx
    movsd %xmm0, %xmm2
    movsd 8(%r14), %xmm3
    movsd 16(%r14), %xmm4
    movsd 24(%r14), %xmm5
    movsd 0(%r14), %xmm6
    jmp .rs_hllc_star

.rs_hllc_use_left:
    lea CTX_FLUXL(%r12), %rsi
    lea CTX_CONSL(%r12), %rdx
    movsd %xmm15, %xmm2
    movsd 8(%r13), %xmm3
    movsd 16(%r13), %xmm4
    movsd 24(%r13), %xmm5
    movsd 0(%r13), %xmm6

.rs_hllc_star:
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7           /* k */
    movsd %xmm2, %xmm8
    subsd %xmm10, %xmm8          /* d */

    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm8, %xmm9           /* star rho */

    movsd %xmm9, %xmm11
    mulsd %xmm10, %xmm11         /* star xmom */

    movsd %xmm9, %xmm12
    mulsd %xmm4, %xmm12          /* star ymom */

    movsd %xmm9, %xmm14
    mulsd %xmm5, %xmm14          /* star zmom */

    movsd %xmm10, %xmm15
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm15
    jae .rs_hllc_E_left

    movsd 32(%rdx), %xmm0        /* ER */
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
    mulsd %xmm3, %xmm6           /* p*u  (xmm3 is u of chosen side) */
    subsd %xmm6, %xmm0
    divsd %xmm8, %xmm0           /* star energy */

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
    lea CTX_FLUXL(%r12), %rsi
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
    lea CTX_FLUXR(%r12), %rsi
    lea CTX_FLUXBUF(%r12), %rax
    mov $5, %ecx
    xor %r8d, %r8d
.rs_hllc_right_loop:
    movsd (%rsi,%r8,8), %xmm0
    movsd %xmm0, (%rax,%r8,8)
    inc %r8
    cmp %rcx, %r8
    jl .rs_hllc_right_loop
    jmp .rs_done

.rs_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    ret

/* ============================================================
   viscosity_add
   ============================================================ */
viscosity_add:
    movsd CTX_CVISC(%r12), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .va_done

    mov CTX_F(%r12), %rax
    mov %rax, %rbx
    dec %rbx
    add $3, %rbx
    imul $56, %rbx, %rbx
    add CTX_Q(%r12), %rbx

    mov CTX_F(%r12), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add CTX_Q(%r12), %rax
    mov %rax, %rcx

    movsd 8(%rbx), %xmm2      /* uA */
    movsd 8(%rcx), %xmm3      /* uB */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4        /* nu */

    movsd 0(%rbx), %xmm6
    movsd 16(%rbx), %xmm7
    movsd 24(%rbx), %xmm8
    movsd 48(%rbx), %xmm9

    movsd %xmm2, %xmm10
    mulsd %xmm10, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm6, %xmm10
    mulsd .Lhalf(%rip), %xmm10
    addsd %xmm9, %xmm10         /* EA */

    movsd 0(%rcx), %xmm12
    movsd 16(%rcx), %xmm13
    movsd 24(%rcx), %xmm14
    movsd 48(%rcx), %xmm15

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

    movsd %xmm6, %xmm5
    subsd %xmm12, %xmm5
    mulsd %xmm4, %xmm5
    movsd 0(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 0(%rdx)

    movsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm12, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    movsd 8(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 8(%rdx)

    movsd %xmm6, %xmm5
    mulsd %xmm7, %xmm5
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15
    subsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    movsd 16(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 16(%rdx)

    movsd %xmm6, %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm12, %xmm15
    mulsd %xmm14, %xmm15
    subsd %xmm15, %xmm5
    mulsd %xmm4, %xmm5
    movsd 24(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 24(%rdx)

    movsd %xmm10, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm4, %xmm5
    movsd 32(%rdx), %xmm15
    addsd %xmm5, %xmm15
    movsd %xmm15, 32(%rdx)

.va_done:
    ret

.size ni_faceflux, .-ni_faceflux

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

/* spark_faceflux.S
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux SysV ABI, SSE2 scalar doubles.
 * No calls to other functions.
 */

.text
.globl spark_faceflux
.type spark_faceflux,@function

/* Fixed scratch block offsets (block pointed to by %rbp) */
.equ B_HYBRID,    0
.equ B_TINY,      8
.equ B_SMALLDENS, 16
.equ B_SMALLPRES, 24
.equ B_CVISC,     32
.equ B_FLUX,      40
.equ B_N,         48
.equ B_Q,         56
.equ B_SHOCK,     64
.equ B_COEF,      72
.equ B_RFACE,     80
.equ B_LFACE,     88
.equ B_S,         96       /* s0..s4 : 96,104,112,120,128 */
.equ B_T,         160      /* temporaries */
.equ B_SIZE,       960      /* enlarged: B_T region needs up to ~464 bytes, give headroom */

spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rax              /* alignment padding */

    sub $B_SIZE, %rsp
    mov %rsp, %rbp

    mov %rdi, B_N(%rbp)
    mov %rsi, B_Q(%rbp)
    mov %rdx, B_SHOCK(%rbp)
    mov %rcx, B_HYBRID(%rbp)
    mov %r8,  B_FLUX(%rbp)
    movsd %xmm0, B_TINY(%rbp)
    movsd %xmm1, B_SMALLDENS(%rbp)
    movsd %xmm2, B_SMALLPRES(%rbp)
    movsd %xmm3, B_CVISC(%rbp)

    mov B_N(%rbp), %rax
    add $2, %rax
    mov %rax, %r12                /* r12 = m = n+2, persistent */

    mov %r12, %rax
    shl $3, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, B_COEF(%rbp)

    mov %r12, %rax
    imul $56, %rax, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, B_RFACE(%rbp)

    mov %r12, %rax
    imul $56, %rax, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, B_LFACE(%rbp)

    /* keep stack 16-byte aligned after dynamic allocations (each chunk is
       rounded up to 16 already, and B_SIZE is a multiple of 16, so %rsp
       remains 16-byte aligned here) */

    /* ===================== STEP 1: Flattening ===================== */
    mov B_N(%rbp), %r13
    mov B_Q(%rbp), %r14
    mov B_COEF(%rbp), %rbx

    mov $-1, %r15                  /* c */
.Lflat_c:
    cmp %r13, %r15
    jg .Lflat_cend

    movsd .LC_one(%rip), %xmm8      /* running min over j in {c-1,c,c+1} */

    mov $-1, %rcx
.Lflat_j:
    cmp $1, %rcx
    jg .Lflat_jend

    lea (%r15,%rcx), %rax           /* j */
    lea 4(%rax), %rdx
    imul $56, %rdx, %rdx
    lea (%r14,%rdx), %rsi           /* &q[cell j] */

    movsd 32(%rsi), %xmm0           /* p[j] */
    movsd 40(%rsi), %xmm1           /* gamma[j] */
    movsd 88(%rsi), %xmm2            /* p[j+1]  (32+56) */
    movsd -24(%rsi), %xmm3           /* p[j-1]  (32-56) */
    movsd 144(%rsi), %xmm4           /* p[j+2]  (32+112) */
    movsd -80(%rsi), %xmm5           /* p[j-2]  (32-112) */
    movsd 64(%rsi), %xmm6             /* u[j+1]  (8+56) */
    movsd -48(%rsi), %xmm7            /* u[j-1]  (8-56) */

    movsd %xmm6, B_T+0(%rbp)
    movsd %xmm7, B_T+8(%rbp)

    movapd %xmm2, %xmm9
    subsd %xmm3, %xmm9
    andpd .LC_absmask(%rip), %xmm9       /* d */

    movapd %xmm4, %xmm10
    subsd %xmm5, %xmm10
    andpd .LC_absmask(%rip), %xmm10      /* |p2diff| */
    maxsd .LC_tinybeta(%rip), %xmm10
    movapd %xmm9, %xmm11
    divsd %xmm10, %xmm11                  /* beta */
    movsd %xmm11, B_T+16(%rbp)

    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    movapd %xmm9, %xmm13
    divsd %xmm12, %xmm13                   /* z */
    movsd %xmm13, B_T+24(%rbp)

    movsd B_T+0(%rbp), %xmm6
    movsd B_T+8(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jae .Lflat_valone

    movsd .LC_085(%rip), %xmm0
    movsd B_T+16(%rbp), %xmm11
    subsd %xmm11, %xmm0
    mulsd .LC_ten(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    minsd .LC_one(%rip), %xmm0

    movsd .LC_075(%rip), %xmm1
    movsd B_T+24(%rbp), %xmm13
    subsd %xmm13, %xmm1
    mulsd .LC_two(%rip), %xmm1
    minsd .LC_one(%rip), %xmm1

    maxsd %xmm1, %xmm0
    jmp .Lflat_valdone
.Lflat_valone:
    movsd .LC_one(%rip), %xmm0
.Lflat_valdone:
    minsd %xmm0, %xmm8

    inc %rcx
    jmp .Lflat_j
.Lflat_jend:
    lea 1(%r15), %rax
    movsd %xmm8, (%rbx,%rax,8)

    inc %r15
    jmp .Lflat_c
.Lflat_cend:

    /* ===================== STEP 2: Reconstruction ===================== */
    mov B_N(%rbp), %r13
    mov B_Q(%rbp), %r14
    mov B_COEF(%rbp), %rbx

    mov $-1, %r15
.Lrec_c:
    cmp %r13, %r15
    jg .Lrec_cend

    lea 1(%r15), %rax
    movsd (%rbx,%rax,8), %xmm0
    movsd %xmm0, B_T+32(%rbp)            /* coef */
    movsd .LC_one(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, B_T+40(%rbp)            /* 1-coef */

    lea 4(%r15), %rax
    imul $56, %rax, %rax
    lea (%r14,%rax), %r8                  /* &q[cell c] */

    xor %r9, %r9
.Lrec_v:
    cmp $7, %r9
    jge .Lrec_vend

    mov %r9, %rax
    shl $3, %rax
    lea -112(%r8,%rax), %rsi              /* &s0 */

    movsd (%rsi), %xmm0
    movsd 56(%rsi), %xmm1
    movsd 112(%rsi), %xmm2
    movsd 168(%rsi), %xmm3
    movsd 224(%rsi), %xmm4
    movsd %xmm0, B_S+0(%rbp)
    movsd %xmm1, B_S+8(%rbp)
    movsd %xmm2, B_S+16(%rbp)
    movsd %xmm3, B_S+24(%rbp)
    movsd %xmm4, B_S+32(%rbp)

    /* --- b1 --- */
    movapd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6                     /* s0-2s1+s2 */
    mulsd %xmm6, %xmm6
    mulsd .LC_13o12(%rip), %xmm6
    movapd %xmm1, %xmm5
    mulsd .LC_four(%rip), %xmm5
    movapd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movapd %xmm2, %xmm5
    mulsd .LC_three(%rip), %xmm5
    addsd %xmm5, %xmm7                      /* s0-4s1+3s2 */
    mulsd %xmm7, %xmm7
    mulsd .LC_quarter(%rip), %xmm7
    addsd %xmm7, %xmm6                       /* b1 */
    movsd %xmm6, B_T+48(%rbp)

    /* --- b2 --- */
    movapd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    movapd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6                       /* s1-2s2+s3 */
    mulsd %xmm6, %xmm6
    mulsd .LC_13o12(%rip), %xmm6
    movapd %xmm1, %xmm5
    subsd %xmm3, %xmm5                        /* s1-s3 */
    mulsd %xmm5, %xmm5
    mulsd .LC_quarter(%rip), %xmm5
    addsd %xmm5, %xmm6                        /* b2 */
    movsd %xmm6, B_T+56(%rbp)

    /* --- b3 --- */
    movapd %xmm3, %xmm5
    addsd %xmm5, %xmm5
    movapd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6                         /* s2-2s3+s4 */
    mulsd %xmm6, %xmm6
    mulsd .LC_13o12(%rip), %xmm6
    movapd %xmm2, %xmm5
    mulsd .LC_three(%rip), %xmm5
    movapd %xmm3, %xmm7
    mulsd .LC_four(%rip), %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5                          /* 3s2-4s3+s4 */
    mulsd %xmm5, %xmm5
    mulsd .LC_quarter(%rip), %xmm5
    addsd %xmm5, %xmm6                          /* b3 */
    movsd %xmm6, B_T+64(%rbp)

    /* tau = |b1-b3| */
    movsd B_T+48(%rbp), %xmm5
    movsd B_T+64(%rbp), %xmm6
    subsd %xmm6, %xmm5
    andpd .LC_absmask(%rip), %xmm5
    movsd %xmm5, B_T+72(%rbp)                   /* tau */

    /* c1,c2,c3 = 1 + tau/(bk+1e-36) */
    movsd B_T+48(%rbp), %xmm5
    addsd .LC_eps36(%rip), %xmm5
    movsd B_T+72(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC_one(%rip), %xmm6
    movsd %xmm6, B_T+80(%rbp)                   /* c1 */

    movsd B_T+56(%rbp), %xmm5
    addsd .LC_eps36(%rip), %xmm5
    movsd B_T+72(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC_one(%rip), %xmm6
    movsd %xmm6, B_T+88(%rbp)                   /* c2 */

    movsd B_T+64(%rbp), %xmm5
    addsd .LC_eps36(%rip), %xmm5
    movsd B_T+72(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC_one(%rip), %xmm6
    movsd %xmm6, B_T+96(%rbp)                   /* c3 */

    /* right weights 0.1,0.6,0.3 normalized */
    movsd B_T+80(%rbp), %xmm5
    mulsd .LC_p1(%rip), %xmm5
    movsd B_T+88(%rbp), %xmm6
    mulsd .LC_p6(%rip), %xmm6
    movsd B_T+96(%rbp), %xmm7
    mulsd .LC_p3(%rip), %xmm7
    movapd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    divsd %xmm0, %xmm5
    divsd %xmm0, %xmm6
    divsd %xmm0, %xmm7
    movsd %xmm5, B_T+104(%rbp)                  /* rw1 */
    movsd %xmm6, B_T+112(%rbp)                  /* rw2 */
    movsd %xmm7, B_T+120(%rbp)                  /* rw3 */

    /* left weights 0.3,0.6,0.1 normalized */
    movsd B_T+80(%rbp), %xmm5
    mulsd .LC_p3(%rip), %xmm5
    movsd B_T+88(%rbp), %xmm6
    mulsd .LC_p6(%rip), %xmm6
    movsd B_T+96(%rbp), %xmm7
    mulsd .LC_p1(%rip), %xmm7
    movapd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm0
    divsd %xmm0, %xmm5
    divsd %xmm0, %xmm6
    divsd %xmm0, %xmm7
    movsd %xmm5, B_T+128(%rbp)                  /* lw1 */
    movsd %xmm6, B_T+136(%rbp)                  /* lw2 */
    movsd %xmm7, B_T+144(%rbp)                  /* lw3 */

    /* reload s0..s4 */
    movsd B_S+0(%rbp), %xmm0
    movsd B_S+8(%rbp), %xmm1
    movsd B_S+16(%rbp), %xmm2
    movsd B_S+24(%rbp), %xmm3
    movsd B_S+32(%rbp), %xmm4

    /* right candidates */
    movapd %xmm0, %xmm5
    mulsd .LC_two(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .LC_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .LC_eleven(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1o6(%rip), %xmm5
    movsd %xmm5, B_T+152(%rbp)                   /* r1 */

    movapd %xmm1, %xmm5
    xorpd .LC_signmask(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd .LC_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd .LC_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1o6(%rip), %xmm5
    movsd %xmm5, B_T+160(%rbp)                   /* r2 */

    movapd %xmm2, %xmm5
    mulsd .LC_two(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd .LC_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd .LC_1o6(%rip), %xmm5
    movsd %xmm5, B_T+168(%rbp)                   /* r3 */

    /* left candidates */
    movapd %xmm0, %xmm5
    xorpd .LC_signmask(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .LC_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .LC_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1o6(%rip), %xmm5
    movsd %xmm5, B_T+176(%rbp)                   /* l1 */

    movapd %xmm1, %xmm5
    mulsd .LC_two(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd .LC_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd .LC_1o6(%rip), %xmm5
    movsd %xmm5, B_T+184(%rbp)                   /* l2 */

    movapd %xmm2, %xmm5
    mulsd .LC_eleven(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd .LC_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd .LC_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd .LC_1o6(%rip), %xmm5
    movsd %xmm5, B_T+192(%rbp)                   /* l3 */

    /* combine */
    movsd B_T+104(%rbp), %xmm5
    mulsd B_T+152(%rbp), %xmm5
    movsd B_T+112(%rbp), %xmm6
    mulsd B_T+160(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd B_T+120(%rbp), %xmm6
    mulsd B_T+168(%rbp), %xmm6
    addsd %xmm6, %xmm5                            /* right_raw */

    movsd B_T+128(%rbp), %xmm6
    mulsd B_T+176(%rbp), %xmm6
    movsd B_T+136(%rbp), %xmm7
    mulsd B_T+184(%rbp), %xmm7
    addsd %xmm7, %xmm6
    movsd B_T+144(%rbp), %xmm7
    mulsd B_T+192(%rbp), %xmm7
    addsd %xmm7, %xmm6                             /* left_raw */

    /* mix with coef; s2 = xmm2 */
    movsd B_T+32(%rbp), %xmm9                      /* coef */
    movsd B_T+40(%rbp), %xmm10                      /* 1-coef */

    mulsd %xmm9, %xmm5
    movapd %xmm2, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm5                              /* right mixed */

    mulsd %xmm9, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm6                              /* left mixed */

    /* monotonicity check: (right-s2)*(s2-left) <= 0 -> both = s2 */
    movapd %xmm5, %xmm7
    subsd %xmm2, %xmm7                               /* right-s2 */
    movapd %xmm2, %xmm0
    subsd %xmm6, %xmm0                                /* s2-left */
    mulsd %xmm0, %xmm7
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm7
    ja .Lrec_keep
    movapd %xmm2, %xmm5
    movapd %xmm2, %xmm6
.Lrec_keep:

    cmp $0, %r9
    jne .Lrec_notdens
    movsd B_SMALLDENS(%rbp), %xmm0
    maxsd %xmm0, %xmm5
    maxsd %xmm0, %xmm6
    jmp .Lrec_store
.Lrec_notdens:
    cmp $4, %r9
    jne .Lrec_store
    movsd B_SMALLPRES(%rbp), %xmm0
    maxsd %xmm0, %xmm5
    maxsd %xmm0, %xmm6
.Lrec_store:
    lea 1(%r15), %rax
    imul $7, %rax, %rax
    add %r9, %rax
    mov B_RFACE(%rbp), %rcx
    movsd %xmm5, (%rcx,%rax,8)
    mov B_LFACE(%rbp), %rcx
    movsd %xmm6, (%rcx,%rax,8)

    inc %r9
    jmp .Lrec_v
.Lrec_vend:

    inc %r15
    jmp .Lrec_c
.Lrec_cend:

    /* ===================== STEP 3+4: Riemann + viscosity ===================== */
    mov B_N(%rbp), %r13
    mov B_Q(%rbp), %r14
    mov B_SHOCK(%rbp), %rbx
    mov B_FLUX(%rbp), %r12            /* flux base, reuse r12 (m no longer needed) */

    xor %r15, %r15                     /* f */
.Lface_f:
    cmp %r13, %r15
    jg .Lface_fend

    mov B_RFACE(%rbp), %rax
    mov %r15, %rcx
    imul $7, %rcx, %rcx
    lea (%rax,%rcx,8), %rsi            /* &L state (rface of cell f-1, idx f) */

    mov B_LFACE(%rbp), %rax
    lea 1(%r15), %rcx
    imul $7, %rcx, %rcx
    lea (%rax,%rcx,8), %rdi            /* &R state (lface of cell f, idx f+1) */

    movsd 0(%rsi), %xmm0                /* rhoL */
    movsd 0(%rdi), %xmm1                /* rhoR */
    movsd 32(%rsi), %xmm2                /* pL */
    movsd 32(%rdi), %xmm3                /* pR */
    movsd B_TINY(%rbp), %xmm4

    xor %r8, %r8                         /* zero-flux flag */
    xorpd %xmm5, %xmm5

    comisd %xmm5, %xmm0
    jbe .Lchk2
    comisd %xmm4, %xmm0
    jae .Lchk2
    mov $1, %r8
.Lchk2:
    comisd %xmm5, %xmm1
    jbe .Lchk3
    comisd %xmm4, %xmm1
    jae .Lchk3
    mov $1, %r8
.Lchk3:
    comisd %xmm5, %xmm2
    jbe .Lchk4
    comisd %xmm4, %xmm2
    jae .Lchk4
    mov $1, %r8
.Lchk4:
    comisd %xmm5, %xmm3
    jbe .Lchk5
    comisd %xmm4, %xmm3
    jae .Lchk5
    mov $1, %r8
.Lchk5:

    test %r8, %r8
    jnz .Lface_zero

    /* -------- build left/right primitive + derived quantities -------- */
    movsd 8(%rsi), %xmm6                  /* uL */
    movsd 16(%rsi), %xmm7                 /* vL */
    movsd 24(%rsi), %xmm8                 /* wL */
    movsd 40(%rsi), %xmm9                 /* gammaL */
    movsd 48(%rsi), %xmm10                /* ieL */

    movsd %xmm0, B_T+0(%rbp)              /* rhoL */
    movsd %xmm6, B_T+8(%rbp)               /* uL */
    movsd %xmm7, B_T+16(%rbp)               /* vL */
    movsd %xmm8, B_T+24(%rbp)                /* wL */
    movsd %xmm2, B_T+32(%rbp)                 /* pL */
    movsd %xmm9, B_T+40(%rbp)                  /* gammaL */
    movsd %xmm10, B_T+48(%rbp)                  /* ieL */

    movsd 8(%rdi), %xmm6                  /* uR */
    movsd 16(%rdi), %xmm7                 /* vR */
    movsd 24(%rdi), %xmm8                 /* wR */
    movsd 40(%rdi), %xmm9                 /* gammaR */
    movsd 48(%rdi), %xmm10                /* ieR */

    movsd %xmm1, B_T+56(%rbp)             /* rhoR */
    movsd %xmm6, B_T+64(%rbp)              /* uR */
    movsd %xmm7, B_T+72(%rbp)               /* vR */
    movsd %xmm8, B_T+80(%rbp)                /* wR */
    movsd %xmm3, B_T+88(%rbp)                 /* pR */
    movsd %xmm9, B_T+96(%rbp)                  /* gammaR */
    movsd %xmm10, B_T+104(%rbp)                 /* ieR */

    /* sound speed L: sqrt(gammaL*pL/rhoL) */
    movsd B_T+40(%rbp), %xmm0
    mulsd B_T+32(%rbp), %xmm0
    divsd B_T+0(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, B_T+112(%rbp)            /* csL */

    movsd B_T+96(%rbp), %xmm0
    mulsd B_T+88(%rbp), %xmm0
    divsd B_T+56(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, B_T+120(%rbp)            /* csR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + ieL */
    movsd B_T+8(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd B_T+16(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd B_T+24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd B_T+0(%rbp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd B_T+48(%rbp), %xmm0
    movsd %xmm0, B_T+128(%rbp)            /* EL */

    movsd B_T+64(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd B_T+72(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd B_T+80(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd B_T+56(%rbp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd B_T+104(%rbp), %xmm0
    movsd %xmm0, B_T+136(%rbp)             /* ER */

    /* Conserved vectors UL(5): rho, rho*u, rho*v, rho*w, E */
    movsd B_T+0(%rbp), %xmm0
    movsd %xmm0, B_T+144(%rbp)              /* UL0 */
    movsd B_T+0(%rbp), %xmm0
    mulsd B_T+8(%rbp), %xmm0
    movsd %xmm0, B_T+152(%rbp)              /* UL1 */
    movsd B_T+0(%rbp), %xmm0
    mulsd B_T+16(%rbp), %xmm0
    movsd %xmm0, B_T+160(%rbp)              /* UL2 */
    movsd B_T+0(%rbp), %xmm0
    mulsd B_T+24(%rbp), %xmm0
    movsd %xmm0, B_T+168(%rbp)              /* UL3 */
    movsd B_T+128(%rbp), %xmm0
    movsd %xmm0, B_T+176(%rbp)              /* UL4 = EL */

    movsd B_T+56(%rbp), %xmm0
    movsd %xmm0, B_T+184(%rbp)              /* UR0 */
    movsd B_T+56(%rbp), %xmm0
    mulsd B_T+64(%rbp), %xmm0
    movsd %xmm0, B_T+192(%rbp)              /* UR1 */
    movsd B_T+56(%rbp), %xmm0
    mulsd B_T+72(%rbp), %xmm0
    movsd %xmm0, B_T+200(%rbp)              /* UR2 */
    movsd B_T+56(%rbp), %xmm0
    mulsd B_T+80(%rbp), %xmm0
    movsd %xmm0, B_T+208(%rbp)              /* UR3 */
    movsd B_T+136(%rbp), %xmm0
    movsd %xmm0, B_T+216(%rbp)              /* UR4 = ER */

    /* Physical fluxes FL(5), FR(5) */
    /* FL0 = rhoL*uL = UL1 */
    movsd B_T+152(%rbp), %xmm0
    movsd %xmm0, B_T+224(%rbp)              /* FL0 */
    /* FL1 = rhoL*uL*uL + pL */
    movsd B_T+152(%rbp), %xmm0
    mulsd B_T+8(%rbp), %xmm0
    addsd B_T+32(%rbp), %xmm0
    movsd %xmm0, B_T+232(%rbp)              /* FL1 */
    /* FL2 = rhoL*uL*vL = UL1*vL */
    movsd B_T+152(%rbp), %xmm0
    mulsd B_T+16(%rbp), %xmm0
    movsd %xmm0, B_T+240(%rbp)              /* FL2 */
    /* FL3 = rhoL*uL*wL */
    movsd B_T+152(%rbp), %xmm0
    mulsd B_T+24(%rbp), %xmm0
    movsd %xmm0, B_T+248(%rbp)              /* FL3 */
    /* FL4 = (EL+pL)*uL */
    movsd B_T+128(%rbp), %xmm0
    addsd B_T+32(%rbp), %xmm0
    mulsd B_T+8(%rbp), %xmm0
    movsd %xmm0, B_T+256(%rbp)              /* FL4 */

    movsd B_T+192(%rbp), %xmm0
    movsd %xmm0, B_T+264(%rbp)              /* FR0 */
    movsd B_T+192(%rbp), %xmm0
    mulsd B_T+64(%rbp), %xmm0
    addsd B_T+88(%rbp), %xmm0
    movsd %xmm0, B_T+272(%rbp)              /* FR1 */
    movsd B_T+192(%rbp), %xmm0
    mulsd B_T+72(%rbp), %xmm0
    movsd %xmm0, B_T+280(%rbp)              /* FR2 */
    movsd B_T+192(%rbp), %xmm0
    mulsd B_T+80(%rbp), %xmm0
    movsd %xmm0, B_T+288(%rbp)              /* FR3 */
    movsd B_T+136(%rbp), %xmm0
    addsd B_T+88(%rbp), %xmm0
    mulsd B_T+64(%rbp), %xmm0
    movsd %xmm0, B_T+296(%rbp)              /* FR4 */

    /* SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR) */
    movsd B_T+8(%rbp), %xmm0
    subsd B_T+112(%rbp), %xmm0
    movsd B_T+64(%rbp), %xmm1
    subsd B_T+120(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, B_T+304(%rbp)              /* SL */

    movsd B_T+8(%rbp), %xmm0
    addsd B_T+112(%rbp), %xmm0
    movsd B_T+64(%rbp), %xmm1
    addsd B_T+120(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, B_T+312(%rbp)              /* SR */

    /* determine shock flag at f-1 and f */
    mov B_SHOCK(%rbp), %rcx
    mov %r15, %rdx                          /* cell f-1 -> shock idx f (since (i+1) with i=f-1 -> f) */
    mov (%rcx,%rdx,8), %rdx
    mov %r15, %rax
    inc %rax                                 /* cell f -> shock idx f+1 */
    mov (%rcx,%rax,8), %rax
    or %rax, %rdx                            /* shockflag = shock[f-1]|shock[f] (nonzero if either set) */

    mov B_HYBRID(%rbp), %rcx
    test %rcx, %rcx
    jz .Lface_hllc

    test %rdx, %rdx
    jz .Lface_hllc

    /* ---- HLL branch ---- */
    xorpd %xmm0, %xmm0
    movsd B_T+304(%rbp), %xmm1               /* SL */
    comisd %xmm0, %xmm1
    ja .Lhll_left                             /* SL > 0 */
    movsd B_T+312(%rbp), %xmm2                /* SR */
    comisd %xmm0, %xmm2
    jb .Lhll_right                             /* SR < 0 */

    /* middle: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd B_T+312(%rbp), %xmm10               /* SR */
    movsd B_T+304(%rbp), %xmm11               /* SL */
    movapd %xmm10, %xmm12
    subsd %xmm11, %xmm12                       /* SR - SL */
    movapd %xmm10, %xmm13
    mulsd %xmm11, %xmm13                       /* SR*SL */

    mov $0, %r9
.Lhll_loop:
    cmp $5, %r9
    jge .Lhll_done
    mov %r9, %rax
    shl $3, %rax
    movsd B_T+224(%rbp,%rax), %xmm0           /* FL[v] */
    movsd B_T+264(%rbp,%rax), %xmm1           /* FR[v] */
    movsd B_T+144(%rbp,%rax), %xmm2           /* UL[v] */
    movsd B_T+184(%rbp,%rax), %xmm3           /* UR[v] */
    mulsd %xmm10, %xmm0                        /* SR*FL */
    movapd %xmm1, %xmm4
    mulsd %xmm11, %xmm4                         /* SL*FR */
    subsd %xmm4, %xmm0
    movapd %xmm3, %xmm4
    subsd %xmm2, %xmm4                           /* UR-UL */
    mulsd %xmm13, %xmm4
    addsd %xmm4, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, B_T+320(%rbp,%rax)              /* result flux[v] */
    inc %r9
    jmp .Lhll_loop
.Lhll_done:
    jmp .Lface_store

.Lhll_left:
    mov $0, %r9
.Lhll_left_loop:
    cmp $5, %r9
    jge .Lface_store
    mov %r9, %rax
    shl $3, %rax
    movsd B_T+224(%rbp,%rax), %xmm0
    movsd %xmm0, B_T+320(%rbp,%rax)
    inc %r9
    jmp .Lhll_left_loop

.Lhll_right:
    mov $0, %r9
.Lhll_right_loop:
    cmp $5, %r9
    jge .Lface_store
    mov %r9, %rax
    shl $3, %rax
    movsd B_T+264(%rbp,%rax), %xmm0
    movsd %xmm0, B_T+320(%rbp,%rax)
    inc %r9
    jmp .Lhll_right_loop

.Lface_hllc:
    /* ---- HLLC branch ---- */
    xorpd %xmm0, %xmm0
    movsd B_T+304(%rbp), %xmm1                 /* SL */
    comisd %xmm1, %xmm0
    jae .Lhllc_notleft                           /* if 0 >= SL i.e. SL<=0, not pure-left */
    /* SL > 0 => left flux */
    mov $0, %r9
.Lhllc_pureleft:
    cmp $5, %r9
    jge .Lface_store
    mov %r9, %rax
    shl $3, %rax
    movsd B_T+224(%rbp,%rax), %xmm0
    movsd %xmm0, B_T+320(%rbp,%rax)
    inc %r9
    jmp .Lhllc_pureleft

.Lhllc_notleft:
    /* compute qs and ps */
    movsd B_T+56(%rbp), %xmm0          /* rhoR */
    movsd B_T+64(%rbp), %xmm1          /* uR */
    movsd B_T+312(%rbp), %xmm2          /* SR */
    movapd %xmm2, %xmm3
    subsd %xmm1, %xmm3                  /* SR-uR */
    movapd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4                   /* rhoR*uR*(SR-uR) */

    movsd B_T+0(%rbp), %xmm5            /* rhoL */
    movsd B_T+8(%rbp), %xmm6             /* uL */
    movsd B_T+304(%rbp), %xmm7            /* SL */
    movapd %xmm7, %xmm8
    subsd %xmm6, %xmm8                    /* SL-uL */
    movapd %xmm5, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9                     /* rhoL*uL*(SL-uL) */

    subsd %xmm9, %xmm4                      /* rhoR uR(SR-uR) - rhoL uL(SL-uL) */
    movsd B_T+32(%rbp), %xmm10               /* pL */
    addsd %xmm10, %xmm4
    movsd B_T+88(%rbp), %xmm11                /* pR */
    subsd %xmm11, %xmm4                        /* numerator */

    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12                        /* rhoR*(SR-uR) */
    movapd %xmm5, %xmm13
    mulsd %xmm8, %xmm13                        /* rhoL*(SL-uL) */
    subsd %xmm13, %xmm12                       /* denominator */

    divsd %xmm12, %xmm4
    movsd %xmm4, B_T+328(%rbp)                  /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movapd %xmm4, %xmm14
    subsd %xmm6, %xmm14                         /* qs-uL */
    movapd %xmm5, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm14, %xmm15                        /* rhoL*(SL-uL)*(qs-uL) */
    addsd %xmm10, %xmm15
    movsd %xmm15, B_T+336(%rbp)                  /* ps */

    xorpd %xmm0, %xmm0
    movsd B_T+328(%rbp), %xmm1                   /* qs */
    comisd %xmm0, %xmm1
    jae .Lhllc_leftstar                           /* qs >= 0 -> left star */

    /* qs < 0: check SR */
    movsd B_T+312(%rbp), %xmm2
    comisd %xmm0, %xmm2
    jb .Lhllc_pureright_lbl                        /* SR < 0 -> right flux */
    jmp .Lhllc_rightstar

.Lhllc_pureright_lbl:
    mov $0, %r9
.Lhllc_pureright:
    cmp $5, %r9
    jge .Lface_store
    mov %r9, %rax
    shl $3, %rax
    movsd B_T+264(%rbp,%rax), %xmm0
    movsd %xmm0, B_T+320(%rbp,%rax)
    inc %r9
    jmp .Lhllc_pureright

.Lhllc_leftstar:
    /* side = L: rho=rhoL,u=uL,v=vL,w=wL,p=pL,E=EL,S=SL; cons=UL; flux=FL */
    movsd B_T+0(%rbp), %xmm0            /* rho */
    movsd B_T+8(%rbp), %xmm1             /* u */
    movsd B_T+16(%rbp), %xmm2             /* v */
    movsd B_T+24(%rbp), %xmm3              /* w */
    movsd B_T+32(%rbp), %xmm4               /* p */
    movsd B_T+128(%rbp), %xmm5               /* E */
    movsd B_T+304(%rbp), %xmm6                /* S */
    lea B_T+144(%rbp), %rax                    /* cons base */
    lea B_T+224(%rbp), %rcx                     /* flux base */
    jmp .Lhllc_star_common

.Lhllc_rightstar:
    movsd B_T+56(%rbp), %xmm0
    movsd B_T+64(%rbp), %xmm1
    movsd B_T+72(%rbp), %xmm2
    movsd B_T+80(%rbp), %xmm3
    movsd B_T+88(%rbp), %xmm4
    movsd B_T+136(%rbp), %xmm5
    movsd B_T+312(%rbp), %xmm6
    lea B_T+184(%rbp), %rax
    lea B_T+264(%rbp), %rcx

.Lhllc_star_common:
    /* store side quantities to fixed temps to free xmm regs */
    movsd %xmm0, B_T+344(%rbp)   /* rho */
    movsd %xmm1, B_T+352(%rbp)   /* u */
    movsd %xmm2, B_T+360(%rbp)   /* v */
    movsd %xmm3, B_T+368(%rbp)   /* w */
    movsd %xmm4, B_T+376(%rbp)   /* p */
    movsd %xmm5, B_T+384(%rbp)   /* E */
    movsd %xmm6, B_T+392(%rbp)   /* S */
    mov %rax, B_T+400(%rbp)      /* cons base ptr */
    mov %rcx, B_T+408(%rbp)      /* flux base ptr */

    /* r = (S-u)/(S-qs) */
    movsd B_T+392(%rbp), %xmm0
    subsd B_T+352(%rbp), %xmm0      /* S-u */
    movsd B_T+392(%rbp), %xmm1
    subsd B_T+328(%rbp), %xmm1       /* S-qs */
    movapd %xmm1, %xmm2               /* keep S-qs for later term */
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3                 /* r */
    movsd %xmm3, B_T+416(%rbp)         /* r */

    /* star[0] = rho*r */
    movsd B_T+344(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, B_T+424(%rbp)          /* star0 */
    /* star[1] = rho*r*qs */
    movsd B_T+328(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, B_T+432(%rbp)           /* star1 */
    /* star[2] = rho*v*r */
    movsd B_T+344(%rbp), %xmm0
    mulsd B_T+360(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, B_T+440(%rbp)           /* star2 */
    /* star[3] = rho*w*r */
    movsd B_T+344(%rbp), %xmm0
    mulsd B_T+368(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, B_T+448(%rbp)           /* star3 */
    /* star[4] = E*r + (ps*qs - p*u)/(S-qs) */
    movsd B_T+384(%rbp), %xmm0
    mulsd %xmm3, %xmm0
    movsd B_T+336(%rbp), %xmm4            /* ps */
    mulsd B_T+328(%rbp), %xmm4             /* ps*qs */
    movsd B_T+376(%rbp), %xmm5              /* p */
    mulsd B_T+352(%rbp), %xmm5               /* p*u */
    subsd %xmm5, %xmm4
    divsd %xmm2, %xmm4                        /* /(S-qs) */
    addsd %xmm4, %xmm0
    movsd %xmm0, B_T+456(%rbp)                 /* star4 */

    /* flux[v] = sideflux[v] + S*(star[v]-cons[v]) */
    mov B_T+400(%rbp), %rax
    mov B_T+408(%rbp), %rcx
    movsd B_T+392(%rbp), %xmm9              /* S */
    mov $0, %r9
.Lhllc_star_loop:
    cmp $5, %r9
    jge .Lface_store
    mov %r9, %rdx
    shl $3, %rdx
    movsd B_T+424(%rbp,%rdx), %xmm0         /* star[v] */
    movsd (%rax,%rdx), %xmm1                 /* cons[v] */
    subsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0
    movsd (%rcx,%rdx), %xmm2                  /* sideflux[v] */
    addsd %xmm2, %xmm0
    movsd %xmm0, B_T+320(%rbp,%rdx)
    inc %r9
    jmp .Lhllc_star_loop

.Lface_zero:
    xor %r9, %r9
.Lface_zero_loop:
    cmp $5, %r9
    jge .Lface_store
    mov %r9, %rdx
    shl $3, %rdx
    xorpd %xmm0, %xmm0
    movsd %xmm0, B_T+320(%rbp,%rdx)
    inc %r9
    jmp .Lface_zero_loop

.Lface_store:
    /* ---- viscosity term, added unconditionally ---- */
    /* cell A = f-1, cell B = f, from q */
    lea 4(%r15), %rcx
    dec %rcx                              /* (f-1)+4 = f+3 */
    imul $56, %rcx, %rcx
    lea (%r14,%rcx), %rsi                  /* &q[cell f-1] */

    lea 4(%r15), %rcx
    imul $56, %rcx, %rcx
    lea (%r14,%rcx), %rdi                   /* &q[cell f] */

    movsd 0(%rsi), %xmm0      /* rhoA */
    movsd 8(%rsi), %xmm1      /* uA */
    movsd 16(%rsi), %xmm2     /* vA */
    movsd 24(%rsi), %xmm3     /* wA */
    movsd 48(%rsi), %xmm4     /* ieA */

    movsd 0(%rdi), %xmm5      /* rhoB */
    movsd 8(%rdi), %xmm6      /* uB */
    movsd 16(%rdi), %xmm7     /* vB */
    movsd 24(%rdi), %xmm8     /* wB */
    movsd 48(%rdi), %xmm9     /* ieB */

    /* nu = cvisc * max(uA-uB, 0) */
    movapd %xmm1, %xmm10
    subsd %xmm6, %xmm10         /* uA-uB */
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    mulsd B_CVISC(%rbp), %xmm10   /* nu */

    /* consA(5): rho, rho*u, rho*v, rho*w, rho*(u^2+v^2+w^2)/2+ie */
    movsd %xmm0, B_T+464(%rbp)
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, B_T+472(%rbp)
    movapd %xmm0, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, B_T+480(%rbp)
    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, B_T+488(%rbp)

    movapd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    movapd %xmm2, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm3, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm0, %xmm12
    mulsd .LC_half(%rip), %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, B_T+496(%rbp)             /* consA4 */

    movsd %xmm5, B_T+504(%rbp)
    movapd %xmm5, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, B_T+512(%rbp)
    movapd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, B_T+520(%rbp)
    movapd %xmm5, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, B_T+528(%rbp)

    movapd %xmm6, %xmm12
    mulsd %xmm6, %xmm12
    movapd %xmm7, %xmm13
    mulsd %xmm7, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm5, %xmm12
    mulsd .LC_half(%rip), %xmm12
    addsd %xmm9, %xmm12
    movsd %xmm12, B_T+536(%rbp)              /* consB4 */

    /* add nu*(consA-consB) to flux and write out */
    mov $0, %r9
.Lvisc_loop:
    cmp $5, %r9
    jge .Lvisc_done
    mov %r9, %rdx
    shl $3, %rdx
    movsd B_T+464(%rbp,%rdx), %xmm0            /* consA[v] */
    movsd B_T+504(%rbp,%rdx), %xmm1            /* consB[v] */
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd B_T+320(%rbp,%rdx), %xmm2            /* current flux[v] */
    addsd %xmm2, %xmm0
    /* compute flux address: flux + f*40 + v*8 */
    mov %r15, %rax
    imul $40, %rax, %rax
    add %rdx, %rax
    movsd %xmm0, (%r12,%rax)
    inc %r9
    jmp .Lvisc_loop
.Lvisc_done:

    inc %r15
    jmp .Lface_f
.Lface_fend:

    mov %rbp, %rsp
    add $B_SIZE, %rsp
    pop %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.LC_signmask:   .quad 0x8000000000000000, 0
.LC_absmask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.LC_one:        .double 1.0
.LC_two:        .double 2.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_seven:      .double 7.0
.LC_ten:        .double 10.0
.LC_eleven:     .double 11.0
.LC_quarter:    .double 0.25
.LC_half:       .double 0.5
.LC_13o12:      .double 1.0833333333333333
.LC_1o6:        .double 0.16666666666666666
.LC_eps36:      .double 1e-36
.LC_tinybeta:   .double 1e-99
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_p1:         .double 0.1
.LC_p3:         .double 0.3
.LC_p6:         .double 0.6

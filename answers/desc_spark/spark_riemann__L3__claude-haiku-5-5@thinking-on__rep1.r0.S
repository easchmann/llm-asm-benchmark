/* spark_riemann: HLLC / HLLE Riemann solver for n+1 faces (x86-64 SysV, GNU as, AT&T).
 * Scalar SSE2 only; no calls. */

    .section .rodata
    .p2align 3
.LChalf:
    .double 0.5

/* ------------------------------------------------------------------
 * SIDE P, so, fo, uo
 *   Load one state from (P) (7 doubles), and store into the frame:
 *     state at so+{0:rho,8:u,16:v,24:w,32:p,40:cs,48:E}
 *     conserved at uo+{0..32}, physical flux at fo+{0..32}
 *   Clobbers xmm0-xmm10.
 * ------------------------------------------------------------------ */
    .macro SIDE P, so, fo, uo
    movsd 0(\P), %xmm0
    movsd %xmm0, \so+0(%rsp)
    movsd 8(\P), %xmm1
    movsd %xmm1, \so+8(%rsp)
    movsd 16(\P), %xmm2
    movsd %xmm2, \so+16(%rsp)
    movsd 24(\P), %xmm3
    movsd %xmm3, \so+24(%rsp)
    movsd 32(\P), %xmm4
    movsd %xmm4, \so+32(%rsp)
    /* sound speed = sqrt(gamma*p/rho) */
    movsd 40(\P), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5
    movsd %xmm5, \so+40(%rsp)
    /* E = 0.5*rho*(u^2+v^2+w^2) + e */
    movapd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm0, %xmm8
    mulsd .LChalf(%rip), %xmm8
    mulsd %xmm6, %xmm8
    addsd 48(\P), %xmm8
    movsd %xmm8, \so+48(%rsp)
    /* conserved vector */
    movsd %xmm0, \uo+0(%rsp)
    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9              /* rho*u */
    movsd %xmm9, \uo+8(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, \uo+16(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, \uo+24(%rsp)
    movsd %xmm8, \uo+32(%rsp)
    /* physical flux */
    movsd %xmm9, \fo+0(%rsp)                 /* rho*u */
    movapd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10                      /* rho*u*u + p */
    movsd %xmm10, \fo+8(%rsp)
    movapd %xmm9, %xmm10
    mulsd %xmm2, %xmm10                      /* rho*u*v */
    movsd %xmm10, \fo+16(%rsp)
    movapd %xmm9, %xmm10
    mulsd %xmm3, %xmm10                      /* rho*u*w */
    movsd %xmm10, \fo+24(%rsp)
    movapd %xmm8, %xmm10
    addsd %xmm4, %xmm10
    mulsd %xmm1, %xmm10                      /* (E+p)*u */
    movsd %xmm10, \fo+32(%rsp)
    .endm

/* CHKT off : if 0 < x < tiny (x at off(%rsp)) jump to .Lzero */
    .macro CHKT off
    movsd \off(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe 1f
    movsd 384(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lzero
1:
    .endm

/* HLLE element k: RES[k] = (SR*FL[k] - SL*FR[k] + (SR*SL)*(UR[k]-UL[k])) / (SR-SL)
 * xmm10 = SR*SL, xmm11 = SR-SL */
    .macro HLLEK k
    movsd 128+8*\k(%rsp), %xmm0
    mulsd 296(%rsp), %xmm0
    movsd 208+8*\k(%rsp), %xmm1
    mulsd 288(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 248+8*\k(%rsp), %xmm2
    subsd 168+8*\k(%rsp), %xmm2
    mulsd %xmm10, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm11, %xmm0
    movsd %xmm0, 336+8*\k(%rsp)
    .endm

/* CPY dst, src : copy 5 doubles between frame offsets */
    .macro CPY dst, src
    movsd \src+0(%rsp), %xmm0
    movsd %xmm0, \dst+0(%rsp)
    movsd \src+8(%rsp), %xmm0
    movsd %xmm0, \dst+8(%rsp)
    movsd \src+16(%rsp), %xmm0
    movsd %xmm0, \dst+16(%rsp)
    movsd \src+24(%rsp), %xmm0
    movsd %xmm0, \dst+24(%rsp)
    movsd \src+32(%rsp), %xmm0
    movsd %xmm0, \dst+32(%rsp)
    .endm

/* STARCALC so, fo, uo : HLLC star flux of side (state so, flux fo, conserved uo)
 * uses S at 320, qs at 304, ps at 312; writes RES at 336..375 */
    .macro STARCALC so, fo, uo
    movsd 320(%rsp), %xmm1
    subsd 304(%rsp), %xmm1                   /* S - qs */
    movsd 320(%rsp), %xmm2
    subsd \so+8(%rsp), %xmm2                 /* S - u */
    divsd %xmm1, %xmm2                       /* r */
    movsd \so+0(%rsp), %xmm3
    mulsd %xmm2, %xmm3                       /* star0 = rho*r */
    movapd %xmm3, %xmm4
    mulsd 304(%rsp), %xmm4                   /* star1 = rho*r*qs */
    movsd \uo+16(%rsp), %xmm5
    mulsd %xmm2, %xmm5                       /* star2 = rho*v*r */
    movsd \uo+24(%rsp), %xmm6
    mulsd %xmm2, %xmm6                       /* star3 = rho*w*r */
    movsd \so+48(%rsp), %xmm7
    mulsd %xmm2, %xmm7                       /* E*r */
    movsd 312(%rsp), %xmm8
    mulsd 304(%rsp), %xmm8                   /* ps*qs */
    movsd \so+32(%rsp), %xmm9
    mulsd \so+8(%rsp), %xmm9                 /* p*u */
    subsd %xmm9, %xmm8
    divsd %xmm1, %xmm8                       /* (ps*qs - p*u)/(S-qs) */
    addsd %xmm8, %xmm7                       /* star4 */
    /* RES[k] = F[k] + S*(star[k] - U[k]) */
    movapd %xmm3, %xmm10
    subsd \uo+0(%rsp), %xmm10
    mulsd 320(%rsp), %xmm10
    addsd \fo+0(%rsp), %xmm10
    movsd %xmm10, 336(%rsp)
    movapd %xmm4, %xmm10
    subsd \uo+8(%rsp), %xmm10
    mulsd 320(%rsp), %xmm10
    addsd \fo+8(%rsp), %xmm10
    movsd %xmm10, 344(%rsp)
    movapd %xmm5, %xmm10
    subsd \uo+16(%rsp), %xmm10
    mulsd 320(%rsp), %xmm10
    addsd \fo+16(%rsp), %xmm10
    movsd %xmm10, 352(%rsp)
    movapd %xmm6, %xmm10
    subsd \uo+24(%rsp), %xmm10
    mulsd 320(%rsp), %xmm10
    addsd \fo+24(%rsp), %xmm10
    movsd %xmm10, 360(%rsp)
    movapd %xmm7, %xmm10
    subsd \uo+32(%rsp), %xmm10
    mulsd 320(%rsp), %xmm10
    addsd \fo+32(%rsp), %xmm10
    movsd %xmm10, 368(%rsp)
    .endm

/* ------------------------------------------------------------------
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *   rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
 *
 * Callee-saved use:
 *   rbx = f, r12 = n, r13 = qm, r14 = qp, r15 = shock, rbp = &flux[5f]
 * Frame (392 bytes):
 *   0..55   left state   (rho,u,v,w,p,cs,E)
 *   64..119 right state
 *   128..167 FL,  168..207 UL,  208..247 FR,  248..287 UR
 *   288 SL, 296 SR, 304 qs, 312 ps, 320 S
 *   336..375 RES, 376 hybrid, 384 tiny
 * ------------------------------------------------------------------ */
    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $392, %rsp

    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, 376(%rsp)
    movsd %xmm0, 384(%rsp)
    mov %r9, %rbp
    xor %ebx, %ebx

.Lloop:
    cmp %r12, %rbx
    jg .Ldone

    /* rsi = &qp[7f]  (left state: right face of cell f-1)
     * rdi = &qm[7(f+1)] (right state: left face of cell f) */
    mov %rbx, %rax
    imul $7, %rax, %rax
    lea (%r14,%rax,8), %rsi
    lea 7(%rax), %rax
    lea (%r13,%rax,8), %rdi

    SIDE %rsi, 0, 128, 168
    SIDE %rdi, 64, 208, 248

    /* zero flux if any density/pressure is in (0, tiny) */
    CHKT 0
    CHKT 64
    CHKT 32
    CHKT 96

    /* SL = min(uL-csL, uR-csR) */
    movsd 8(%rsp), %xmm0
    subsd 40(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd 104(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 288(%rsp)

    /* SR = max(uL+csL, uR+csR) */
    movsd 8(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    addsd 104(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 296(%rsp)

    /* hybrid selection */
    cmpq $0, 376(%rsp)
    je .Lhllc
    cmpq $0, (%r15,%rbx,8)
    jne .Lhlle
    cmpq $0, 8(%r15,%rbx,8)
    jne .Lhlle

/* ---------------- HLLC ---------------- */
.Lhllc:
    movsd 288(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lcopy_FL                            /* SL >= 0 */

    /* A = rhoR*uR*(SR-uR) */
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    subsd 72(%rsp), %xmm1                    /* SR-uR */
    mulsd %xmm1, %xmm0
    /* B = rhoL*uL*(SL-uL) */
    movsd 0(%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    movsd 288(%rsp), %xmm3
    subsd 8(%rsp), %xmm3                     /* SL-uL */
    mulsd %xmm3, %xmm2
    /* C = rhoR*(SR-uR) */
    movsd 64(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    /* D = rhoL*(SL-uL) */
    movsd 0(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    /* num = A - B + pL - pR */
    movapd %xmm0, %xmm6
    subsd %xmm2, %xmm6
    addsd 32(%rsp), %xmm6
    subsd 96(%rsp), %xmm6
    /* den = C - D ; qs = num/den */
    movapd %xmm4, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm7, %xmm6
    movsd %xmm6, 304(%rsp)
    /* ps = D*(qs-uL) + pL */
    movapd %xmm6, %xmm8
    subsd 8(%rsp), %xmm8
    mulsd %xmm5, %xmm8
    addsd 32(%rsp), %xmm8
    movsd %xmm8, 312(%rsp)

    /* qs >= 0 -> left star with S = SL */
    movsd 304(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lqs_neg
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    STARCALC 0, 128, 168
    jmp .Lstore

.Lqs_neg:
    /* SR < 0 -> right physical flux */
    movsd 296(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lcopy_FR
    /* SR >= 0 -> right star with S = SR */
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    STARCALC 64, 208, 248
    jmp .Lstore

/* ---------------- HLLE ---------------- */
.Lhlle:
    movsd 288(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lcopy_FL                             /* SL > 0 */
    movsd 296(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lcopy_FR                             /* SR < 0 */
    movsd 296(%rsp), %xmm10
    mulsd 288(%rsp), %xmm10                  /* SR*SL */
    movsd 296(%rsp), %xmm11
    subsd 288(%rsp), %xmm11                  /* SR-SL */
    HLLEK 0
    HLLEK 1
    HLLEK 2
    HLLEK 3
    HLLEK 4
    jmp .Lstore

.Lcopy_FL:
    CPY 336, 128
    jmp .Lstore

.Lcopy_FR:
    CPY 336, 208
    jmp .Lstore

/* write RES to flux[5f .. 5f+4] */
.Lstore:
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 344(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 352(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 360(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 368(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .Lnext

.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, 8(%rbp)
    movsd %xmm0, 16(%rbp)
    movsd %xmm0, 24(%rbp)
    movsd %xmm0, 32(%rbp)
    jmp .Lnext

.Lnext:
    add $40, %rbp
    inc %rbx
    jmp .Lloop

.Ldone:
    add $392, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits

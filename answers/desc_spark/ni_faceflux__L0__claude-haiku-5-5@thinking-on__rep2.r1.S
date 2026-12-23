/* ni_faceflux - x86-64 System V implementation (GNU as, AT&T syntax)
   Scalar SSE2 only; no calls, no libm. Operation order follows the C source. */

        .set PREVP,   0
        .set QM,      56
        .set QP,      112
        .set UL,      168
        .set UR,      208
        .set FL,      248
        .set FR,      288
        .set US,      328
        .set UA,      368
        .set UB,      408
        .set FLAT,    448
        .set ONEMF,   456
        .set AL,      464
        .set AR,      472
        .set SL,      480
        .set SR,      488
        .set LM,      496
        .set RM,      504
        .set CONTACT, 512
        .set PSTAR,   520
        .set MM,      528
        .set HLL,     536
        .set TINY,    544
        .set SDENS,   552
        .set SPRES,   560
        .set CVISC,   568
        .set FLUXP,   576
        .set HYB,     584
        .set VISC,    592
        .set NU,      600
        .set CP1,     608
        .set CP2,     616
        .set CP3,     624
        .set CM1,     632
        .set CM2,     640
        .set CM3,     648
        .set B1,      656
        .set B2,      664
        .set B3,      672
        .set TAU,     680
        .set C1312,   688
        .set FRAME,   704

/* ---------------------------------------------------------------
   CONS sb, sd, ud : u = cons(q) with q at sd(sb), u at ud(%rsp)
   --------------------------------------------------------------- */
        .macro CONS sb, sd, ud
        movsd \sd(\sb), %xmm0              # d
        movsd %xmm0, \ud(%rsp)             # u0 = d
        movsd \sd+8(\sb), %xmm1            # vx
        movapd %xmm0, %xmm2
        mulsd %xmm1, %xmm2                 # d*vx
        movsd %xmm2, \ud+8(%rsp)           # u1
        movsd \sd+16(\sb), %xmm3           # vy
        movapd %xmm0, %xmm4
        mulsd %xmm3, %xmm4                 # d*vy
        movsd %xmm4, \ud+16(%rsp)          # u2
        movsd \sd+24(\sb), %xmm5           # vz
        movapd %xmm0, %xmm6
        mulsd %xmm5, %xmm6                 # d*vz
        movsd %xmm6, \ud+24(%rsp)          # u3
        movapd %xmm1, %xmm7
        mulsd %xmm1, %xmm7                 # vx*vx
        movapd %xmm3, %xmm8
        mulsd %xmm3, %xmm8                 # vy*vy
        addsd %xmm8, %xmm7
        movapd %xmm5, %xmm8
        mulsd %xmm5, %xmm8                 # vz*vz
        addsd %xmm8, %xmm7                 # sumsq
        mulsd .LC050(%rip), %xmm0          # 0.5*d
        mulsd %xmm7, %xmm0                 # (0.5*d)*sumsq
        addsd \sd+48(\sb), %xmm0           # + rhoe
        movsd %xmm0, \ud+32(%rsp)          # u4
        .endm

/* ---------------------------------------------------------------
   PHYS qd, ud, fd : f = phys(q, u) with all arrays on the stack
   --------------------------------------------------------------- */
        .macro PHYS qd, ud, fd
        movsd \qd+8(%rsp), %xmm0           # un = vx
        movsd \ud(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \fd(%rsp)             # f0 = u0*un
        movsd \ud+8(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        addsd \qd+32(%rsp), %xmm1          # f1 = u1*un + p
        movsd %xmm1, \fd+8(%rsp)
        movsd \ud+16(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \fd+16(%rsp)          # f2
        movsd \ud+24(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd %xmm1, \fd+24(%rsp)          # f3
        movsd \ud+32(%rsp), %xmm1
        addsd \qd+32(%rsp), %xmm1          # u4 + p
        mulsd %xmm0, %xmm1
        movsd %xmm1, \fd+32(%rsp)          # f4 = (u4+p)*un
        .endm

/* ---------------------------------------------------------------
   STAR qd, ud, bnd : us from star(q, u, bound, contact, pstar)
   --------------------------------------------------------------- */
        .macro STAR qd, ud, bnd
        movsd \bnd(%rsp), %xmm0            # bound
        movsd \qd+8(%rsp), %xmm1           # un
        movapd %xmm0, %xmm2
        subsd %xmm1, %xmm2                 # numer = bound - un
        movapd %xmm0, %xmm3
        subsd CONTACT(%rsp), %xmm3         # denom = bound - contact
        movsd \qd(%rsp), %xmm4             # dens
        mulsd %xmm2, %xmm4
        divsd %xmm3, %xmm4
        movsd %xmm4, US(%rsp)              # us0
        movsd \ud+16(%rsp), %xmm4          # u2
        mulsd %xmm2, %xmm4
        divsd %xmm3, %xmm4
        movsd %xmm4, US+16(%rsp)           # us2
        movsd \ud+24(%rsp), %xmm4          # u3
        mulsd %xmm2, %xmm4
        divsd %xmm3, %xmm4
        movsd %xmm4, US+24(%rsp)           # us3
        movsd US(%rsp), %xmm4
        mulsd CONTACT(%rsp), %xmm4
        movsd %xmm4, US+8(%rsp)            # us1 = us0*contact
        movsd \ud+32(%rsp), %xmm4          # u4
        mulsd %xmm2, %xmm4                 # u4*numer
        movsd PSTAR(%rsp), %xmm5
        mulsd CONTACT(%rsp), %xmm5         # pstar*contact
        addsd %xmm5, %xmm4
        movsd \qd+32(%rsp), %xmm5          # pres
        mulsd %xmm1, %xmm5                 # pres*un
        subsd %xmm5, %xmm4
        divsd %xmm3, %xmm4
        movsd %xmm4, US+32(%rsp)           # us4
        .endm

/* ---------------------------------------------------------------
   FCOR fd, ud, bnd, k : F[k] = f[k] + bnd*(us[k]-u[k])
   --------------------------------------------------------------- */
        .macro FCOR fd, ud, bnd, k
        movsd US+8*\k(%rsp), %xmm0
        subsd \ud+8*\k(%rsp), %xmm0
        mulsd \bnd(%rsp), %xmm0
        addsd \fd+8*\k(%rsp), %xmm0
        movsd %xmm0, 8*\k(%rbp)
        .endm

/* ---------------------------------------------------------------
   HLLV k : F[k] = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl)
   --------------------------------------------------------------- */
        .macro HLLV k
        movsd SR(%rsp), %xmm0
        mulsd FL+8*\k(%rsp), %xmm0         # sr*fl
        movsd SL(%rsp), %xmm1
        mulsd FR+8*\k(%rsp), %xmm1         # sl*fr
        subsd %xmm1, %xmm0
        movsd SR(%rsp), %xmm2
        mulsd SL(%rsp), %xmm2              # sr*sl
        movsd UR+8*\k(%rsp), %xmm3
        subsd UL+8*\k(%rsp), %xmm3         # ur-ul
        mulsd %xmm3, %xmm2
        addsd %xmm2, %xmm0
        movsd SR(%rsp), %xmm4
        subsd SL(%rsp), %xmm4              # sr-sl
        divsd %xmm4, %xmm0
        movsd %xmm0, 8*\k(%rbp)
        .endm

/* ---------------------------------------------------------------
   COPY src, k : F[k] = src[k]
   --------------------------------------------------------------- */
        .macro COPY src, k
        movsd \src+8*\k(%rsp), %xmm0
        movsd %xmm0, 8*\k(%rbp)
        .endm

/* ---------------------------------------------------------------
   VISCV k : F[k] = F[k] + nu*(ua[k]-ub[k])
   --------------------------------------------------------------- */
        .macro VISCV k
        movsd UA+8*\k(%rsp), %xmm0
        subsd UB+8*\k(%rsp), %xmm0
        mulsd NU(%rsp), %xmm0
        addsd 8*\k(%rbp), %xmm0
        movsd %xmm0, 8*\k(%rbp)
        .endm

/* =============================================================== */
        .text
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15
        sub $FRAME, %rsp

        mov %rdi, %r13                     # n
        mov %rsi, %r14                     # q
        mov %rdx, %r15                     # shock
        mov %rcx, HYB(%rsp)                # hybrid
        mov %r8, FLUXP(%rsp)               # flux
        movsd %xmm0, TINY(%rsp)
        movsd %xmm1, SDENS(%rsp)
        movsd %xmm2, SPRES(%rsp)
        movsd %xmm3, CVISC(%rsp)
        xorpd %xmm15, %xmm15               # constant zero (never written again)

        xor %eax, %eax
        xor %edx, %edx
        ucomisd %xmm15, %xmm3              # cvisc != 0.0 ?
        setne %al
        setp %dl
        or %edx, %eax
        mov %rax, VISC(%rsp)

        movsd .LC13(%rip), %xmm0           # 13.0/12 (correctly rounded)
        divsd .LC12(%rip), %xmm0
        movsd %xmm0, C1312(%rsp)

        mov $-1, %r12                      # c = -1
.Lloop:
        cmp %r13, %r12
        jg .Ldone
        lea 3(%r12), %rax
        imul $56, %rax, %rax
        lea (%r14,%rax), %rbx              # rbx = &Q(c, 0)

/* ---------------- flattening(q, c) ---------------- */
        movsd 88(%rbx), %xmm0              # P(c+1)
        subsd -24(%rbx), %xmm0             # dp = P(c+1)-P(c-1)
        comisd %xmm0, %xmm15               # 0 > dp ?
        jbe .Lfl_a
        mulsd .LCM1(%rip), %xmm0           # dp = -dp
.Lfl_a:
        movsd 144(%rbx), %xmm1             # P(c+2)
        subsd -80(%rbx), %xmm1             # dp2 = P(c+2)-P(c-2)
        comisd %xmm1, %xmm15
        jbe .Lfl_b
        mulsd .LCM1(%rip), %xmm1
.Lfl_b:
        maxsd .LCTM99(%rip), %xmm1         # dp2 > 1e-99 ? dp2 : 1e-99
        movapd %xmm0, %xmm2
        divsd %xmm1, %xmm2                 # b
        movsd 40(%rbx), %xmm3              # gamc
        mulsd 32(%rbx), %xmm3              # gamc*pres
        movapd %xmm0, %xmm4
        divsd %xmm3, %xmm4                 # z
        movsd .LC085(%rip), %xmm5
        subsd %xmm2, %xmm5                 # 0.85 - b
        divsd .LC01(%rip), %xmm5           # / 0.10
        minsd .LC1(%rip), %xmm5            # a < 1 ? a : 1
        maxsd %xmm15, %xmm5                # a > 0 ? a : 0
        movsd .LC1(%rip), %xmm6            # f = 1.0
        movsd 8(%rbx), %xmm7               # VELX(c)
        comisd 64(%rbx), %xmm7             # VELX(c) > VELX(c+1) ?
        jbe .Lfl_nofz
        movsd .LC075(%rip), %xmm8
        subsd %xmm4, %xmm8                 # 0.75 - z
        divsd .LC050(%rip), %xmm8          # / 0.50
        minsd .LC1(%rip), %xmm8            # fz
        movapd %xmm5, %xmm6
        maxsd %xmm8, %xmm6                 # f = a > fz ? a : fz
.Lfl_nofz:
        minsd .LC1(%rip), %xmm6            # f < 1 ? f : 1
        movsd %xmm6, FLAT(%rsp)
        movsd .LC1(%rip), %xmm7
        subsd %xmm6, %xmm7                 # 1 - f
        movsd %xmm7, ONEMF(%rsp)

/* ---------------- reconstruct(q, c, f) for v = 0..6 ---------------- */
        mov %rbx, %r10                     # r10 = &Q(c, v)
        xor %r11, %r11                     # r11 = v
.Lrec_v:
        /* cp1 = (2 s0 - 7 s1 + 11 s2)/6 */
        movsd -112(%r10), %xmm0
        mulsd .LC2(%rip), %xmm0
        movsd -56(%r10), %xmm1
        mulsd .LC7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd (%r10), %xmm1
        mulsd .LC11(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd .LC6(%rip), %xmm0
        movsd %xmm0, CP1(%rsp)
        /* cp2 = (5 s2 - s1 + 2 s3)/6 */
        movsd (%r10), %xmm0
        mulsd .LC5(%rip), %xmm0
        subsd -56(%r10), %xmm0
        movsd 56(%r10), %xmm1
        mulsd .LC2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd .LC6(%rip), %xmm0
        movsd %xmm0, CP2(%rsp)
        /* cp3 = (2 s2 + 5 s3 - s4)/6 */
        movsd (%r10), %xmm0
        mulsd .LC2(%rip), %xmm0
        movsd 56(%r10), %xmm1
        mulsd .LC5(%rip), %xmm1
        addsd %xmm1, %xmm0
        subsd 112(%r10), %xmm0
        divsd .LC6(%rip), %xmm0
        movsd %xmm0, CP3(%rsp)
        /* cm1 = (5 s1 - s0 + 2 s2)/6 */
        movsd -56(%r10), %xmm0
        mulsd .LC5(%rip), %xmm0
        subsd -112(%r10), %xmm0
        movsd (%r10), %xmm1
        mulsd .LC2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd .LC6(%rip), %xmm0
        movsd %xmm0, CM1(%rsp)
        /* cm2 = (2 s1 + 5 s2 - s3)/6 */
        movsd -56(%r10), %xmm0
        mulsd .LC2(%rip), %xmm0
        movsd (%r10), %xmm1
        mulsd .LC5(%rip), %xmm1
        addsd %xmm1, %xmm0
        subsd 56(%r10), %xmm0
        divsd .LC6(%rip), %xmm0
        movsd %xmm0, CM2(%rsp)
        /* cm3 = (11 s2 - 7 s3 + 2 s4)/6 */
        movsd (%r10), %xmm0
        mulsd .LC11(%rip), %xmm0
        movsd 56(%r10), %xmm1
        mulsd .LC7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd 112(%r10), %xmm1
        mulsd .LC2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd .LC6(%rip), %xmm0
        movsd %xmm0, CM3(%rsp)

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        movsd -112(%r10), %xmm0
        movsd -56(%r10), %xmm1
        mulsd .LC2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd (%r10), %xmm0
        mulsd %xmm0, %xmm0
        mulsd C1312(%rsp), %xmm0
        movsd -112(%r10), %xmm1
        movsd -56(%r10), %xmm2
        mulsd .LC4(%rip), %xmm2
        subsd %xmm2, %xmm1
        movsd (%r10), %xmm2
        mulsd .LC3(%rip), %xmm2
        addsd %xmm2, %xmm1
        mulsd %xmm1, %xmm1
        mulsd .LC025(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, B1(%rsp)
        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        movsd -56(%r10), %xmm0
        movsd (%r10), %xmm1
        mulsd .LC2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd 56(%r10), %xmm0
        mulsd %xmm0, %xmm0
        mulsd C1312(%rsp), %xmm0
        movsd -56(%r10), %xmm1
        subsd 56(%r10), %xmm1
        mulsd %xmm1, %xmm1
        mulsd .LC025(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, B2(%rsp)
        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        movsd (%r10), %xmm0
        movsd 56(%r10), %xmm1
        mulsd .LC2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd 112(%r10), %xmm0
        mulsd %xmm0, %xmm0
        mulsd C1312(%rsp), %xmm0
        movsd (%r10), %xmm1
        mulsd .LC3(%rip), %xmm1
        movsd 56(%r10), %xmm2
        mulsd .LC4(%rip), %xmm2
        subsd %xmm2, %xmm1
        addsd 112(%r10), %xmm1
        mulsd %xmm1, %xmm1
        mulsd .LC025(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, B3(%rsp)

        /* tau = |b1 - b3| */
        movsd B1(%rsp), %xmm0
        subsd B3(%rsp), %xmm0
        comisd %xmm0, %xmm15               # 0 > tau ?
        jbe .Ltau_pos
        mulsd .LCM1(%rip), %xmm0
.Ltau_pos:
        movsd %xmm0, TAU(%rsp)
        /* b_k = 1 + tau/(b_k + 1e-36) */
        movsd B1(%rsp), %xmm1
        addsd .LC1E36(%rip), %xmm1
        movsd TAU(%rsp), %xmm2
        divsd %xmm1, %xmm2
        addsd .LC1(%rip), %xmm2
        movsd %xmm2, B1(%rsp)
        movsd B2(%rsp), %xmm1
        addsd .LC1E36(%rip), %xmm1
        movsd TAU(%rsp), %xmm2
        divsd %xmm1, %xmm2
        addsd .LC1(%rip), %xmm2
        movsd %xmm2, B2(%rsp)
        movsd B3(%rsp), %xmm1
        addsd .LC1E36(%rip), %xmm1
        movsd TAU(%rsp), %xmm2
        divsd %xmm1, %xmm2
        addsd .LC1(%rip), %xmm2
        movsd %xmm2, B3(%rsp)

        /* up = (w1/sum)cp1 + (w2/sum)cp2 + (w3/sum)cp3, w = (0.1,0.6,0.3)*b */
        movsd B1(%rsp), %xmm0
        mulsd .LC01(%rip), %xmm0
        movsd B2(%rsp), %xmm1
        mulsd .LC06(%rip), %xmm1
        movsd B3(%rsp), %xmm2
        mulsd .LC03(%rip), %xmm2
        movapd %xmm0, %xmm3
        addsd %xmm1, %xmm3
        addsd %xmm2, %xmm3                 # sum
        movapd %xmm0, %xmm4
        divsd %xmm3, %xmm4
        mulsd CP1(%rsp), %xmm4
        movapd %xmm1, %xmm5
        divsd %xmm3, %xmm5
        mulsd CP2(%rsp), %xmm5
        addsd %xmm5, %xmm4
        movapd %xmm2, %xmm5
        divsd %xmm3, %xmm5
        mulsd CP3(%rsp), %xmm5
        addsd %xmm5, %xmm4                 # up (raw) in xmm4

        /* um = (w1/sum)cm1 + (w2/sum)cm2 + (w3/sum)cm3, w = (0.3,0.6,0.1)*b */
        movsd B1(%rsp), %xmm0
        mulsd .LC03(%rip), %xmm0
        movsd B2(%rsp), %xmm1
        mulsd .LC06(%rip), %xmm1
        movsd B3(%rsp), %xmm2
        mulsd .LC01(%rip), %xmm2
        movapd %xmm0, %xmm3
        addsd %xmm1, %xmm3
        addsd %xmm2, %xmm3                 # sum
        movapd %xmm0, %xmm5
        divsd %xmm3, %xmm5
        mulsd CM1(%rsp), %xmm5
        movapd %xmm1, %xmm6
        divsd %xmm3, %xmm6
        mulsd CM2(%rsp), %xmm6
        addsd %xmm6, %xmm5
        movapd %xmm2, %xmm6
        divsd %xmm3, %xmm6
        mulsd CM3(%rsp), %xmm6
        addsd %xmm6, %xmm5                 # um (raw) in xmm5

        /* um = f*um + (1-f)*s2 ; up = f*up + (1-f)*s2 */
        mulsd FLAT(%rsp), %xmm5
        movsd (%r10), %xmm6
        mulsd ONEMF(%rsp), %xmm6
        addsd %xmm6, %xmm5
        mulsd FLAT(%rsp), %xmm4
        movsd (%r10), %xmm6
        mulsd ONEMF(%rsp), %xmm6
        addsd %xmm6, %xmm4

        /* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
        movapd %xmm4, %xmm0
        subsd (%r10), %xmm0                # up - s2
        movsd (%r10), %xmm1
        subsd %xmm5, %xmm1                 # s2 - um
        mulsd %xmm1, %xmm0
        comisd %xmm0, %xmm15               # 0 >= product (ordered) ?
        jae .Lrst
        movsd %xmm5, QM(%rsp,%r11,8)
        movsd %xmm4, QP(%rsp,%r11,8)
        jmp .Lrec_next
.Lrst:
        movsd (%r10), %xmm0
        movsd %xmm0, QM(%rsp,%r11,8)
        movsd %xmm0, QP(%rsp,%r11,8)
.Lrec_next:
        add $8, %r10
        inc %r11
        cmp $7, %r11
        jl .Lrec_v

        /* clamps: qm/qp dens and pres */
        movsd SDENS(%rsp), %xmm0
        maxsd QM(%rsp), %xmm0
        movsd %xmm0, QM(%rsp)
        movsd SPRES(%rsp), %xmm0
        maxsd QM+32(%rsp), %xmm0
        movsd %xmm0, QM+32(%rsp)
        movsd SDENS(%rsp), %xmm0
        maxsd QP(%rsp), %xmm0
        movsd %xmm0, QP(%rsp)
        movsd SPRES(%rsp), %xmm0
        maxsd QP+32(%rsp), %xmm0
        movsd %xmm0, QP+32(%rsp)

/* ---------------- riemann + viscosity for c >= 0 ---------------- */
        test %r12, %r12
        js .Lskip_fl

        movq $0, HLL(%rsp)
        cmpq $0, HYB(%rsp)
        je .Lhll_set
        mov (%r15,%r12,8), %rax            # shock[c]
        test %rax, %rax
        jnz .Lhll_one
        mov 8(%r15,%r12,8), %rax           # shock[c+1]
        test %rax, %rax
        jz .Lhll_set
.Lhll_one:
        movq $1, HLL(%rsp)
.Lhll_set:
        mov FLUXP(%rsp), %rbp
        lea (%r12,%r12,4), %rax            # 5*c
        lea (%rbp,%rax,8), %rbp            # rbp = flux + 5*c

        /* m = min(L.dens, R.dens, L.pres, R.pres) */
        movsd PREVP(%rsp), %xmm0
        minsd QM(%rsp), %xmm0
        minsd PREVP+32(%rsp), %xmm0
        minsd QM+32(%rsp), %xmm0
        movsd %xmm0, MM(%rsp)
        movsd TINY(%rsp), %xmm1
        comisd %xmm0, %xmm1                # tiny > m ?
        ja .Lzero_flux

        /* al = sqrt(gamc*pres/dens) for L and R */
        movsd PREVP+40(%rsp), %xmm0
        mulsd PREVP+32(%rsp), %xmm0
        divsd PREVP(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, AL(%rsp)
        movsd QM+40(%rsp), %xmm0
        mulsd QM+32(%rsp), %xmm0
        divsd QM(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, AR(%rsp)

        /* sl = min(Lv-al, Rv-ar) */
        movsd PREVP+8(%rsp), %xmm0
        subsd AL(%rsp), %xmm0
        movsd QM+8(%rsp), %xmm1
        subsd AR(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, SL(%rsp)
        /* sr = max(Lv+al, Rv+ar) */
        movsd PREVP+8(%rsp), %xmm0
        addsd AL(%rsp), %xmm0
        movsd QM+8(%rsp), %xmm1
        addsd AR(%rsp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, SR(%rsp)

        CONS %rsp, PREVP, UL
        CONS %rsp, QM, UR
        PHYS PREVP, UL, FL
        PHYS QM, UR, FR

        cmpq $0, HLL(%rsp)
        je .Lnonhll
        /* HLL branch */
        movsd SL(%rsp), %xmm0
        comisd %xmm15, %xmm0               # sl > 0 ?
        ja .Lcopy_fl
        movsd SR(%rsp), %xmm0
        comisd %xmm0, %xmm15               # sr < 0 ?
        ja .Lcopy_fr
        HLLV 0
        HLLV 1
        HLLV 2
        HLLV 3
        HLLV 4
        jmp .Lriem_done

.Lnonhll:
        movsd SL(%rsp), %xmm0
        comisd %xmm15, %xmm0               # sl >= 0 ?
        jae .Lcopy_fl
        movsd SR(%rsp), %xmm0
        comisd %xmm0, %xmm15               # sr < 0 ?
        ja .Lcopy_fr

        /* lm = Ld*(sl-Lv), rm = Rd*(sr-Rv) */
        movsd SL(%rsp), %xmm0
        subsd PREVP+8(%rsp), %xmm0
        mulsd PREVP(%rsp), %xmm0
        movsd %xmm0, LM(%rsp)
        movsd SR(%rsp), %xmm1
        subsd QM+8(%rsp), %xmm1
        mulsd QM(%rsp), %xmm1
        movsd %xmm1, RM(%rsp)
        /* contact = (rm*Rv - lm*Lv + Lp - Rp)/(rm - lm) */
        movsd RM(%rsp), %xmm2
        mulsd QM+8(%rsp), %xmm2
        movsd LM(%rsp), %xmm3
        mulsd PREVP+8(%rsp), %xmm3
        subsd %xmm3, %xmm2
        addsd PREVP+32(%rsp), %xmm2
        subsd QM+32(%rsp), %xmm2
        movsd RM(%rsp), %xmm4
        subsd LM(%rsp), %xmm4
        divsd %xmm4, %xmm2
        movsd %xmm2, CONTACT(%rsp)
        /* pstar = lm*(contact - Lv) + Lp */
        movsd CONTACT(%rsp), %xmm5
        subsd PREVP+8(%rsp), %xmm5
        mulsd LM(%rsp), %xmm5
        addsd PREVP+32(%rsp), %xmm5
        movsd %xmm5, PSTAR(%rsp)

        comisd %xmm15, %xmm2               # contact >= 0 ?
        jae .Lstar_L
.Lstar_R:
        STAR QM, UR, SR
        FCOR FR, UR, SR, 0
        FCOR FR, UR, SR, 1
        FCOR FR, UR, SR, 2
        FCOR FR, UR, SR, 3
        FCOR FR, UR, SR, 4
        jmp .Lriem_done
.Lstar_L:
        STAR PREVP, UL, SL
        FCOR FL, UL, SL, 0
        FCOR FL, UL, SL, 1
        FCOR FL, UL, SL, 2
        FCOR FL, UL, SL, 3
        FCOR FL, UL, SL, 4
        jmp .Lriem_done

.Lcopy_fl:
        COPY FL, 0
        COPY FL, 1
        COPY FL, 2
        COPY FL, 3
        COPY FL, 4
        jmp .Lriem_done
.Lcopy_fr:
        COPY FR, 0
        COPY FR, 1
        COPY FR, 2
        COPY FR, 3
        COPY FR, 4
        jmp .Lriem_done

.Lzero_flux:
        movq $0, 0(%rbp)
        movq $0, 8(%rbp)
        movq $0, 16(%rbp)
        movq $0, 24(%rbp)
        movq $0, 32(%rbp)

.Lriem_done:
        cmpq $0, VISC(%rsp)
        je .Lskip_fl
        /* nu = cvisc * max(a.vx - b.vx, 0), a = cell c-1, b = cell c */
        movsd -48(%rbx), %xmm0
        subsd 8(%rbx), %xmm0
        maxsd %xmm15, %xmm0
        mulsd CVISC(%rsp), %xmm0
        movsd %xmm0, NU(%rsp)
        CONS %rbx, -56, UA
        CONS %rbx, 0, UB
        VISCV 0
        VISCV 1
        VISCV 2
        VISCV 3
        VISCV 4

.Lskip_fl:
        /* prevp = qp */
        mov QP+0(%rsp), %rax
        mov %rax, PREVP+0(%rsp)
        mov QP+8(%rsp), %rax
        mov %rax, PREVP+8(%rsp)
        mov QP+16(%rsp), %rax
        mov %rax, PREVP+16(%rsp)
        mov QP+24(%rsp), %rax
        mov %rax, PREVP+24(%rsp)
        mov QP+32(%rsp), %rax
        mov %rax, PREVP+32(%rsp)
        mov QP+40(%rsp), %rax
        mov %rax, PREVP+40(%rsp)
        mov QP+48(%rsp), %rax
        mov %rax, PREVP+48(%rsp)

        inc %r12
        jmp .Lloop

.Ldone:
        add $FRAME, %rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret
        .size ni_faceflux, .-ni_faceflux

/* --------------------------------------------------------------- */
        .section .rodata
        .p2align 3
.LC0:      .double 0.0
.LC1:      .double 1.0
.LCM1:     .double -1.0
.LC2:      .double 2.0
.LC3:      .double 3.0
.LC4:      .double 4.0
.LC5:      .double 5.0
.LC6:      .double 6.0
.LC7:      .double 7.0
.LC11:     .double 11.0
.LC12:     .double 12.0
.LC13:     .double 13.0
.LC025:    .double 0.25
.LC050:    .double 0.50
.LC01:     .double 0.1
.LC06:     .double 0.6
.LC03:     .double 0.3
.LC085:    .double 0.85
.LC075:    .double 0.75
.LC1E36:   .double 1e-36
.LCTM99:   .double 1e-99

        .section .note.GNU-stack,"",@progbits

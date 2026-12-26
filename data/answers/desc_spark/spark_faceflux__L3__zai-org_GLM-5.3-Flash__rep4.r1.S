# -----------------------------------------------------------------------------
# spark_faceflux  --  PPM flattening + WENO reconstruction + Riemann solver
#                     + tensor viscosity, for a 1D slice of an Euler solver.
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.  SSE2 only.
#
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)
# -----------------------------------------------------------------------------
        .section .rodata
        .align 16
.Labsmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 16
.Lninf:         .quad 0xfff0000000000000, 0xfff0000000000000
        .align 16
.Lone:          .double 1.0, 1.0
        .align 16
.Ltwo:          .double 2.0, 2.0
        .align 16
.Lthree:        .double 3.0, 3.0
        .align 16
.Lfour:         .double 4.0, 4.0
        .align 16
.Lfive:         .double 5.0, 5.0
        .align 16
.Lsix:          .double 6.0, 6.0
        .align 16
.Lseven:        .double 7.0, 7.0
        .align 16
.Leleven:       .double 11.0, 11.0
        .align 16
.Lquarter:      .double 0.25, 0.25
        .align 16
.Leps:          .double 1e-36, 1e-36
        .align 16
.Lw1:           .double 0.1, 0.1
        .align 16
.Lw2:           .double 0.6, 0.6
        .align 16
.Lw3:           .double 0.3, 0.3
        .align 16
.Lhalf:         .double 0.5, 0.5
        .align 16
.L085:          .double 0.85, 0.85
        .align 8
.L075:          .double 0.75
        .align 8
.L1em99:        .double 1e-99
        .align 8
.Lc13:          .double 13.0
        .align 8
.Lc12:          .double 12.0

        .text
        .globl spark_faceflux
        .type  spark_faceflux, @function
spark_faceflux:
        push   %rbx
        push   %r12
        push   %r13
        push   %r14
        push   %r15
        sub    $448, %rsp
        # args: rdi=n rsi=q rdx=shock rcx=hybrid r8=flux
        #       xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
        mov    %r8,  %rbx               # flux
        mov    %rsi, %r12               # q
        mov    %rdx, %r13               # shock
        mov    %rcx, %r14               # hybrid
        movapd %xmm1, %xmm14            # smalldens (persists)
        movapd %xmm2, %xmm15            # smallpres (persists)
        movsd  %xmm0, 400(%rsp)         # tiny
        movsd  %xmm3, 408(%rsp)         # cvisc
        # 13/12 as a double pair (aligned slot 368..383)
        movsd  .Lc13(%rip), %xmm0
        movsd  .Lc12(%rip), %xmm1
        divsd  %xmm1, %xmm0
        movsd  %xmm0, 368(%rsp)
        movhpd %xmm0, 376(%rsp)
        # (0.85 - 0.75) computed at runtime like the reference expression
        movsd  .L085(%rip), %xmm0
        movsd  .L075(%rip), %xmm1
        subsd  %xmm1, %xmm0
        movsd  %xmm0, 432(%rsp)

        # stack:  LF 0..63  RF 64..127  P 128..191
        #         UL 192..231 cL 232  FL 240..279
        #         UR 280..319 cR 320  FR 328..367
        #         c13/12 368..383  SL 384 SR 392 tiny 400 cvisc 408
        #         qs 416 ps 424 (0.85-0.75) 432

        mov    $-1, %r15                # c = -1 .. n
.Lcell:
        # ================= step 1: flattening coefficient of cell c ========
        mov    %r15, %rax
        shl    $3, %rax
        sub    %r15, %rax
        shl    $3, %rax                 # 56*c
        lea    224(%r12,%rax,1), %rdx   # base of cell c in q
        lea    -56(%rdx), %rsi          # base of cell c-1 (j = c-1 first)
        mov    $3, %rcx
        movsd  .Lone(%rip), %xmm13      # coef = 1.0
.Lj:
        # d = |p[j+1] - p[j-1]|
        movsd  88(%rsi), %xmm0
        subsd  -24(%rsi), %xmm0
        andpd  .Labsmask(%rip), %xmm0
        # den = max(|p[j+2] - p[j-2]|, 1e-99)
        movsd  144(%rsi), %xmm2
        subsd  -80(%rsi), %xmm2
        andpd  .Labsmask(%rip), %xmm2
        maxsd  .L1em99(%rip), %xmm2
        movsd  %xmm0, %xmm4
        divsd  %xmm2, %xmm4             # beta
        # z = d / (gamma_j * p_j)
        movsd  40(%rsi), %xmm2
        mulsd  32(%rsi), %xmm2
        movsd  %xmm0, %xmm5
        divsd  %xmm2, %xmm5
        # apply only when u[j+1] < u[j-1]
        movsd  64(%rsi), %xmm2
        comisd -48(%rsi), %xmm2
        jae    .Lkeep
        movsd  .L085(%rip), %xmm6
        subsd  %xmm4, %xmm6             # 0.85 - beta
        divsd  432(%rsp), %xmm6         # /(0.85-0.75)
        xorpd  %xmm7, %xmm7
        maxsd  %xmm7, %xmm6             # clamp to 0..
        minsd  .Lone(%rip), %xmm6       # ..1
        movsd  .L075(%rip), %xmm8
        subsd  %xmm5, %xmm8             # 0.75 - z
        divsd  .Lhalf(%rip), %xmm8      # /(0.75-0.25)
        minsd  .Lone(%rip), %xmm8       # capped at 1
        maxsd  %xmm8, %xmm6
        minsd  %xmm6, %xmm13
.Lkeep:
        add    $56, %rsi
        dec    %rcx
        jnz    .Lj
        movsd  %xmm13, %xmm11
        unpcklpd %xmm11, %xmm11         # broadcast coefficient

        # ================= step 2: WENO reconstruction =====================
        # 4 pairs of variables (2 doubles / xmm) per cell; r11 = cells c-2..
        lea    -112(%rdx), %r11
        xor    %ecx, %ecx               # byte offset of the variable pair
.Lpair:
        movupd (%r11,%rcx,1), %xmm0     # s0
        movupd 56(%r11,%rcx,1), %xmm1   # s1
        movupd 112(%r11,%rcx,1), %xmm2  # s2
        movupd 168(%r11,%rcx,1), %xmm3  # s3
        movupd 224(%r11,%rcx,1), %xmm4  # s4
        # b1 -> xmm5
        movapd %xmm1, %xmm6
        mulpd  .Ltwo(%rip), %xmm6
        movapd %xmm0, %xmm8
        subpd  %xmm6, %xmm8
        addpd  %xmm2, %xmm8             # s0-2s1+s2
        movapd %xmm1, %xmm9
        mulpd  .Lfour(%rip), %xmm9
        movapd %xmm0, %xmm10
        subpd  %xmm9, %xmm10            # s0-4s1
        movapd %xmm2, %xmm9
        mulpd  .Lthree(%rip), %xmm9
        addpd  %xmm9, %xmm10            # s0-4s1+3s2
        mulpd  %xmm8, %xmm8
        mulpd  %xmm10, %xmm10
        mulpd  368(%rsp), %xmm8         # *13/12
        mulpd  .Lquarter(%rip), %xmm10  # *1/4
        addpd  %xmm10, %xmm8
        movapd %xmm8, %xmm5
        # b2 -> xmm6
        movapd %xmm2, %xmm8
        mulpd  .Ltwo(%rip), %xmm8
        movapd %xmm1, %xmm9
        subpd  %xmm8, %xmm9
        addpd  %xmm3, %xmm9             # s1-2s2+s3
        movapd %xmm1, %xmm10
        subpd  %xmm3, %xmm10            # s1-s3
        mulpd  %xmm9, %xmm9
        mulpd  %xmm10, %xmm10
        mulpd  368(%rsp), %xmm9
        mulpd  .Lquarter(%rip), %xmm10
        addpd  %xmm10, %xmm9
        movapd %xmm9, %xmm6
        # b3 -> xmm7
        movapd %xmm3, %xmm8
        mulpd  .Ltwo(%rip), %xmm8
        movapd %xmm2, %xmm9
        subpd  %xmm8, %xmm9
        addpd  %xmm4, %xmm9             # s2-2s3+s4
        movapd %xmm2, %xmm10
        mulpd  .Lthree(%rip), %xmm10
        movapd %xmm3, %xmm8
        mulpd  .Lfour(%rip), %xmm8
        subpd  %xmm8, %xmm10
        addpd  %xmm4, %xmm10            # 3s2-4s3+s4
        mulpd  %xmm9, %xmm9
        mulpd  %xmm10, %xmm10
        mulpd  368(%rsp), %xmm9
        mulpd  .Lquarter(%rip), %xmm10
        addpd  %xmm10, %xmm9
        movapd %xmm9, %xmm7
        # tau = |b1-b3| -> xmm8 ; copies in xm9,xm10
        movapd %xmm5, %xmm8
        subpd  %xmm7, %xmm8
        andpd  .Labsmask(%rip), %xmm8
        movapd %xmm8, %xmm9
        movapd %xmm8, %xmm10
        # ck = 1 + tau/(bk+eps):  c1->xmm9 c2->xmm10 c3->xmm8
        movapd %xmm5, %xmm13
        addpd  .Leps(%rip), %xmm13
        divpd  %xmm13, %xmm9
        addpd  .Lone(%rip), %xmm9
        movapd %xmm6, %xmm13
        addpd  .Leps(%rip), %xmm13
        divpd  %xmm13, %xmm10
        addpd  .Lone(%rip), %xmm10
        movapd %xmm7, %xmm13
        addpd  .Leps(%rip), %xmm13
        divpd  %xmm13, %xmm8
        addpd  .Lone(%rip), %xmm8
        # right weights 0.1c1, 0.6c2, 0.3c3
        mulpd  .Lw1(%rip), %xmm9
        mulpd  .Lw2(%rip), %xmm10
        mulpd  .Lw3(%rip), %xmm8
        # R numerator -> xmm12
        movapd %xmm0, %xmm12
        mulpd  .Ltwo(%rip), %xmm12      # 2s0
        movapd %xmm2, %xmm13
        mulpd  .Leleven(%rip), %xmm13   # 11s2
        addpd  %xmm13, %xmm12
        movapd %xmm1, %xmm13
        mulpd  .Lseven(%rip), %xmm13    # 7s1
        subpd  %xmm13, %xmm12           # 2s0-7s1+11s2
        mulpd  %xmm9, %xmm12
        movapd %xmm2, %xmm13
        mulpd  .Lfive(%rip), %xmm13     # 5s2
        movapd %xmm3, %xmm7
        mulpd  .Ltwo(%rip), %xmm7       # 2s3
        addpd  %xmm7, %xmm13
        subpd  %xmm1, %xmm13            # -s1+5s2+2s3
        mulpd  %xmm10, %xmm13
        addpd  %xmm13, %xmm12
        movapd %xmm2, %xmm13
        mulpd  .Ltwo(%rip), %xmm13      # 2s2
        movapd %xmm3, %xmm7
        mulpd  .Lfive(%rip), %xmm7      # 5s3
        addpd  %xmm7, %xmm13
        subpd  %xmm4, %xmm13            # 2s2+5s3-s4
        mulpd  %xmm8, %xmm13
        addpd  %xmm13, %xmm12
        # 6*(w1+w2+w3) -> xmm5 ; R -> xmm12
        movapd %xmm9, %xmm5
        addpd  %xmm10, %xmm5
        addpd  %xmm8, %xmm5
        mulpd  .Lsix(%rip), %xmm5
        divpd  %xmm5, %xmm12
        # left weights 0.3c1, 0.6c2, 0.1c3
        mulpd  .Lthree(%rip), %xmm9     # a1l = 3*a1r
        divpd  .Lthree(%rip), %xmm8     # a3l = a3r/3
        # L numerator -> xmm0 (t1L first, consumes s0)
        movapd %xmm2, %xmm13
        mulpd  .Ltwo(%rip), %xmm13      # 2s2
        movapd %xmm1, %xmm7
        mulpd  .Lfive(%rip), %xmm7      # 5s1
        addpd  %xmm7, %xmm13
        subpd  %xmm0, %xmm13            # -s0+5s1+2s2
        movapd %xmm13, %xmm0
        mulpd  %xmm9, %xmm0
        movapd %xmm2, %xmm13
        mulpd  .Lfive(%rip), %xmm13     # 5s2
        movapd %xmm1, %xmm7
        mulpd  .Ltwo(%rip), %xmm7       # 2s1
        addpd  %xmm13, %xmm7
        subpd  %xmm3, %xmm7             # 2s1+5s2-s3
        mulpd  %xmm10, %xmm7
        addpd  %xmm7, %xmm0
        movapd %xmm2, %xmm13
        mulpd  .Leleven(%rip), %xmm13   # 11s2
        movapd %xmm3, %xmm7
        mulpd  .Lseven(%rip), %xmm7     # 7s3
        subpd  %xmm7, %xmm13
        movapd %xmm4, %xmm7
        mulpd  .Ltwo(%rip), %xmm7       # 2s4
        addpd  %xmm7, %xmm13            # 11s2-7s3+2s4
        mulpd  %xmm8, %xmm13
        addpd  %xmm13, %xmm0
        divpd  %xmm5, %xmm0             # L
        # mix with flattening coefficient:  v = c*v + (1-c)*s2
        mulpd  %xmm11, %xmm12
        movapd .Lone(%rip), %xmm7
        subpd  %xmm11, %xmm7
        mulpd  %xmm2, %xmm7             # (1-c)*s2
        addpd  %xmm7, %xmm12            # R
        mulpd  %xmm11, %xmm0
        addpd  %xmm7, %xmm0             # L
        # when (R-s2)*(s2-L) is zero or negative, both become s2
        movapd %xmm12, %xmm13
        subpd  %xmm2, %xmm13
        movapd %xmm2, %xmm7
        subpd  %xmm0, %xmm7
        mulpd  %xmm7, %xmm13
        xorpd  %xmm7, %xmm7
        cmppd  $0x02, %xmm7, %xmm13     # mask (product <= 0)
        movapd %xmm13, %xmm7            # mask copy
        movapd %xmm2, %xmm5
        andpd  %xmm13, %xmm5            # s2 & mask
        andnpd %xmm12, %xmm13           # ~mask & R
        orpd   %xmm13, %xmm5
        movapd %xmm5, %xmm12            # R final
        movapd %xmm2, %xmm5
        andpd  %xmm7, %xmm5
        movapd %xmm7, %xmm13
        andnpd %xmm0, %xmm13            # ~mask & L
        orpd   %xmm13, %xmm5
        movapd %xmm5, %xmm0             # L final
        movupd %xmm12, 64(%rsp,%rcx,1)  # RF
        movupd %xmm0, (%rsp,%rcx,1)     # LF
        add    $16, %rcx
        cmp    $64, %rcx
        jb     .Lpair
        # clamp density (var 0) and pressure (var 4) of both face states
        movapd %xmm14, %xmm0
        unpcklpd .Lninf(%rip), %xmm0    # (smalldens, -inf)
        movupd (%rsp), %xmm1
        maxpd  %xmm0, %xmm1
        movupd %xmm1, (%rsp)
        movupd 64(%rsp), %xmm1
        maxpd  %xmm0, %xmm1
        movupd %xmm1, 64(%rsp)
        movapd %xmm15, %xmm0
        unpcklpd .Lninf(%rip), %xmm0    # (smallpres, -inf)
        movupd 32(%rsp), %xmm1
        maxpd  %xmm0, %xmm1
        movupd %xmm1, 32(%rsp)
        movupd 96(%rsp), %xmm1
        maxpd  %xmm0, %xmm1
        movupd %xmm1, 96(%rsp)

        # ================= step 3: Riemann solve at face c ================
        test   %r15, %r15
        js     .Lnext                   # c == -1 : no face
        mov    %r15, %rax
        imul   $40, %r15, %rax
        lea    (%rbx,%rax,1), %r11      # flux destination
        # tiny gate
        movsd  128(%rsp), %xmm0         # rhoL
        movsd  (%rsp), %xmm1            # rhoR
        unpcklpd %xmm1, %xmm0           # (rhoL, rhoR)
        movsd  160(%rsp), %xmm1         # pL
        movsd  32(%rsp), %xmm2          # pR
        unpcklpd %xmm2, %xmm1           # (pL, pR)
        xorpd  %xmm3, %xmm3
        movapd %xmm0, %xmm4
        cmppd  $0x0E, %xmm3, %xmm4      # rho > 0
        cmppd  $0x0E, %xmm3, %xmm1      # p > 0 (in place)
        movapd %xmm1, %xmm5
        movsd  400(%rsp), %xmm6
        unpcklpd %xmm6, %xmm6           # (tiny, tiny)
        movapd %xmm5, %xmm3             # (pL, pR) again
        movapd %xmm0, %xmm5             # rho pair again
        cmppd  $0x11, %xmm6, %xmm5      # rho < tiny
        cmppd  $0x11, %xmm6, %xmm3      # p < tiny
        andpd  %xmm4, %xmm5
        andpd  %xmm1, %xmm3             # p>0 & p<tiny
        orpd   %xmm3, %xmm5
        movmskpd %xmm5, %eax
        test   %eax, %eax
        jne    .Lzero
        # ---- left state (cell c-1, right-face value in P) ----
        movsd  128(%rsp), %xmm0         # rhoL
        movsd  136(%rsp), %xmm1         # uL
        movsd  144(%rsp), %xmm2         # vL
        movsd  152(%rsp), %xmm3         # wL
        movsd  160(%rsp), %xmm4         # pL
        movsd  168(%rsp), %xmm5         # gammaL
        movsd  176(%rsp), %xmm6         # eL
        mulsd  %xmm4, %xmm5
        divsd  %xmm0, %xmm5
        sqrtsd %xmm5, %xmm5             # cL
        movsd  %xmm5, 232(%rsp)
        movsd  %xmm1, %xmm7
        mulsd  %xmm1, %xmm7
        movsd  %xmm2, %xmm8
        mulsd  %xmm2, %xmm8
        addsd  %xmm8, %xmm7
        movsd  %xmm3, %xmm8
        mulsd  %xmm3, %xmm8
        addsd  %xmm8, %xmm7
        movsd  %xmm0, %xmm9
        mulsd  .Lhalf(%rip), %xmm9
        mulsd  %xmm7, %xmm9
        addsd  %xmm6, %xmm9             # EL
        movsd  %xmm9, 224(%rsp)         # UL4
        movsd  %xmm0, 192(%rsp)         # UL0
        movsd  %xmm0, %xmm10
        mulsd  %xmm1, %xmm10
        movsd  %xmm10, 200(%rsp)        # UL1
        movsd  %xmm0, %xmm11
        mulsd  %xmm2, %xmm11
        movsd  %xmm11, 208(%rsp)        # UL2
        movsd  %xmm0, %xmm12
        mulsd  %xmm3, %xmm12
        movsd  %xmm12, 216(%rsp)        # UL3
        movsd  %xmm10, 240(%rsp)        # FL0
        movsd  %xmm10, %xmm13
        mulsd  %xmm1, %xmm13
        addsd  %xmm4, %xmm13
        movsd  %xmm13, 248(%rsp)        # FL1
        mulsd  %xmm1, %xmm11
        movsd  %xmm11, 256(%rsp)        # FL2
        mulsd  %xmm1, %xmm12
        movsd  %xmm12, 264(%rsp)        # FL3
        addsd  %xmm4, %xmm9
        mulsd  %xmm1, %xmm9
        movsd  %xmm9, 272(%rsp)         # FL4
        # ---- right state (cell c, left-face value in LF) ----
        movsd  (%rsp), %xmm0            # rhoR
        movsd  8(%rsp), %xmm1           # uR
        movsd  16(%rsp), %xmm2          # vR
        movsd  24(%rsp), %xmm3          # wR
        movsd  32(%rsp), %xmm4          # pR
        movsd  40(%rsp), %xmm5          # gammaR
        movsd  48(%rsp), %xmm6          # eR
        mulsd  %xmm4, %xmm5
        divsd  %xmm0, %xmm5
        sqrtsd %xmm5, %xmm5             # cR
        movsd  %xmm5, 320(%rsp)
        movsd  %xmm1, %xmm7
        mulsd  %xmm1, %xmm7
        movsd  %xmm2, %xmm8
        mulsd  %xmm2, %xmm8
        addsd  %xmm8, %xmm7
        movsd  %xmm3, %xmm8
        mulsd  %xmm3, %xmm8
        addsd  %xmm8, %xmm7
        movsd  %xmm0, %xmm9
        mulsd  .Lhalf(%rip), %xmm9
        mulsd  %xmm7, %xmm9
        addsd  %xmm6, %xmm9             # ER
        movsd  %xmm9, 312(%rsp)         # UR4
        movsd  %xmm0, 280(%rsp)         # UR0
        movsd  %xmm0, %xmm10
        mulsd  %xmm1, %xmm10
        movsd  %xmm10, 288(%rsp)        # UR1
        movsd  %xmm0, %xmm11
        mulsd  %xmm2, %xmm11
        movsd  %xmm11, 296(%rsp)        # UR2
        movsd  %xmm0, %xmm12
        mulsd  %xmm3, %xmm12
        movsd  %xmm12, 304(%rsp)        # UR3
        movsd  %xmm10, 328(%rsp)        # FR0
        movsd  %xmm10, %xmm13
        mulsd  %xmm1, %xmm13
        addsd  %xmm4, %xmm13
        movsd  %xmm13, 336(%rsp)        # FR1
        mulsd  %xmm1, %xmm11
        movsd  %xmm11, 344(%rsp)        # FR2
        mulsd  %xmm1, %xmm12
        movsd  %xmm12, 352(%rsp)        # FR3
        addsd  %xmm4, %xmm9
        mulsd  %xmm1, %xmm9
        movsd  %xmm9, 360(%rsp)         # FR4
        # ---- Davis wave speeds ----
        movsd  232(%rsp), %xmm4         # cL
        movsd  320(%rsp), %xmm5         # cR
        movsd  136(%rsp), %xmm0         # uL
        movsd  8(%rsp), %xmm1           # uR
        movsd  %xmm0, %xmm2
        subsd  %xmm4, %xmm2             # uL-cL
        movsd  %xmm1, %xmm3
        subsd  %xmm5, %xmm3             # uR-cR
        minsd  %xmm3, %xmm2
        movsd  %xmm2, 384(%rsp)         # SL
        addsd  %xmm4, %xmm0
        addsd  %xmm5, %xmm1
        maxsd  %xmm1, %xmm0
        movsd  %xmm0, 392(%rsp)         # SR
        # ---- choose solver ----
        mov    (%r13,%r15,8), %rax      # shock flag of cell c-1
        or     8(%r13,%r15,8), %rax     # shock flag of cell c
        test   %r14, %r14
        je     .Lexact
        test   %rax, %rax
        jne    .Lhll
.Lexact:
        xorpd  %xmm1, %xmm1
        movsd  384(%rsp), %xmm0
        comisd %xmm1, %xmm0
        jae    .LcopyFL                 # SL >= 0 -> left flux
        # qs = (UR1*(SR-uR) - UL1*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
        movsd  392(%rsp), %xmm3         # SR
        movsd  8(%rsp), %xmm4           # uR
        subsd  %xmm4, %xmm3             # SR-uR
        movsd  384(%rsp), %xmm5         # SL
        movsd  136(%rsp), %xmm6         # uL
        subsd  %xmm6, %xmm5             # SL-uL
        movsd  288(%rsp), %xmm7         # UR1
        mulsd  %xmm3, %xmm7
        movsd  200(%rsp), %xmm8         # UL1
        mulsd  %xmm5, %xmm8
        subsd  %xmm8, %xmm7
        addsd  160(%rsp), %xmm7         # +pL
        subsd  32(%rsp), %xmm7          # -pR
        movsd  280(%rsp), %xmm9         # rhoR
        mulsd  %xmm3, %xmm9
        movsd  192(%rsp), %xmm10        # rhoL
        mulsd  %xmm5, %xmm10
        subsd  %xmm10, %xmm9
        divsd  %xmm9, %xmm7             # qs
        movsd  %xmm7, 416(%rsp)
        # ps = rhoL*(SL-uL)*(qs-uL) + pL
        movsd  192(%rsp), %xmm9
        mulsd  %xmm5, %xmm9
        movsd  %xmm7, %xmm10
        subsd  %xmm6, %xmm10
        mulsd  %xmm10, %xmm9
        addsd  160(%rsp), %xmm9
        movsd  %xmm9, 424(%rsp)         # ps
        xorpd  %xmm0, %xmm0
        comisd %xmm0, %xmm7             # qs >= 0 ?
        jae    .LstarL
        movsd  392(%rsp), %xmm0
        comisd %xmm1, %xmm0             # SR >= 0 ?
        jae    .LstarR
        jmp    .LcopyFR                 # SR < 0 -> right flux
.LstarL:
        movsd  384(%rsp), %xmm0         # SL
        movsd  136(%rsp), %xmm1         # uL
        movsd  416(%rsp), %xmm2         # qs
        movsd  %xmm0, %xmm3
        subsd  %xmm1, %xmm3             # SL-uL
        subsd  %xmm2, %xmm0             # SL-qs
        divsd  %xmm0, %xmm3             # r
        # flux0 = FL0 + SL*(rhoL*r - rhoL)
        movsd  192(%rsp), %xmm4
        mulsd  %xmm3, %xmm4             # rhoL*r
        movsd  240(%rsp), %xmm5
        movsd  %xmm4, %xmm6
        subsd  192(%rsp), %xmm6
        mulsd  384(%rsp), %xmm6
        addsd  %xmm6, %xmm5
        movsd  %xmm5, (%r11)
        # flux1 = FL1 + SL*(rhoL*r*qs - UL1)
        movsd  248(%rsp), %xmm5
        mulsd  416(%rsp), %xmm4
        subsd  200(%rsp), %xmm4
        mulsd  384(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 8(%r11)
        # flux2 = FL2 + SL*(U2L*r - U2L)
        movsd  256(%rsp), %xmm5
        movsd  208(%rsp), %xmm4
        mulsd  %xmm3, %xmm4
        subsd  208(%rsp), %xmm4
        mulsd  384(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 16(%r11)
        # flux3 = FL3 + SL*(U3L*r - U3L)
        movsd  264(%rsp), %xmm5
        movsd  216(%rsp), %xmm4
        mulsd  %xmm3, %xmm4
        subsd  216(%rsp), %xmm4
        mulsd  384(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 24(%r11)
        # flux4 = FL4 + SL*(EL*r + (ps*qs - pL*uL)/(SL-qs) - UL4)
        movsd  272(%rsp), %xmm5
        movsd  224(%rsp), %xmm4
        mulsd  %xmm3, %xmm4
        movsd  424(%rsp), %xmm6
        mulsd  416(%rsp), %xmm6         # ps*qs
        movsd  160(%rsp), %xmm7
        mulsd  136(%rsp), %xmm7         # pL*uL
        subsd  %xmm7, %xmm6
        divsd  %xmm0, %xmm6             # /(SL-qs)
        addsd  %xmm6, %xmm4
        subsd  224(%rsp), %xmm4         # -UL4
        mulsd  384(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 32(%r11)
        jmp    .Lvisc
.LstarR:
        movsd  392(%rsp), %xmm0         # SR
        movsd  8(%rsp), %xmm1           # uR
        movsd  416(%rsp), %xmm2         # qs
        movsd  %xmm0, %xmm3
        subsd  %xmm1, %xmm3             # SR-uR
        subsd  %xmm2, %xmm0             # SR-qs
        divsd  %xmm0, %xmm3             # r
        movsd  280(%rsp), %xmm4
        mulsd  %xmm3, %xmm4             # rhoR*r
        movsd  328(%rsp), %xmm5
        movsd  %xmm4, %xmm6
        subsd  280(%rsp), %xmm6
        mulsd  392(%rsp), %xmm6
        addsd  %xmm6, %xmm5
        movsd  %xmm5, (%r11)
        movsd  336(%rsp), %xmm5
        mulsd  416(%rsp), %xmm4
        subsd  288(%rsp), %xmm4
        mulsd  392(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 8(%r11)
        movsd  344(%rsp), %xmm5
        movsd  296(%rsp), %xmm4
        mulsd  %xmm3, %xmm4
        subsd  296(%rsp), %xmm4
        mulsd  392(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 16(%r11)
        movsd  352(%rsp), %xmm5
        movsd  304(%rsp), %xmm4
        mulsd  %xmm3, %xmm4
        subsd  304(%rsp), %xmm4
        mulsd  392(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 24(%r11)
        movsd  360(%rsp), %xmm5
        movsd  312(%rsp), %xmm4
        mulsd  %xmm3, %xmm4             # ER*r
        movsd  424(%rsp), %xmm6
        mulsd  416(%rsp), %xmm6         # ps*qs
        movsd  32(%rsp), %xmm7
        mulsd  8(%rsp), %xmm7           # pR*uR
        subsd  %xmm7, %xmm6
        divsd  %xmm0, %xmm6             # /(SR-qs)
        addsd  %xmm6, %xmm4
        subsd  312(%rsp), %xmm4         # -UR4
        mulsd  392(%rsp), %xmm4
        addsd  %xmm4, %xmm5
        movsd  %xmm5, 32(%r11)
        jmp    .Lvisc
.LcopyFL:
        movupd 240(%rsp), %xmm0
        movupd %xmm0, (%r11)
        movupd 256(%rsp), %xmm1
        movupd %xmm1, 16(%r11)
        movsd  272(%rsp), %xmm2
        movsd  %xmm2, 32(%r11)
        jmp    .Lvisc
.LcopyFR:
        movupd 328(%rsp), %xmm0
        movupd %xmm0, (%r11)
        movupd 344(%rsp), %xmm1
        movupd %xmm1, 16(%r11)
        movsd  360(%rsp), %xmm2
        movsd  %xmm2, 32(%r11)
        jmp    .Lvisc
.Lhll:
        # flux_k = (SR*FLk - SL*FRk + SR*SL*(URk-ULk)) / (SR-SL)
        movsd  392(%rsp), %xmm2
        subsd  384(%rsp), %xmm2         # SR-SL
        movsd  392(%rsp), %xmm3
        mulsd  384(%rsp), %xmm3         # SR*SL
        movsd  240(%rsp), %xmm0
        mulsd  392(%rsp), %xmm0
        movsd  328(%rsp), %xmm1
        mulsd  384(%rsp), %xmm1
        subsd  %xmm1, %xmm0
        movsd  280(%rsp), %xmm1
        subsd  192(%rsp), %xmm1
        mulsd  %xmm3, %xmm1
        addsd  %xmm1, %xmm0
        divsd  %xmm2, %xmm0
        movsd  %xmm0, (%r11)
        movsd  248(%rsp), %xmm0
        mulsd  392(%rsp), %xmm0
        movsd  336(%rsp), %xmm1
        mulsd  384(%rsp), %xmm1
        subsd  %xmm1, %xmm0
        movsd  288(%rsp), %xmm1
        subsd  200(%rsp), %xmm1
        mulsd  %xmm3, %xmm1
        addsd  %xmm1, %xmm0
        divsd  %xmm2, %xmm0
        movsd  %xmm0, 8(%r11)
        movsd  256(%rsp), %xmm0
        mulsd  392(%rsp), %xmm0
        movsd  344(%rsp), %xmm1
        mulsd  384(%rsp), %xmm1
        subsd  %xmm1, %xmm0
        movsd  296(%rsp), %xmm1
        subsd  208(%rsp), %xmm1
        mulsd  %xmm3, %xmm1
        addsd  %xmm1, %xmm0
        divsd  %xmm2, %xmm0
        movsd  %xmm0, 16(%r11)
        movsd  264(%rsp), %xmm0
        mulsd  392(%rsp), %xmm0
        movsd  352(%rsp), %xmm1
        mulsd  384(%rsp), %xmm1
        subsd  %xmm1, %xmm0
        movsd  304(%rsp), %xmm1
        subsd  216(%rsp), %xmm1
        mulsd  %xmm3, %xmm1
        addsd  %xmm1, %xmm0
        divsd  %xmm2, %xmm0
        movsd  %xmm0, 24(%r11)
        movsd  272(%rsp), %xmm0
        mulsd  392(%rsp), %xmm0
        movsd  360(%rsp), %xmm1
        mulsd  384(%rsp), %xmm1
        subsd  %xmm1, %xmm0
        movsd  312(%rsp), %xmm1
        subsd  224(%rsp), %xmm1
        mulsd  %xmm3, %xmm1
        addsd  %xmm1, %xmm0
        divsd  %xmm2, %xmm0
        movsd  %xmm0, 32(%r11)
        jmp    .Lvisc
.Lzero:
        xorpd  %xmm0, %xmm0
        movupd %xmm0, (%r11)
        movupd %xmm0, 16(%r11)
        movsd  %xmm0, 32(%r11)
        # fall through to viscosity
        # ================= step 4: viscosity ==============================
.Lvisc:
        # r10 -> base of cell c-1 ; cells c-1 (A) and c (B) are 56B apart
        mov    %r15, %rax
        shl    $3, %rax
        sub    %r15, %rax
        shl    $3, %rax                 # 56c
        lea    168(%r12,%rax,1), %r10   # base of cell c-1
        movsd  408(%rsp), %xmm0         # cvisc
        movsd  8(%r10), %xmm1
        subsd  64(%r10), %xmm1          # uA - uB
        xorpd  %xmm2, %xmm2
        maxsd  %xmm2, %xmm1
        mulsd  %xmm1, %xmm0             # nu
        movsd  (%r10), %xmm3            # rhoA
        movsd  56(%r10), %xmm4          # rhoB
        # k=0 : rhoA - rhoB
        movsd  %xmm3, %xmm5
        subsd  %xmm4, %xmm5
        mulsd  %xmm0, %xmm5
        addsd  (%r11), %xmm5
        movsd  %xmm5, (%r11)
        # k=1 : rhoA*uA - rhoB*uB
        movsd  8(%r10), %xmm5
        mulsd  %xmm3, %xmm5
        movsd  64(%r10), %xmm6
        mulsd  %xmm4, %xmm6
        subsd  %xmm6, %xmm5
        mulsd  %xmm0, %xmm5
        addsd  8(%r11), %xmm5
        movsd  %xmm5, 8(%r11)
        # k=2 : rhoA*vA - rhoB*vB
        movsd  16(%r10), %xmm5
        mulsd  %xmm3, %xmm5
        movsd  72(%r10), %xmm6
        mulsd  %xmm4, %xmm6
        subsd  %xmm6, %xmm5
        mulsd  %xmm0, %xmm5
        addsd  16(%r11), %xmm5
        movsd  %xmm5, 16(%r11)
        # k=3 : rhoA*wA - rhoB*wB
        movsd  24(%r10), %xmm5
        mulsd  %xmm3, %xmm5
        movsd  80(%r10), %xmm6
        mulsd  %xmm4, %xmm6
        subsd  %xmm6, %xmm5
        mulsd  %xmm0, %xmm5
        addsd  24(%r11), %xmm5
        movsd  %xmm5, 24(%r11)
        # k=4 : (0.5*rhoA*|uA|^2 + eA) - (0.5*rhoB*|uB|^2 + eB)
        movsd  8(%r10), %xmm5
        mulsd  %xmm5, %xmm5
        movsd  16(%r10), %xmm6
        mulsd  %xmm6, %xmm6
        addsd  %xmm6, %xmm5
        movsd  24(%r10), %xmm6
        mulsd  %xmm6, %xmm6
        addsd  %xmm6, %xmm5
        mulsd  %xmm3, %xmm5
        mulsd  .Lhalf(%rip), %xmm5
        addsd  48(%r10), %xmm5          # EA
        movsd  64(%r10), %xmm6
        mulsd  %xmm6, %xmm6
        movsd  72(%r10), %xmm7
        mulsd  %xmm7, %xmm7
        addsd  %xmm7, %xmm6
        movsd  80(%r10), %xmm7
        mulsd  %xmm7, %xmm7
        addsd  %xmm7, %xmm6
        mulsd  %xmm4, %xmm6
        mulsd  .Lhalf(%rip), %xmm6
        addsd  104(%r10), %xmm6         # EB
        subsd  %xmm6, %xmm5
        mulsd  %xmm0, %xmm5
        addsd  32(%r11), %xmm5
        movsd  %xmm5, 32(%r11)
        # ================= keep right-face state for next face ============
.Lnext:
        movupd 64(%rsp), %xmm0
        movupd %xmm0, 128(%rsp)
        movupd 80(%rsp), %xmm0
        movupd %xmm0, 144(%rsp)
        movupd 96(%rsp), %xmm0
        movupd %xmm0, 160(%rsp)
        movupd 112(%rsp), %xmm0
        movupd %xmm0, 176(%rsp)
        inc    %r15
        cmp    %rdi, %r15
        jle    .Lcell

        add    $448, %rsp
        pop    %r15
        pop    %r14
        pop    %r13
        pop    %r12
        pop    %rbx
        ret
        .size spark_faceflux, .-spark_faceflux

        .section .note.GNU-stack,"",@progbits

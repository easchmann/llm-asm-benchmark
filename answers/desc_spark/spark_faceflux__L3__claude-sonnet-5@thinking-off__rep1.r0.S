# spark_faceflux.S
#
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                      double tiny, double smalldens, double smallpres,
#                      double cvisc, double *flux)
#
# SysV x86-64 ABI.

    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

# ---- Constants ----
    .section .rodata
    .align 8
.LC_one:      .double 1.0
.LC_zero:     .double 0.0
.LC_085:      .double 0.85
.LC_075:      .double 0.75
.LC_inv010:   .double 10.0            # 1/(0.85-0.75)
.LC_inv050:   .double 2.0             # 1/(0.75-0.25)
.LC_tiny99:   .double 1e-99
.LC_13_12:    .double 1.0833333333333333
.LC_025:      .double 0.25
.LC_3:        .double 3.0
.LC_4:        .double 4.0
.LC_eps36:    .double 1e-36
.LC_01:       .double 0.1
.LC_06:       .double 0.6
.LC_03:       .double 0.3
.LC_2:        .double 2.0
.LC_5:        .double 5.0
.LC_7:        .double 7.0
.LC_11:       .double 11.0
.LC_inv6:     .double 0.16666666666666666
.LC_half:     .double 0.5
.LC_absmask:  .quad 0x7fffffffffffffff
              .quad 0
.LC_signmask: .quad 0x8000000000000000
              .quad 0

    .text

# Frame (rbp-relative fixed slots), rbp set after dynamic alloc:
#  0  tiny
#  8  smalldens
# 16  smallpres
# 24  cvisc
# 32  n
# 40  q
# 48  shock
# 56  hybrid
# 64  flat_base
# 72  qr_base
# 80  ql_base
# 88  flux
#
# flat[c]      = *(flat_base + (c+1)*8)                for c in -1..n
# qr[c][v]     = *(qr_base + (c+1)*56 + v*8)            v=0..6
# ql[c][v]     = *(ql_base + (c+1)*56 + v*8)

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %r9            # r9 = pointer right after the 6 pushes
    # original_rsp (at entry, pointing at return address) = r9 + 48
    lea     48(%r9), %r10        # r10 = original entry rsp
    mov     8(%r10), %r11        # r11 = flux (9th arg, from caller's stack)

    # Compute allocation size.
    mov     %rdi, %rax
    add     $2, %rax
    mov     %rax, %r8            # count = n+2
    lea     0(,%r8,8), %r12d_unused_placeholder   # (not used; real calc below)
    imul    $8, %r8, %rax        # flat size
    imul    $56, %r8, %rbx       # qr/ql size each
    mov     %rax, %r14           # flat size
    mov     %rbx, %r15           # qr/ql size

    mov     %r14, %rax
    add     %r15, %rax
    add     %r15, %rax
    add     $112, %rax           # fixed slots area (112 bytes, >= 96 needed) 
    add     $31, %rax
    and     $-32, %rax
    sub     %rax, %rsp
    mov     %rsp, %rbp            # rbp = base of fixed-slot area

    lea     112(%rbp), %r12       # flat_base
    mov     %r12, %rax
    add     %r14, %rax
    mov     %rax, %r13            # qr_base
    mov     %r13, %rax
    add     %r15, %rax
    mov     %rax, %rbx            # ql_base

    movsd   %xmm0, 0(%rbp)
    movsd   %xmm1, 8(%rbp)
    movsd   %xmm2, 16(%rbp)
    movsd   %xmm3, 24(%rbp)
    mov     %rdi, 32(%rbp)        # n
    mov     %rsi, 40(%rbp)        # q
    mov     %rdx, 48(%rbp)        # shock
    mov     %rcx, 56(%rbp)        # hybrid
    mov     %r12, 64(%rbp)        # flat_base
    mov     %r13, 72(%rbp)        # qr_base
    mov     %rbx, 80(%rbp)        # ql_base
    mov     %r11, 88(%rbp)        # flux

    # ================= Pass 1: flattening coefficient =================
    mov     32(%rbp), %r15        # n
    mov     $-1, %rcx             # c
.Lflat_loop:
    cmp     %r15, %rcx
    jg      .Lflat_done

    movsd   .LC_one(%rip), %xmm15 # running min
    mov     $-1, %r8              # offset
.Lflat_inner:
    cmp     $2, %r8
    je      .Lflat_inner_done

    mov     %rcx, %rdx
    add     %r8, %rdx             # j = c+offset

    mov     40(%rbp), %rax
    lea     4(%rdx), %rsi
    imul    $56, %rsi, %rsi
    add     %rax, %rsi            # &q[j][0]

    movsd   32(%rsi), %xmm1       # p_j
    movsd   40(%rsi), %xmm2       # gamma_j
    movsd   -24(%rsi), %xmm3      # p_{j-1}
    movsd   88(%rsi), %xmm4       # p_{j+1}
    movsd   -80(%rsi), %xmm5      # p_{j-2}
    movsd   144(%rsi), %xmm6      # p_{j+2}

    movapd  %xmm4, %xmm7
    subsd   %xmm3, %xmm7
    andpd   .LC_absmask(%rip), %xmm7     # d

    movapd  %xmm6, %xmm8
    subsd   %xmm5, %xmm8
    andpd   .LC_absmask(%rip), %xmm8
    maxsd   .LC_tiny99(%rip), %xmm8
    movapd  %xmm7, %xmm9
    divsd   %xmm8, %xmm9                 # beta

    movapd  %xmm2, %xmm10
    mulsd   %xmm1, %xmm10
    movapd  %xmm7, %xmm11
    divsd   %xmm10, %xmm11               # z

    movsd   -48(%rsi), %xmm12     # u_{j-1}
    movsd   64(%rsi), %xmm13      # u_{j+1}

    movsd   .LC_085(%rip), %xmm0
    subsd   %xmm9, %xmm0
    mulsd   .LC_inv010(%rip), %xmm0
    xorpd   %xmm14, %xmm14
    maxsd   %xmm14, %xmm0
    minsd   .LC_one(%rip), %xmm0        # term1

    movsd   .LC_075(%rip), %xmm1
    subsd   %xmm11, %xmm1
    mulsd   .LC_inv050(%rip), %xmm1
    minsd   .LC_one(%rip), %xmm1        # term2

    maxsd   %xmm1, %xmm0                 # value if u_{j+1} < u_{j-1}

    ucomisd %xmm12, %xmm13
    jb      .Lflat_usecond
    movsd   .LC_one(%rip), %xmm0
.Lflat_usecond:
    minsd   %xmm0, %xmm15

    add     $1, %r8
    jmp     .Lflat_inner
.Lflat_inner_done:
    mov     64(%rbp), %r9
    lea     1(%rcx), %rax
    imul    $8, %rax, %rax
    movsd   %xmm15, (%r9,%rax)

    add     $1, %rcx
    jmp     .Lflat_loop
.Lflat_done:

    # ================= Pass 2: reconstruction =================
    mov     $-1, %rcx
.Lrecon_loop:
    cmp     %r15, %rcx
    jg      .Lrecon_done

    mov     $0, %r9              # var
.Lrecon_var:
    cmp     $7, %r9
    je      .Lrecon_var_done

    mov     40(%rbp), %rax
    lea     4(%rcx), %rsi
    imul    $56, %rsi, %rsi
    add     %rax, %rsi
    mov     %r9, %rdx
    imul    $8, %rdx, %rdx
    add     %rdx, %rsi            # &q[c][var]

    movsd   -112(%rsi), %xmm0     # s0
    movsd   -56(%rsi), %xmm1      # s1
    movsd   0(%rsi), %xmm2        # s2
    movsd   56(%rsi), %xmm3       # s3
    movsd   112(%rsi), %xmm4      # s4

    # ---- b1 ----
    movapd  %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   .LC_4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .LC_3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -8(%rsp)        # b1 -> scratch (below current rsp; safe, nothing else there)

    # ---- b2 ----
    movapd  %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -16(%rsp)       # b2

    # ---- b3 ----
    movapd  %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_13_12(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC_3(%rip), %xmm6
    movapd  %xmm3, %xmm7
    mulsd   .LC_4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC_025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -24(%rsp)       # b3

    movsd   -8(%rsp), %xmm8        # b1
    movsd   -16(%rsp), %xmm9       # b2
    movsd   -24(%rsp), %xmm10      # b3

    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .LC_absmask(%rip), %xmm11   # tau

    movapd  %xmm8, %xmm12
    addsd   .LC_eps36(%rip), %xmm12
    movapd  %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .LC_one(%rip), %xmm13       # c1
    movsd   %xmm13, -32(%rsp)

    movapd  %xmm9, %xmm12
    addsd   .LC_eps36(%rip), %xmm12
    movapd  %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .LC_one(%rip), %xmm13       # c2
    movsd   %xmm13, -40(%rsp)

    movapd  %xmm10, %xmm12
    addsd   .LC_eps36(%rip), %xmm12
    movapd  %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .LC_one(%rip), %xmm13       # c3
    movsd   %xmm13, -48(%rsp)

    movsd   -32(%rsp), %xmm1       # c1
    movsd   -40(%rsp), %xmm2       # c2
    movsd   -48(%rsp), %xmm3       # c3

    # ---- right weights: 0.1 c1, 0.6 c2, 0.3 c3, normalized ----
    movapd  %xmm1, %xmm4
    mulsd   .LC_01(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .LC_06(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .LC_03(%rip), %xmm6
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7           # sum
    divsd   %xmm7, %xmm4
    divsd   %xmm7, %xmm5
    divsd   %xmm7, %xmm6
    movsd   %xmm4, -56(%rsp)       # w1r
    movsd   %xmm5, -64(%rsp)       # w2r
    movsd   %xmm6, -72(%rsp)       # w3r

    # ---- left weights: 0.3 c1, 0.6 c2, 0.1 c3, normalized ----
    movapd  %xmm1, %xmm4
    mulsd   .LC_03(%rip), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   .LC_06(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .LC_01(%rip), %xmm6
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm4
    divsd   %xmm7, %xmm5
    divsd   %xmm7, %xmm6
    movsd   %xmm4, -80(%rsp)       # w1l
    movsd   %xmm5, -88(%rsp)       # w2l
    movsd   %xmm6, -96(%rsp)       # w3l

    # reload s0..s4
    movsd   -112(%rsi), %xmm0
    movsd   -56(%rsi), %xmm1
    movsd   0(%rsi), %xmm2
    movsd   56(%rsi), %xmm3
    movsd   112(%rsi), %xmm4

    # p1r = (2 s0 -7 s1 +11 s2)/6
    movapd  %xmm0, %xmm5
    mulsd   .LC_2(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .LC_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5
    movsd   %xmm5, -104(%rsp)      # p1r

    # p2r = (-s1 +5 s2 +2 s3)/6
    movapd  %xmm1, %xmm5
    xorpd   .LC_signmask(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .LC_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5
    movsd   %xmm5, -112(%rsp)      # p2r

    # p3r = (2 s2 +5 s3 - s4)/6
    movapd  %xmm2, %xmm5
    mulsd   .LC_2(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .LC_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5
    movsd   %xmm5, -120(%rsp)      # p3r

    # p1l = (-s0 +5 s1 +2 s2)/6
    movapd  %xmm0, %xmm5
    xorpd   .LC_signmask(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .LC_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5
    movsd   %xmm5, -128(%rsp)      # p1l

    # p2l = (2 s1 +5 s2 - s3)/6
    movapd  %xmm1, %xmm5
    mulsd   .LC_2(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .LC_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5
    movsd   %xmm5, -136(%rsp)      # p2l

    # p3l = (11 s2 -7 s3 +2 s4)/6
    movapd  %xmm2, %xmm5
    mulsd   .LC_11(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .LC_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   .LC_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .LC_inv6(%rip), %xmm5
    movsd   %xmm5, -144(%rsp)      # p3l

    movsd   -104(%rsp), %xmm5      # p1r
    movsd   -112(%rsp), %xmm6      # p2r
    movsd   -120(%rsp), %xmm7      # p3r
    movsd   -56(%rsp), %xmm8       # w1r
    movsd   -64(%rsp), %xmm9       # w2r
    movsd   -72(%rsp), %xmm10      # w3r
    mulsd   %xmm8, %xmm5
    mulsd   %xmm9, %xmm6
    mulsd   %xmm10, %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5           # qright_raw -> xmm5

    movsd   -128(%rsp), %xmm6      # p1l
    movsd   -136(%rsp), %xmm7      # p2l
    movsd   -144(%rsp), %xmm0      # p3l
    movsd   -80(%rsp), %xmm1       # w1l
    movsd   -88(%rsp), %xmm2       # w2l
    movsd   -96(%rsp), %xmm3       # w3l
    mulsd   %xmm1, %xmm6
    mulsd   %xmm2, %xmm7
    mulsd   %xmm3, %xmm0
    addsd   %xmm7, %xmm6
    addsd   %xmm0, %xmm6           # qleft_raw -> xmm6

    # mix with cell value s2 using flat[c]
    mov     64(%rbp), %r8
    lea     1(%rcx), %rax
    imul    $8, %rax, %rax
    movsd   (%r8,%rax), %xmm1      # coeff

    movsd   0(%rsi), %xmm2         # s2 (cell value, reload original var's center)

    movapd  %xmm1, %xmm3
    movsd   .LC_one(%rip), %xmm4
    subsd   %xmm1, %xmm4           # 1-coeff

    movapd  %xmm5, %xmm7           # qright_raw
    mulsd   %xmm3, %xmm7
    movapd  %xmm2, %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm7           # qright mixed

    movapd  %xmm6, %xmm9           # qleft_raw
    mulsd   %xmm3, %xmm9
    movapd  %xmm2, %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm9            # qleft mixed

    # monotonicity check: if (right-s2)*(s2-left) <= 0, both = s2
    movapd  %xmm7, %xmm10
    subsd   %xmm2, %xmm10            # right - s2
    movapd  %xmm2, %xmm11
    subsd   %xmm9, %xmm11
    xorpd   .LC_signmask(%rip), %xmm11
    addsd   %xmm9, %xmm11            # recompute properly below
    # recompute cleanly: left term = s2 - left
    movapd  %xmm2, %xmm11
    subsd   %xmm9, %xmm11
    mulsd   %xmm11, %xmm10           # product
    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10
    ja      .Lrecon_keep
    movapd  %xmm2, %xmm7
    movapd  %xmm2, %xmm9
.Lrecon_keep:

    # clamp density (var 0) and pressure (var 4) to minimums
    cmp     $0, %r9
    jne     .Lrecon_notdens
    movsd   8(%rbp), %xmm13         # smalldens
    maxsd   %xmm13, %xmm7
    maxsd   %xmm13, %xmm9
    jmp     .Lrecon_store
.Lrecon_notdens:
    cmp     $4, %r9
    jne     .Lrecon_store
    movsd   16(%rbp), %xmm13        # smallpres
    maxsd   %xmm13, %xmm7
    maxsd   %xmm13, %xmm9
.Lrecon_store:
    mov     72(%rbp), %r8           # qr_base
    lea     1(%rcx), %rax
    imul    $56, %rax, %rax
    mov     %r9, %rdx
    imul    $8, %rdx, %rdx
    lea     (%r8,%rax,1), %r8
    add     %rdx, %r8
    movsd   %xmm7, (%r8)

    mov     80(%rbp), %r8           # ql_base
    lea     1(%rcx), %rax
    imul    $56, %rax, %rax
    lea     (%r8,%rax,1), %r8
    add     %rdx, %r8
    movsd   %xmm9, (%r8)

    add     $1, %r9
    jmp     .Lrecon_var
.Lrecon_var_done:
    add     $1, %rcx
    jmp     .Lrecon_loop
.Lrecon_done:

    # ================= Pass 3 + 4: Riemann solver + viscosity =================
    mov     $0, %rcx               # face f = 0
.Lface_loop:
    cmp     %r15, %rcx
    jg      .Lface_done

    # Left state = qr[f-1][*]   Right state = ql[f][*]
    mov     72(%rbp), %rax
    mov     %rcx, %rsi             # f-1+1 = f  (since index offset is (c+1))
    imul    $56, %rsi, %rsi
    lea     (%rax,%rsi), %r8       # &qr[f-1][0]   because (f-1+1)=f

    mov     80(%rbp), %rax
    lea     1(%rcx), %rsi
    imul    $56, %rsi, %rsi
    lea     (%rax,%rsi), %r9       # &ql[f][0]

    movsd   0(%r8), %xmm0          # rhoL
    movsd   8(%r8), %xmm1          # uL
    movsd   16(%r8), %xmm2         # vL
    movsd   24(%r8), %xmm3         # wL
    movsd   32(%r8), %xmm4         # pL
    movsd   40(%r8), %xmm5         # gammaL

    movsd   0(%r9), %xmm6          # rhoR
    movsd   8(%r9), %xmm7          # uR
    movsd   16(%r9), %xmm8         # vR
    movsd   24(%r9), %xmm9         # wR
    movsd   32(%r9), %xmm10        # pR
    movsd   40(%r9), %xmm11        # gammaR

    # store all to scratch below rsp for easy reuse (we have plenty xmm regs available but let's be safe)
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)
    movsd   %xmm2, -24(%rsp)
    movsd   %xmm3, -32(%rsp)
    movsd   %xmm4, -40(%rsp)
    movsd   %xmm5, -48(%rsp)
    movsd   %xmm6, -56(%rsp)
    movsd   %xmm7, -64(%rsp)
    movsd   %xmm8, -72(%rsp)
    movsd   %xmm9, -80(%rsp)
    movsd   %xmm10, -88(%rsp)
    movsd   %xmm11, -96(%rsp)

    mov     88(%rbp), %r10         # flux ptr
    lea     (%r10,%rcx,8), %r11
    lea     (%r11,%rcx,8), %r11
    lea     (%r11,%rcx,8), %r11
    lea     (%r11,%rcx,8), %r11
    lea     (%r11,%rcx,8), %r11    # r11 = flux + f*40  (5*8=40) via 5 adds of f*8
    # (above computes flux + f*8*5 = flux + 40*f, i.e. &flux[5*f])

    # Check tiny threshold: if any density/pressure in (0,tiny) -> zero flux
    movsd   0(%rbp), %xmm12         # tiny
    xorpd   %xmm13, %xmm13          # 0.0

    movsd   -8(%rsp), %xmm0         # rhoL
    xor     %r13, %r13
    comisd  %xmm13, %xmm0
    jbe     .Lchk1
    comisd  %xmm12, %xmm0
    jae     .Lchk1
    mov     $1, %r13
.Lchk1:
    movsd   -56(%rsp), %xmm0        # rhoR
    comisd  %xmm13, %xmm0
    jbe     .Lchk2
    comisd  %xmm12, %xmm0
    jae     .Lchk2
    mov     $1, %r13
.Lchk2:
    movsd   -40(%rsp), %xmm0        # pL
    comisd  %xmm13, %xmm0
    jbe     .Lchk3
    comisd  %xmm12, %xmm0
    jae     .Lchk3
    mov     $1, %r13
.Lchk3:
    movsd   -88(%rsp), %xmm0        # pR
    comisd  %xmm13, %xmm0
    jbe     .Lchk4
    comisd  %xmm12, %xmm0
    jae     .Lchk4
    mov     $1, %r13
.Lchk4:
    cmp     $1, %r13
    je      .Lzero_flux

    # ---- Normal Riemann computation ----
    movsd   -8(%rsp), %xmm0         # rhoL
    movsd   -16(%rsp), %xmm1        # uL
    movsd   -24(%rsp), %xmm2        # vL
    movsd   -32(%rsp), %xmm3        # wL
    movsd   -40(%rsp), %xmm4        # pL
    movsd   -48(%rsp), %xmm5        # gammaL

    movapd  %xmm5, %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6             # cL
    movsd   %xmm6, -104(%rsp)        # cL

    # EL = 0.5*rho*(u^2+v^2+w^2) + ieL   ; ieL = q idx6
    mov     40(%rbp), %rax           # not needed; we need internal energy from qr/ql states not raw q!
    # internal energy of the reconstructed state is var index 6 of qr/ql (already reconstructed)
    movsd   48(%r8), %xmm7           # ieL  (var6 at offset 48)
    movapd  %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8              # u^2+v^2+w^2
    mulsd   %xmm0, %xmm8
    mulsd   .LC_half(%rip), %xmm8
    addsd   %xmm7, %xmm8               # EL
    movsd   %xmm8, -112(%rsp)          # EL

    # conserved L: rho,rho u,rho v,rho w,E
    movsd   %xmm0, -120(%rsp)          # cons0 L = rho
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, -128(%rsp)          # cons1 L
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, -136(%rsp)          # cons2 L
    movapd  %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, -144(%rsp)          # cons3 L
    movsd   %xmm8, -152(%rsp)          # cons4 L = EL

    # physical flux L: rho u, rho u u + p, rho u v, rho u w, (E+p) u
    movsd   -128(%rsp), %xmm9          # rho u
    movsd   %xmm9, -160(%rsp)          # fL0
    movapd  %xmm9, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm4, %xmm10
    movsd   %xmm10, -168(%rsp)         # fL1
    movsd   -136(%rsp), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, -176(%rsp)         # fL2
    movsd   -144(%rsp), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, -184(%rsp)         # fL3
    movapd  %xmm8, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, -192(%rsp)         # fL4

    movsd   -56(%rsp), %xmm0          # rhoR
    movsd   -64(%rsp), %xmm1          # uR
    movsd   -72(%rsp), %xmm2          # vR
    movsd   -80(%rsp), %xmm3          # wR
    movsd   -88(%rsp), %xmm4          # pR
    movsd   -96(%rsp), %xmm5          # gammaR

    movapd  %xmm5, %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6
    movsd   %xmm6, -200(%rsp)          # cR

    movsd   48(%r9), %xmm7             # ieR
    movapd  %xmm1, %xmm8
    mulsd   %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm0, %xmm8
    mulsd   .LC_half(%rip), %xmm8
    addsd   %xmm7, %xmm8                # ER
    movsd   %xmm8, -208(%rsp)           # ER

    movsd   %xmm0, -216(%rsp)           # cons0 R = rho
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, -224(%rsp)           # cons1 R
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, -232(%rsp)           # cons2 R
    movapd  %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, -240(%rsp)           # cons3 R
    movsd   %xmm8, -248(%rsp)           # cons4 R

    movsd   -224(%rsp), %xmm9
    movsd   %xmm9, -256(%rsp)           # fR0
    movapd  %xmm9, %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm4, %xmm10
    movsd   %xmm10, -264(%rsp)          # fR1
    movsd   -232(%rsp), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, -272(%rsp)          # fR2
    movsd   -240(%rsp), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, -280(%rsp)          # fR3
    movapd  %xmm8, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, -288(%rsp)          # fR4

    # SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR)
    movsd   -16(%rsp), %xmm0            # uL
    movsd   -104(%rsp), %xmm1           # cL
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2                # uL-cL
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3                # uL+cL

    movsd   -64(%rsp), %xmm4            # uR
    movsd   -200(%rsp), %xmm5           # cR
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6                # uR-cR
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7                # uR+cR

    movapd  %xmm2, %xmm8
    minsd   %xmm6, %xmm8                # SL
    movapd  %xmm3, %xmm9
    maxsd   %xmm7, %xmm9                # SR
    movsd   %xmm8, -296(%rsp)           # SL
    movsd   %xmm9, -304(%rsp)           # SR

    # determine hybrid-shock condition
    mov     56(%rbp), %r14              # hybrid
    xor     %r13, %r13
    cmp     $0, %r14
    je      .Lno_shock_path
    mov     48(%rbp), %rax              # shock ptr
    lea     1(%rcx), %rsi               # f-1+1 = f  index for cell f-1
    movsd_skip_unused:
    mov     (%rax,%rcx,8), %r14         # shock[f+1-1]?? careful: shock[i+1] for cell i; cell f-1 -> index (f-1)+1=f
    # shock index for cell (f-1): array offset f  -> shock[f]
    mov     (%rax,%rcx,8), %r13         # shock value for cell f-1 (shock_base + f*8)  [index f]
    lea     1(%rcx), %rdx
    mov     (%rax,%rdx,8), %r14         # shock value for cell f (index f+1)
    or      %r14, %r13
    jmp     .Lshock_known
.Lno_shock_path:
    xor     %r13, %r13
.Lshock_known:

    cmp     $0, %r13
    je      .Lhllc_path

    # ---- HLL-type (shock) branch ----
    movsd   -296(%rsp), %xmm0           # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhll_useleft
    movsd   -304(%rsp), %xmm0           # SR
    comisd  %xmm1, %xmm0
    jb      .Lhll_useright

    # middle: (SR*fL - SL*fR + SR*SL*(consR-consL))/(SR-SL)
    movsd   -304(%rsp), %xmm10          # SR
    movsd   -296(%rsp), %xmm11          # SL
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12               # SR-SL
    mov     $0, %r8
.Lhll_mid_loop:
    cmp     $5, %r8
    je      .Lhll_mid_done
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -160(%rsp,%rax), %xmm0       # fL[k]
    movsd   -256(%rsp,%rax), %xmm1       # fR[k]
    movsd   -120(%rsp,%rax), %xmm2       # consL[k]
    movsd   -216(%rsp,%rax), %xmm3       # consR[k]
    movapd  %xmm10, %xmm4
    mulsd   %xmm0, %xmm4                 # SR*fL
    movapd  %xmm11, %xmm5
    mulsd   %xmm1, %xmm5                 # SL*fR
    subsd   %xmm5, %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm2, %xmm5                 # consR-consL
    movapd  %xmm10, %xmm6
    mulsd   %xmm11, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm12, %xmm4
    movsd   %xmm4, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhll_mid_loop
.Lhll_mid_done:
    jmp     .Lvisc

.Lhll_useleft:
    mov     $0, %r8
.Lhll_cpyL:
    cmp     $5, %r8
    je      .Lvisc
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -160(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhll_cpyL
.Lhll_useright:
    mov     $0, %r8
.Lhll_cpyR:
    cmp     $5, %r8
    je      .Lvisc
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -256(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhll_cpyR

.Lhllc_path:
    movsd   -296(%rsp), %xmm0           # SL
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_useleft_flux

    # compute qs and ps
    movsd   -56(%rsp), %xmm2            # rhoR
    movsd   -64(%rsp), %xmm3            # uR
    movsd   -304(%rsp), %xmm4           # SR
    movapd  %xmm4, %xmm5
    subsd   %xmm3, %xmm5                # SR-uR
    movapd  %xmm2, %xmm6
    mulsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm6                # rhoR*uR*(SR-uR)

    movsd   -8(%rsp), %xmm7             # rhoL
    movsd   -16(%rsp), %xmm8            # uL
    movsd   -296(%rsp), %xmm9           # SL
    movapd  %xmm9, %xmm10
    subsd   %xmm8, %xmm10               # SL-uL
    movapd  %xmm7, %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   %xmm10, %xmm11               # rhoL*uL*(SL-uL)

    subsd   %xmm11, %xmm6                # rhoR uR (SR-uR) - rhoL uL (SL-uL)
    movsd   -40(%rsp), %xmm12            # pL
    addsd   %xmm12, %xmm6
    movsd   -88(%rsp), %xmm13            # pR
    subsd   %xmm13, %xmm6                # numerator

    movapd  %xmm2, %xmm14
    mulsd   %xmm5, %xmm14                # rhoR*(SR-uR)
    movapd  %xmm7, %xmm15
    mulsd   %xmm10, %xmm15               # rhoL*(SL-uL)
    subsd   %xmm15, %xmm14                # denom

    movapd  %xmm6, %xmm0
    divsd   %xmm14, %xmm0                 # qs
    movsd   %xmm0, -312(%rsp)             # qs

    movapd  %xmm7, %xmm1
    mulsd   %xmm10, %xmm1                 # rhoL*(SL-uL)
    movapd  %xmm0, %xmm2
    subsd   %xmm8, %xmm2                  # qs-uL
    mulsd   %xmm2, %xmm1
    addsd   %xmm12, %xmm1                 # ps
    movsd   %xmm1, -320(%rsp)             # ps

    movsd   -312(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_useleft_star

    movsd   -304(%rsp), %xmm0            # SR
    comisd  %xmm1, %xmm0
    jb      .Lhllc_useright_flux
    jmp     .Lhllc_useright_star

.Lhllc_useleft_flux:
    mov     $0, %r8
.Lhllc_cpyLf:
    cmp     $5, %r8
    je      .Lvisc
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -160(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhllc_cpyLf

.Lhllc_useright_flux:
    mov     $0, %r8
.Lhllc_cpyRf:
    cmp     $5, %r8
    je      .Lvisc
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -256(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhllc_cpyRf

.Lhllc_useleft_star:
    # r = (SL - uL)/(SL - qs)
    movsd   -296(%rsp), %xmm0            # SL
    movsd   -16(%rsp), %xmm1             # uL
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2                 # SL-uL
    movsd   -312(%rsp), %xmm3            # qs
    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4                 # SL-qs
    movapd  %xmm2, %xmm5
    divsd   %xmm4, %xmm5                 # r

    movsd   -8(%rsp), %xmm6              # rhoL
    movsd   -24(%rsp), %xmm7             # vL
    movsd   -32(%rsp), %xmm8             # wL
    movsd   -112(%rsp), %xmm9            # EL
    movsd   -40(%rsp), %xmm10            # pL
    movsd   -320(%rsp), %xmm11           # ps

    movapd  %xmm6, %xmm12
    mulsd   %xmm5, %xmm12                # star0 = rho*r
    movsd   %xmm12, -328(%rsp)
    movapd  %xmm12, %xmm13
    mulsd   %xmm3, %xmm13                 # star1 = rho*r*qs  (density*r * qs)
    movsd   %xmm13, -336(%rsp)
    movapd  %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm5, %xmm13                 # star2 = rho*v*r
    movsd   %xmm13, -344(%rsp)
    movapd  %xmm6, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm5, %xmm13                 # star3 = rho*w*r
    movsd   %xmm13, -352(%rsp)

    movapd  %xmm9, %xmm13
    mulsd   %xmm5, %xmm13                 # E*r
    movapd  %xmm11, %xmm14
    mulsd   %xmm3, %xmm14                 # ps*qs
    movapd  %xmm10, %xmm15
    mulsd   %xmm1, %xmm15                 # p*u
    subsd   %xmm15, %xmm14
    divsd   %xmm4, %xmm14                 # (ps qs - p u)/(SL-qs)
    addsd   %xmm14, %xmm13                 # star4
    movsd   %xmm13, -360(%rsp)

    mov     $0, %r8
.Lhllc_starL_loop:
    cmp     $5, %r8
    je      .Lhllc_starL_done
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -328(%rsp,%rax), %xmm0        # star[k]
    movsd   -120(%rsp,%rax), %xmm1        # consL[k]
    subsd   %xmm1, %xmm0
    movsd   -296(%rsp), %xmm2             # SL
    mulsd   %xmm2, %xmm0
    movsd   -160(%rsp,%rax), %xmm3        # fL[k]
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhllc_starL_loop
.Lhllc_starL_done:
    jmp     .Lvisc

.Lhllc_useright_star:
    movsd   -304(%rsp), %xmm0            # SR
    movsd   -64(%rsp), %xmm1             # uR
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2                 # SR-uR
    movsd   -312(%rsp), %xmm3            # qs
    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4                 # SR-qs
    movapd  %xmm2, %xmm5
    divsd   %xmm4, %xmm5                 # r

    movsd   -56(%rsp), %xmm6             # rhoR
    movsd   -72(%rsp), %xmm7             # vR
    movsd   -80(%rsp), %xmm8             # wR
    movsd   -208(%rsp), %xmm9            # ER
    movsd   -88(%rsp), %xmm10            # pR
    movsd   -320(%rsp), %xmm11           # ps

    movapd  %xmm6, %xmm12
    mulsd   %xmm5, %xmm12
    movsd   %xmm12, -328(%rsp)
    movapd  %xmm12, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, -336(%rsp)
    movapd  %xmm6, %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm5, %xmm13
    movsd   %xmm13, -344(%rsp)
    movapd  %xmm6, %xmm13
    mulsd   %xmm8, %xmm13
    mulsd   %xmm5, %xmm13
    movsd   %xmm13, -352(%rsp)

    movapd  %xmm9, %xmm13
    mulsd   %xmm5, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm3, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   %xmm1, %xmm15
    subsd   %xmm15, %xmm14
    divsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, -360(%rsp)

    mov     $0, %r8
.Lhllc_starR_loop:
    cmp     $5, %r8
    je      .Lhllc_starR_done
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -328(%rsp,%rax), %xmm0
    movsd   -216(%rsp,%rax), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -304(%rsp), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   -256(%rsp,%rax), %xmm3
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lhllc_starR_loop
.Lhllc_starR_done:
    jmp     .Lvisc

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)

.Lvisc:
    # Viscosity term using raw q at cells f-1 (A) and f (B)
    mov     40(%rbp), %rax           # q
    lea     3(%rcx), %rsi            # (f-1)+4 = f+3
    imul    $56, %rsi, %rsi
    lea     (%rax,%rsi), %r12        # &q[f-1][0]  (reuse r12 temporarily; flat_base not needed now)

    lea     4(%rcx), %rsi            # f+4
    imul    $56, %rsi, %rsi
    lea     (%rax,%rsi), %r13        # &q[f][0]   (reuse r13; qr_base not needed in this scope)

    movsd   0(%r12), %xmm0           # rhoA
    movsd   8(%r12), %xmm1           # uA
    movsd   16(%r12), %xmm2          # vA
    movsd   24(%r12), %xmm3          # wA
    movsd   48(%r12), %xmm4          # ieA (var6)

    movsd   0(%r13), %xmm5           # rhoB
    movsd   8(%r13), %xmm6           # uB
    movsd   16(%r13), %xmm7          # vB
    movsd   24(%r13), %xmm8          # wB
    movsd   48(%r13), %xmm9          # ieB

    movapd  %xmm1, %xmm10
    subsd   %xmm6, %xmm10            # uA-uB
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10           # max(uA-uB,0)
    movsd   24(%rbp), %xmm12         # cvisc
    mulsd   %xmm12, %xmm10           # nu

    # consA: rho, rho u, rho v, rho w, rho*(u^2+v^2+w^2)/2 + ie
    movsd   %xmm0, -8(%rsp)
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, -16(%rsp)
    movapd  %xmm0, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   %xmm13, -24(%rsp)
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13
    movsd   %xmm13, -32(%rsp)
    movapd  %xmm1, %xmm13
    mulsd   %xmm1, %xmm13
    movapd  %xmm2, %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm3, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm0, %xmm13
    mulsd   .LC_half(%rip), %xmm13
    addsd   %xmm4, %xmm13
    movsd   %xmm13, -40(%rsp)

    movsd   %xmm5, -48(%rsp)
    movapd  %xmm5, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm13, -56(%rsp)
    movapd  %xmm5, %xmm13
    mulsd   %xmm7, %xmm13
    movsd   %xmm13, -64(%rsp)
    movapd  %xmm5, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm13, -72(%rsp)
    movapd  %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    movapd  %xmm7, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm5, %xmm13
    mulsd   .LC_half(%rip), %xmm13
    addsd   %xmm9, %xmm13
    movsd   %xmm13, -80(%rsp)

    mov     $0, %r8
.Lvisc_loop:
    cmp     $5, %r8
    je      .Lvisc_done
    mov     %r8, %rax
    imul    $8, %rax, %rax
    movsd   -8(%rsp,%rax), %xmm0        # consA[k]
    movsd   -48(%rsp,%rax), %xmm1       # consB[k]
    subsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   (%r11,%rax), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r11,%rax)
    add     $1, %r8
    jmp     .Lvisc_loop
.Lvisc_done:

    add     $1, %rcx
    jmp     .Lface_loop
.Lface_done:

    leave
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

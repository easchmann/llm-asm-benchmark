    .text
    .globl spark_riemann
    .type spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux)
#
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
# xmm0 = tiny, r9 = flux
#
# Stack frame (relative to rbp), after pushing 5 callee-saved regs
# which occupy -8 .. -40, so locals start at -64:
#  -64  tiny
#  -72  aL
#  -80  aR
#  -88  EL
#  -96  ER
# -104  SL
# -112  SR
# -120  qs
# -128  ps
# -136  S (chosen)
# -224 .. -192   UL[0..4]   (UL[v] at -224+8*v)
# -264 .. -232   UR[0..4]
# -304 .. -272   FL[0..4]
# -344 .. -312   FR[0..4]
# -384 .. -352   US[0..4]

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx                     # -8(%rbp)
    push    %r12                     # -16
    push    %r13                     # -24
    push    %r14                     # -32
    push    %r15                     # -40
    sub     $400, %rsp               # locals live at -64 .. -384

    vmovsd  %xmm0, -64(%rbp)         # tiny

    test    %rdi, %rdi
    js      .Ldone

    xor     %r10, %r10               # f = 0
    mov     %rdx, %r11               # left-state ptr  = qp + 7*f
    lea     56(%rsi), %rbx           # right-state ptr = qm + 7*(f+1)
    mov     %rcx, %r12               # &shock[f]
    mov     %r9,  %r13               # &flux[5*f]

.Lface_loop:
    # ---------------- load states ----------------
    vmovsd    (%r11), %xmm1          # rhoL
    vmovsd   8(%r11), %xmm2          # uL
    vmovsd  16(%r11), %xmm3          # vL
    vmovsd  24(%r11), %xmm4          # wL
    vmovsd  32(%r11), %xmm5          # pL
    vmovsd  40(%r11), %xmm6          # gL
    vmovsd  48(%r11), %xmm7          # eiL

    vmovsd    (%rbx), %xmm8          # rhoR
    vmovsd   8(%rbx), %xmm9          # uR
    vmovsd  16(%rbx), %xmm10         # vR
    vmovsd  24(%rbx), %xmm11         # wR
    vmovsd  32(%rbx), %xmm12         # pR
    vmovsd  40(%rbx), %xmm13         # gR
    vmovsd  48(%rbx), %xmm14         # eiR

    # ---------------- tiny test ----------------
    vmovsd  -64(%rbp), %xmm15        # tiny
    vcmpltsd %xmm15, %xmm1, %xmm0
    vmovmskpd %xmm0, %eax
    test    $1, %eax
    jnz     .Lzero_flux
    vcmpltsd %xmm15, %xmm8, %xmm0
    vmovmskpd %xmm0, %eax
    test    $1, %eax
    jnz     .Lzero_flux
    vcmpltsd %xmm15, %xmm5, %xmm0
    vmovmskpd %xmm0, %eax
    test    $1, %eax
    jnz     .Lzero_flux
    vcmpltsd %xmm15, %xmm12, %xmm0
    vmovmskpd %xmm0, %eax
    test    $1, %eax
    jnz     .Lzero_flux

    # ---------------- sound speeds ----------------
    vmulsd  %xmm5, %xmm6, %xmm0
    vdivsd  %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0      # aL
    vmovsd  %xmm0, -72(%rbp)

    vmulsd  %xmm12, %xmm13, %xmm0
    vdivsd  %xmm8, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0      # aR
    vmovsd  %xmm0, -80(%rbp)

    # ---------------- total energies ----------------
    vmulsd  %xmm2, %xmm2, %xmm0
    vmulsd  %xmm3, %xmm3, %xmm15
    vaddsd  %xmm15, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm4, %xmm15
    vaddsd  %xmm15, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC_half(%rip), %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0      # EL
    vmovsd  %xmm0, -88(%rbp)

    vmulsd  %xmm9, %xmm9, %xmm0
    vmulsd  %xmm10, %xmm10, %xmm15
    vaddsd  %xmm15, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm11, %xmm15
    vaddsd  %xmm15, %xmm0, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  .LC_half(%rip), %xmm0, %xmm0
    vaddsd  %xmm14, %xmm0, %xmm0     # ER
    vmovsd  %xmm0, -96(%rbp)

    # ---------------- conserved: UL ----------------
    vmovsd  %xmm1, -224(%rbp)        # rhoL
    vmulsd  %xmm1, %xmm2, %xmm0
    vmovsd  %xmm0, -216(%rbp)        # rhoL*uL
    vmulsd  %xmm1, %xmm3, %xmm0
    vmovsd  %xmm0, -208(%rbp)        # rhoL*vL
    vmulsd  %xmm1, %xmm4, %xmm0
    vmovsd  %xmm0, -200(%rbp)        # rhoL*wL
    vmovsd  -88(%rbp), %xmm0
    vmovsd  %xmm0, -192(%rbp)        # EL

    # ---------------- conserved: UR ----------------
    vmovsd  %xmm8, -264(%rbp)
    vmulsd  %xmm8, %xmm9, %xmm0
    vmovsd  %xmm0, -256(%rbp)
    vmulsd  %xmm8, %xmm10, %xmm0
    vmovsd  %xmm0, -248(%rbp)
    vmulsd  %xmm8, %xmm11, %xmm0
    vmovsd  %xmm0, -240(%rbp)
    vmovsd  -96(%rbp), %xmm0
    vmovsd  %xmm0, -232(%rbp)

    # ---------------- physical flux: FL ----------------
    vmulsd  %xmm1, %xmm2, %xmm15     # mL = rhoL*uL
    vmovsd  %xmm15, -304(%rbp)
    vmulsd  %xmm2, %xmm15, %xmm0     # mL*uL
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, -296(%rbp)
    vmulsd  %xmm3, %xmm15, %xmm0
    vmovsd  %xmm0, -288(%rbp)
    vmulsd  %xmm4, %xmm15, %xmm0
    vmovsd  %xmm0, -280(%rbp)
    vmovsd  -88(%rbp), %xmm0         # EL
    vaddsd  %xmm5, %xmm0, %xmm0      # EL + pL
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, -272(%rbp)

    # ---------------- physical flux: FR ----------------
    vmulsd  %xmm8, %xmm9, %xmm15     # mR = rhoR*uR
    vmovsd  %xmm15, -344(%rbp)
    vmulsd  %xmm9, %xmm15, %xmm0
    vaddsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, -336(%rbp)
    vmulsd  %xmm10, %xmm15, %xmm0
    vmovsd  %xmm0, -328(%rbp)
    vmulsd  %xmm11, %xmm15, %xmm0
    vmovsd  %xmm0, -320(%rbp)
    vmovsd  -96(%rbp), %xmm0         # ER
    vaddsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, -312(%rbp)

    # ---------------- Davis wave speeds ----------------
    vmovsd  -72(%rbp), %xmm15        # aL
    vsubsd  %xmm15, %xmm2, %xmm0     # uL - aL
    vmovsd  -80(%rbp), %xmm14        # aR
    vsubsd  %xmm14, %xmm9, %xmm13    # uR - aR
    vminsd  %xmm13, %xmm0, %xmm0     # SL
    vmovsd  %xmm0, -104(%rbp)

    vaddsd  %xmm15, %xmm2, %xmm0     # uL + aL
    vaddsd  %xmm14, %xmm9, %xmm13    # uR + aR
    vmaxsd  %xmm13, %xmm0, %xmm0     # SR
    vmovsd  %xmm0, -112(%rbp)

    # ---------------- hybrid HLLE? ----------------
    test    %r8, %r8
    jz      .Lhllc
    cmpq    $0, (%r12)               # shock[f]   -> cell f-1
    jne     .Lhlle
    cmpq    $0, 8(%r12)              # shock[f+1] -> cell f
    jne     .Lhlle

# =============================== HLLC ===============================
.Lhllc:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  -104(%rbp), %xmm15       # SL
    vcmpnltsd %xmm0, %xmm15, %xmm14  # SL >= 0
    vmovmskpd %xmm14, %eax
    test    $1, %eax
    jnz     .Lflux_left

    # dL = rhoL*(SL - uL), dR = rhoR*(SR - uR)
    vsubsd  %xmm2, %xmm15, %xmm0     # SL - uL
    vmulsd  %xmm1, %xmm0, %xmm0      # dL

    vmovsd  -112(%rbp), %xmm13       # SR
    vsubsd  %xmm9, %xmm13, %xmm14    # SR - uR
    vmulsd  %xmm8, %xmm14, %xmm14    # dR

    # qs = (dR*uR - dL*uL + pL - pR) / (dR - dL)
    vmulsd  %xmm9, %xmm14, %xmm6     # dR*uR
    vmulsd  %xmm2, %xmm0,  %xmm7     # dL*uL
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vsubsd  %xmm12, %xmm6, %xmm6     # numerator
    vsubsd  %xmm0, %xmm14, %xmm7     # dR - dL
    vdivsd  %xmm7, %xmm6, %xmm6      # qs
    vmovsd  %xmm6, -120(%rbp)

    # ps = dL*(qs - uL) + pL
    vsubsd  %xmm2, %xmm6, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7      # ps
    vmovsd  %xmm7, -128(%rbp)

    # qs >= 0 ?
    vxorpd  %xmm0, %xmm0, %xmm0
    vcmpnltsd %xmm0, %xmm6, %xmm15
    vmovmskpd %xmm15, %eax
    test    $1, %eax
    jnz     .Lstar_left

    # qs < 0 : SR >= 0 ?
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  -112(%rbp), %xmm15       # SR
    vcmpnltsd %xmm0, %xmm15, %xmm14
    vmovmskpd %xmm14, %eax
    test    $1, %eax
    jz      .Lflux_right

    # ---------- right star state, S = SR ----------
    vmovsd  -112(%rbp), %xmm15       # S
    vmovsd  %xmm15, -136(%rbp)
    vsubsd  %xmm6, %xmm15, %xmm13    # S - qs
    vsubsd  %xmm9, %xmm15, %xmm0     # S - uR
    vdivsd  %xmm13, %xmm0, %xmm0     # r

    vmulsd  %xmm8, %xmm0, %xmm4      # rho*r
    vmovsd  %xmm4, -384(%rbp)
    vmulsd  %xmm6, %xmm4, %xmm5
    vmovsd  %xmm5, -376(%rbp)        # rho*r*qs
    vmulsd  %xmm10, %xmm4, %xmm5
    vmovsd  %xmm5, -368(%rbp)        # rho*v*r
    vmulsd  %xmm11, %xmm4, %xmm5
    vmovsd  %xmm5, -360(%rbp)        # rho*w*r
    vmovsd  -96(%rbp), %xmm5         # ER
    vmulsd  %xmm0, %xmm5, %xmm5      # E*r
    vmulsd  %xmm6, %xmm7, %xmm3      # ps*qs
    vmulsd  %xmm9, %xmm12, %xmm2     # p*u
    vsubsd  %xmm2, %xmm3, %xmm3
    vdivsd  %xmm13, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, -352(%rbp)

    lea     -344(%rbp), %rax         # FR
    lea     -264(%rbp), %rcx         # UR
    jmp     .Lstar_combine

    # ---------- left star state, S = SL ----------
.Lstar_left:
    vmovsd  -104(%rbp), %xmm15       # S = SL
    vmovsd  %xmm15, -136(%rbp)
    vsubsd  %xmm6, %xmm15, %xmm13    # S - qs
    vsubsd  %xmm2, %xmm15, %xmm0     # S - uL
    vdivsd  %xmm13, %xmm0, %xmm0     # r

    vmulsd  %xmm1, %xmm0, %xmm14     # rho*r
    vmovsd  %xmm14, -384(%rbp)
    vmulsd  %xmm6, %xmm14, %xmm15
    vmovsd  %xmm15, -376(%rbp)
    vmulsd  %xmm3, %xmm14, %xmm15
    vmovsd  %xmm15, -368(%rbp)
    vmulsd  %xmm4, %xmm14, %xmm15
    vmovsd  %xmm15, -360(%rbp)
    vmovsd  -88(%rbp), %xmm15        # EL
    vmulsd  %xmm0, %xmm15, %xmm15    # E*r
    vmulsd  %xmm6, %xmm7, %xmm11     # ps*qs
    vmulsd  %xmm2, %xmm5, %xmm10     # p*u
    vsubsd  %xmm10, %xmm11, %xmm11
    vdivsd  %xmm13, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovsd  %xmm15, -352(%rbp)

    lea     -304(%rbp), %rax         # FL
    lea     -224(%rbp), %rcx         # UL

.Lstar_combine:
    # flux[v] = F[v] + S*(US[v] - U[v])
    vmovsd  -136(%rbp), %xmm7        # S
    lea     -384(%rbp), %rdx         # US
    xor     %r14, %r14
.Lsc_loop:
    vmovsd  (%rdx,%r14,8), %xmm1     # US[v]
    vmovsd  (%rcx,%r14,8), %xmm2     # U[v]
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  (%rax,%r14,8), %xmm0     # F[v]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r14,8)
    inc     %r14
    cmp     $5, %r14
    jl      .Lsc_loop
    jmp     .Lnext_face

# =============================== HLLE ===============================
.Lhlle:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  -104(%rbp), %xmm15       # SL
    vcmpltsd %xmm15, %xmm0, %xmm14   # 0 < SL
    vmovmskpd %xmm14, %eax
    test    $1, %eax
    jnz     .Lflux_left

    vmovsd  -112(%rbp), %xmm15       # SR
    vcmpltsd %xmm0, %xmm15, %xmm14   # SR < 0
    vmovmskpd %xmm14, %eax
    test    $1, %eax
    jnz     .Lflux_right

    vmovsd  -104(%rbp), %xmm13       # SL
    vmovsd  -112(%rbp), %xmm14       # SR
    vmulsd  %xmm13, %xmm14, %xmm12   # SR*SL
    vsubsd  %xmm13, %xmm14, %xmm11   # SR - SL

    xor     %r14, %r14
.Lhlle_loop:
    vmovsd  -304(%rbp,%r14,8), %xmm0 # FL[v]
    vmulsd  %xmm14, %xmm0, %xmm0     # SR*FL
    vmovsd  -344(%rbp,%r14,8), %xmm1 # FR[v]
    vmulsd  %xmm13, %xmm1, %xmm1     # SL*FR
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -264(%rbp,%r14,8), %xmm2 # UR[v]
    vmovsd  -224(%rbp,%r14,8), %xmm3 # UL[v]
    vsubsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm11, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r14,8)
    inc     %r14
    cmp     $5, %r14
    jl      .Lhlle_loop
    jmp     .Lnext_face

# ======================== plain copies ========================
.Lflux_left:
    vmovupd -304(%rbp), %ymm0        # FL[0..3]
    vmovupd %ymm0, (%r13)
    vmovsd  -272(%rbp), %xmm0        # FL[4]
    vmovsd  %xmm0, 32(%r13)
    vzeroupper
    jmp     .Lnext_face

.Lflux_right:
    vmovupd -344(%rbp), %ymm0        # FR[0..3]
    vmovupd %ymm0, (%r13)
    vmovsd  -312(%rbp), %xmm0        # FR[4]
    vmovsd  %xmm0, 32(%r13)
    vzeroupper
    jmp     .Lnext_face

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0,   (%r13)
    vmovsd  %xmm0,  8(%r13)
    vmovsd  %xmm0, 16(%r13)
    vmovsd  %xmm0, 24(%r13)
    vmovsd  %xmm0, 32(%r13)

.Lnext_face:
    add     $56, %r11                # next left state (qp)
    add     $56, %rbx                # next right state (qm)
    add     $8,  %r12                # next shock pair
    add     $40, %r13                # next flux slot
    inc     %r10
    cmp     %rdi, %r10
    jle     .Lface_loop

.Ldone:
    vzeroupper
    add     $400, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

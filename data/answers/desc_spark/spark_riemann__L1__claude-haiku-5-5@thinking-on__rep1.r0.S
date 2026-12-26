# spark_riemann: HLLE/HLLC Riemann fluxes for the SPARK-style 1D interface loop.
# GNU as, AT&T syntax, x86-64 SysV. Scalar SSE2 only; no calls made.
#
# Arguments:
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
#
# Frame layout (offsets from rsp):
#   0..48    left state  (rho,u,v,w,p,gamma,re)
#   56..104  right state (rho,u,v,w,p,gamma,re)
#   112 cL, 120 cR, 128 SL, 136 SR, 144 EL, 152 ER
#   160..192 UL[0..4], 200..232 UR[0..4]
#   240..272 FL[0..4], 280..312 FR[0..4]
#   320..352 result F[0..4]
#   360 hybrid, 368 tiny, 376 qs, 384 ps, 392 S (scratch)

        .text

# ---------------------------------------------------------------------------
# TINYCHK off: if 0 < state[off] < tiny, jump to .Lzero
# ---------------------------------------------------------------------------
        .macro TINYCHK off
        movsd \off(%rsp), %xmm1
        xorpd %xmm2, %xmm2
        ucomisd %xmm2, %xmm1
        jbe 1f
        movsd 368(%rsp), %xmm3
        ucomisd %xmm1, %xmm3
        ja .Lzero
1:
        .endm

# ---------------------------------------------------------------------------
# ENERGY b, dst: dst = 0.5*rho*(u^2+v^2+w^2) + re   (b = state base offset)
# ---------------------------------------------------------------------------
        .macro ENERGY b, dst
        movsd \b+8(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        movsd \b+16(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd \b+24(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd \b(%rsp), %xmm0
        mulsd .Lhalf(%rip), %xmm0
        addsd \b+48(%rsp), %xmm0
        movsd %xmm0, \dst(%rsp)
        .endm

# ---------------------------------------------------------------------------
# SIDE b, ub, fb, eo: store U_K (at ub) and F_K (at fb) for side K.
#   b  = state base offset, eo = energy slot offset
# ---------------------------------------------------------------------------
        .macro SIDE b, ub, fb, eo
        movsd \b(%rsp), %xmm0          # rho
        movsd \b+8(%rsp), %xmm1        # u
        movsd \b+16(%rsp), %xmm4       # v
        movsd \b+24(%rsp), %xmm8       # w
        movsd %xmm0, \ub(%rsp)         # U0 = rho
        movapd %xmm0, %xmm5
        mulsd %xmm1, %xmm5             # rho*u
        movsd %xmm5, \ub+8(%rsp)       # U1 = rho*u
        movsd %xmm5, \fb(%rsp)         # F0 = rho*u
        movapd %xmm5, %xmm6
        mulsd %xmm1, %xmm6             # rho*u*u
        addsd \b+32(%rsp), %xmm6       # + p
        movsd %xmm6, \fb+8(%rsp)       # F1
        movapd %xmm0, %xmm6
        mulsd %xmm4, %xmm6             # rho*v
        movsd %xmm6, \ub+16(%rsp)      # U2
        movapd %xmm5, %xmm6
        mulsd %xmm4, %xmm6             # rho*u*v
        movsd %xmm6, \fb+16(%rsp)      # F2
        movapd %xmm0, %xmm6
        mulsd %xmm8, %xmm6             # rho*w
        movsd %xmm6, \ub+24(%rsp)      # U3
        movapd %xmm5, %xmm6
        mulsd %xmm8, %xmm6             # rho*u*w
        movsd %xmm6, \fb+24(%rsp)      # F3
        movsd \eo(%rsp), %xmm7         # E
        movsd %xmm7, \ub+32(%rsp)      # U4 = E
        addsd \b+32(%rsp), %xmm7       # E + p
        mulsd %xmm1, %xmm7             # (E + p)*u
        movsd %xmm7, \fb+32(%rsp)      # F4
        .endm

# ---------------------------------------------------------------------------
# HLLE_C fl, fr, ul, ur, dst
#   dst = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
#   Expects SL in xmm13, SR in xmm14, SR*SL in xmm15.
# ---------------------------------------------------------------------------
        .macro HLLE_C fl, fr, ul, ur, dst
        movsd \fl(%rsp), %xmm0
        mulsd %xmm14, %xmm0            # SR*FL
        movsd \fr(%rsp), %xmm1
        mulsd %xmm13, %xmm1            # SL*FR
        subsd %xmm1, %xmm0             # SR*FL - SL*FR
        movsd \ur(%rsp), %xmm2
        subsd \ul(%rsp), %xmm2         # UR - UL
        mulsd %xmm15, %xmm2            # SR*SL*(UR-UL)
        addsd %xmm2, %xmm0
        movapd %xmm14, %xmm3
        subsd %xmm13, %xmm3            # SR - SL
        divsd %xmm3, %xmm0
        movsd %xmm0, \dst(%rsp)
        .endm

# ---------------------------------------------------------------------------
# HLLC_K b, eo, ub, fb
#   Uses S from slot 392, qs from 376, ps from 384.
#   F = F_K + S*(Us - U_K), stored to 320..352.
# ---------------------------------------------------------------------------
        .macro HLLC_K b, eo, ub, fb
        movsd 392(%rsp), %xmm10
        subsd 376(%rsp), %xmm10        # d = S - qs
        movsd 392(%rsp), %xmm11
        subsd \b+8(%rsp), %xmm11       # S - uK
        movsd \b(%rsp), %xmm12         # rhoK
        mulsd %xmm11, %xmm12           # rhoK*(S-uK)
        divsd %xmm10, %xmm12           # r = rhoK*(S-uK)/d
        movapd %xmm12, %xmm0           # Us0
        movapd %xmm12, %xmm1
        mulsd 376(%rsp), %xmm1         # Us1 = r*qs
        movapd %xmm12, %xmm2
        mulsd \b+16(%rsp), %xmm2       # Us2 = r*vK
        movapd %xmm12, %xmm3
        mulsd \b+24(%rsp), %xmm3       # Us3 = r*wK
        movsd \eo(%rsp), %xmm4         # EK
        mulsd %xmm11, %xmm4            # EK*(S-uK)
        divsd %xmm10, %xmm4            # EK*(S-uK)/d
        movsd 384(%rsp), %xmm5         # ps
        mulsd 376(%rsp), %xmm5         # ps*qs
        movsd \b+32(%rsp), %xmm6       # pK
        mulsd \b+8(%rsp), %xmm6        # pK*uK
        subsd %xmm6, %xmm5             # ps*qs - pK*uK
        divsd %xmm10, %xmm5            # /d
        addsd %xmm5, %xmm4             # Us4
        movsd 392(%rsp), %xmm6         # S
        # component 0
        movapd %xmm0, %xmm7
        subsd \ub(%rsp), %xmm7
        mulsd %xmm6, %xmm7
        addsd \fb(%rsp), %xmm7
        movsd %xmm7, 320(%rsp)
        # component 1
        movapd %xmm1, %xmm7
        subsd \ub+8(%rsp), %xmm7
        mulsd %xmm6, %xmm7
        addsd \fb+8(%rsp), %xmm7
        movsd %xmm7, 328(%rsp)
        # component 2
        movapd %xmm2, %xmm7
        subsd \ub+16(%rsp), %xmm7
        mulsd %xmm6, %xmm7
        addsd \fb+16(%rsp), %xmm7
        movsd %xmm7, 336(%rsp)
        # component 3
        movapd %xmm3, %xmm7
        subsd \ub+24(%rsp), %xmm7
        mulsd %xmm6, %xmm7
        addsd \fb+24(%rsp), %xmm7
        movsd %xmm7, 344(%rsp)
        # component 4
        movapd %xmm4, %xmm7
        subsd \ub+32(%rsp), %xmm7
        mulsd %xmm6, %xmm7
        addsd \fb+32(%rsp), %xmm7
        movsd %xmm7, 352(%rsp)
        .endm

# ---------------------------------------------------------------------------
# COPY5 s: copy 5 doubles from s(%rsp) to 320(%rsp)
# ---------------------------------------------------------------------------
        .macro COPY5 s
        movsd \s(%rsp), %xmm0
        movsd %xmm0, 320(%rsp)
        movsd \s+8(%rsp), %xmm0
        movsd %xmm0, 328(%rsp)
        movsd \s+16(%rsp), %xmm0
        movsd %xmm0, 336(%rsp)
        movsd \s+24(%rsp), %xmm0
        movsd %xmm0, 344(%rsp)
        movsd \s+32(%rsp), %xmm0
        movsd %xmm0, 352(%rsp)
        .endm

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------
        .globl spark_riemann
        .type spark_riemann, @function
spark_riemann:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15
        sub $448, %rsp

        mov %rdi, %r12                 # n
        mov %rsi, %r13                 # qm
        mov %rdx, %r14                 # qp
        mov %rcx, %r15                 # shock
        mov %r9, %rbp                  # flux
        mov %r8, 360(%rsp)             # hybrid
        movsd %xmm0, 368(%rsp)         # tiny
        xor %ebx, %ebx                 # f = 0

.Lface:
        cmp %r12, %rbx
        jg .Ldone

        imul $56, %rbx, %rax           # 56*f bytes
        lea (%r14,%rax), %r10          # qp: cell f-1 (left state)
        lea 56(%r13,%rax), %r11        # qm: cell f   (right state)

        xor %ecx, %ecx
.Lload:
        movsd (%r10,%rcx,8), %xmm0
        movsd %xmm0, (%rsp,%rcx,8)
        movsd (%r11,%rcx,8), %xmm0
        movsd %xmm0, 56(%rsp,%rcx,8)
        inc %rcx
        cmp $7, %rcx
        jb .Lload

        # tiny check: rho_L, rho_R, p_L, p_R
        TINYCHK 0
        TINYCHK 56
        TINYCHK 32
        TINYCHK 88

        # c_L = sqrt(gamma_L*p_L/rho_L)
        movsd 40(%rsp), %xmm0
        mulsd 32(%rsp), %xmm0
        divsd 0(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, 112(%rsp)

        # c_R = sqrt(gamma_R*p_R/rho_R)
        movsd 96(%rsp), %xmm0
        mulsd 88(%rsp), %xmm0
        divsd 56(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, 120(%rsp)

        # SL = min(uL - cL, uR - cR)
        movsd 8(%rsp), %xmm0
        subsd 112(%rsp), %xmm0
        movsd 64(%rsp), %xmm1
        subsd 120(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, 128(%rsp)

        # SR = max(uL + cL, uR + cR)
        movsd 8(%rsp), %xmm0
        addsd 112(%rsp), %xmm0
        movsd 64(%rsp), %xmm1
        addsd 120(%rsp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, 136(%rsp)

        # energies
        ENERGY 0, 144
        ENERGY 56, 152

        # U and F for both sides
        SIDE 0, 160, 240, 144
        SIDE 56, 200, 280, 152

        # choose solver
        cmpq $0, 360(%rsp)
        je .Lhllc
        mov (%r15,%rbx,8), %rax        # shock[f]   (cell f-1)
        or 8(%r15,%rbx,8), %rax        # shock[f+1] (cell f)
        je .Lhllc

# ----------------------------- HLLE -----------------------------------------
.Lhlle:
        movsd 128(%rsp), %xmm13        # SL
        movsd 136(%rsp), %xmm14        # SR
        movapd %xmm13, %xmm15
        mulsd %xmm14, %xmm15           # SR*SL
        xorpd %xmm0, %xmm0
        ucomisd %xmm0, %xmm13          # SL > 0 ?
        ja .Lcopy_L
        ucomisd %xmm14, %xmm0          # 0 > SR ?
        ja .Lcopy_R
        HLLE_C 240, 280, 160, 200, 320
        HLLE_C 248, 288, 168, 208, 328
        HLLE_C 256, 296, 176, 216, 336
        HLLE_C 264, 304, 184, 224, 344
        HLLE_C 272, 312, 192, 232, 352
        jmp .Lstore

# ----------------------------- HLLC -----------------------------------------
.Lhllc:
        xorpd %xmm0, %xmm0
        movsd 128(%rsp), %xmm13        # SL
        ucomisd %xmm0, %xmm13          # SL >= 0 ?
        jae .Lcopy_L

        # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR)
        #    / (rhoR*(SR-uR) - rhoL*(SL-uL))
        movsd 136(%rsp), %xmm2        # SR
        subsd 64(%rsp), %xmm2         # SR - uR
        movsd 56(%rsp), %xmm3         # rhoR
        mulsd %xmm2, %xmm3            # A = rhoR*(SR-uR)
        movapd %xmm3, %xmm4
        mulsd 64(%rsp), %xmm4         # A*uR
        movsd 128(%rsp), %xmm5        # SL
        subsd 8(%rsp), %xmm5          # SL - uL
        movsd 0(%rsp), %xmm6          # rhoL
        mulsd %xmm5, %xmm6            # B = rhoL*(SL-uL)
        movapd %xmm6, %xmm7
        mulsd 8(%rsp), %xmm7          # B*uL
        subsd %xmm7, %xmm4            # A*uR - B*uL
        addsd 32(%rsp), %xmm4         # + pL
        subsd 88(%rsp), %xmm4         # - pR
        subsd %xmm6, %xmm3            # den = A - B
        divsd %xmm3, %xmm4            # qs

        # ps = B*(qs - uL) + pL
        movapd %xmm4, %xmm8
        subsd 8(%rsp), %xmm8          # qs - uL
        mulsd %xmm6, %xmm8
        addsd 32(%rsp), %xmm8         # ps

        movsd %xmm4, 376(%rsp)        # qs
        movsd %xmm8, 384(%rsp)        # ps

        xorpd %xmm0, %xmm0
        ucomisd %xmm0, %xmm4          # qs < 0 ?
        jb .Lqs_neg

        # K = L, S = SL
        movsd 128(%rsp), %xmm0
        movsd %xmm0, 392(%rsp)
        HLLC_K 0, 144, 160, 240
        jmp .Lstore

.Lqs_neg:
        movsd 136(%rsp), %xmm14       # SR
        xorpd %xmm0, %xmm0
        ucomisd %xmm0, %xmm14         # SR < 0 ?
        jb .Lcopy_R

        # K = R, S = SR
        movsd 136(%rsp), %xmm0
        movsd %xmm0, 392(%rsp)
        HLLC_K 56, 152, 200, 280
        jmp .Lstore

# ----------------------------- copies / zero --------------------------------
.Lcopy_L:
        COPY5 240
        jmp .Lstore

.Lcopy_R:
        COPY5 280
        jmp .Lstore

.Lzero:
        xorpd %xmm0, %xmm0
        movsd %xmm0, 320(%rsp)
        movsd %xmm0, 328(%rsp)
        movsd %xmm0, 336(%rsp)
        movsd %xmm0, 344(%rsp)
        movsd %xmm0, 352(%rsp)
        # fall through

# ----------------------------- store flux[5f..5f+4] -------------------------
.Lstore:
        lea (%rbx,%rbx,4), %rax        # 5*f
        movsd 320(%rsp), %xmm0
        movsd %xmm0, (%rbp,%rax,8)
        movsd 328(%rsp), %xmm0
        movsd %xmm0, 8(%rbp,%rax,8)
        movsd 336(%rsp), %xmm0
        movsd %xmm0, 16(%rbp,%rax,8)
        movsd 344(%rsp), %xmm0
        movsd %xmm0, 24(%rbp,%rax,8)
        movsd 352(%rsp), %xmm0
        movsd %xmm0, 32(%rbp,%rax,8)

        inc %rbx
        jmp .Lface

.Ldone:
        add $448, %rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret

        .size spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits

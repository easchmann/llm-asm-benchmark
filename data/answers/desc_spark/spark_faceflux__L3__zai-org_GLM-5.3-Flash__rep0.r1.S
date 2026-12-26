# spark_faceflux -- x86-64, GNU assembler, AT&T syntax, System V ABI.
# AVX (scalar double) implementation; no AVX-512; no external calls.
#
# Frame map (offsets from rsp after prologue):
#    0..55   : face-f left state  = right-face value of cell f-1
#              (rho, u, v, w, p, gamma, e) at +0,+8,+16,+24,+32,+40,+48
#   56..111  : face-f right state = left-face value of cell f
#   112      : flattening coefficient of cell f-1
#   120      : flattening coefficient of cell f
#   128..175 : scratch (WENO candidates / Riemann temps:
#              128 EL, 136 ER, 144 cL, 152 cR, 160 qs, 168 ps)

        .section .rodata
        .align 32
LC_abs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
LC_zero:    .double 0.0
LC_one:     .double 1.0
LC_half:    .double 0.5
LC_qtr:     .double 0.25
LC_13_12:   .double 1.0833333333333333
LC_sixth:   .double 0.16666666666666666
LC_5v:      .double 5.0
LC_7v:      .double 7.0
LC_11v:     .double 11.0
LC_w1:      .double 0.1
LC_w2:      .double 0.6
LC_w3:      .double 0.3
LC_0p85:    .double 0.85
LC_0p75:    .double 0.75
LC_0p10:    .double 0.10
LC_0p50:    .double 0.50
LC_e99:     .double 1e-99
LC_1em36:   .double 1e-36

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

# ---------------------------------------------------------------------
# RECON coefslot, storebase, sel
#  rdi = base of cell c in q (7 doubles).  For each of the 7 variables
#  (r8 = 0..48 step 8) computes the WENO-Z face values, applies the
#  cell's flattening coefficient (\coefslot), the TVD limiter and the
#  density/pressure floors, then stores ONE face state:
#    sel=0: mixed right-face value (xmm5) -> \storebase(%rsp,%r8,1)
#    sel=1: mixed left-face value  (xmm7) -> \storebase(%rsp,%r8,1)
#  Clobbers r8, xmm0-7, xmm12-15.  Preserves rdi, rax.
# ---------------------------------------------------------------------
.macro RECON coefslot, storebase, sel
        xor     %r8d, %r8d
.Lvloop\@:
        vmovsd  -112(%rdi,%r8,1), %xmm0         # s0
        vmovsd  -56(%rdi,%r8,1), %xmm1          # s1
        vmovsd  (%rdi,%r8,1), %xmm2             # s2
        vmovsd  56(%rdi,%r8,1), %xmm3           # s3
        vmovsd  112(%rdi,%r8,1), %xmm4          # s4
        # b1 = 13/12 (s0-2 s1+s2)^2 + 1/4 (s0-4 s1+3 s2)^2
        vaddsd  %xmm1, %xmm1, %xmm5             # 2 s1
        vsubsd  %xmm5, %xmm0, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  LC_13_12(%rip), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm5, %xmm7             # 4 s1
        vaddsd  %xmm2, %xmm2, %xmm15            # 2 s2
        vaddsd  %xmm2, %xmm15, %xmm15           # 3 s2
        vsubsd  %xmm7, %xmm0, %xmm7
        vaddsd  %xmm15, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  LC_qtr(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm12            # b1
        # b2 = 13/12 (s1-2 s2+s3)^2 + 1/4 (s1-s3)^2
        vaddsd  %xmm2, %xmm2, %xmm5             # 2 s2
        vsubsd  %xmm5, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  LC_13_12(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  LC_qtr(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm13            # b2
        # b3 = 13/12 (s2-2 s3+s4)^2 + 1/4 (3 s2-4 s3+s4)^2
        vaddsd  %xmm3, %xmm3, %xmm5             # 2 s3
        vsubsd  %xmm5, %xmm2, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  LC_13_12(%rip), %xmm6, %xmm6
        vaddsd  %xmm2, %xmm2, %xmm7             # 2 s2
        vaddsd  %xmm2, %xmm7, %xmm7             # 3 s2
        vaddsd  %xmm5, %xmm5, %xmm15            # 4 s3
        vsubsd  %xmm15, %xmm7, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  LC_qtr(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm14            # b3
        # tau = |b1-b3|;  c_k = 1 + tau/(b_k + 1e-36)
        vsubsd  %xmm14, %xmm12, %xmm5
        vandpd  LC_abs(%rip), %xmm5, %xmm5      # tau
        vaddsd  LC_1em36(%rip), %xmm12, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm6
        vaddsd  LC_one(%rip), %xmm6, %xmm12     # c1
        vaddsd  LC_1em36(%rip), %xmm13, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm6
        vaddsd  LC_one(%rip), %xmm6, %xmm13     # c2
        vaddsd  LC_1em36(%rip), %xmm14, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm6
        vaddsd  LC_one(%rip), %xmm6, %xmm14     # c3
        # right-face candidates
        vaddsd  %xmm0, %xmm0, %xmm5             # 2 s0
        vmulsd  LC_7v(%rip), %xmm1, %xmm6       # 7 s1
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  LC_11v(%rip), %xmm2, %xmm6      # 11 s2
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  LC_sixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 128(%rsp)
        vmulsd  LC_5v(%rip), %xmm2, %xmm5       # 5 s2
        vsubsd  %xmm1, %xmm5, %xmm5             # - s1
        vaddsd  %xmm3, %xmm3, %xmm6             # 2 s3
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  LC_sixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 136(%rsp)
        vaddsd  %xmm2, %xmm2, %xmm5             # 2 s2
        vmulsd  LC_5v(%rip), %xmm3, %xmm6       # 5 s3
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5             # - s4
        vmulsd  LC_sixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 144(%rsp)
        # left-face candidates
        vmulsd  LC_5v(%rip), %xmm1, %xmm5       # 5 s1
        vsubsd  %xmm0, %xmm5, %xmm5             # - s0
        vaddsd  %xmm2, %xmm2, %xmm6             # 2 s2
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  LC_sixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 152(%rsp)
        vaddsd  %xmm1, %xmm1, %xmm5             # 2 s1
        vmulsd  LC_5v(%rip), %xmm2, %xmm6       # 5 s2
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5             # - s3
        vmulsd  LC_sixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 160(%rsp)
        vmulsd  LC_11v(%rip), %xmm2, %xmm5      # 11 s2
        vmulsd  LC_7v(%rip), %xmm3, %xmm6       # 7 s3
        vsubsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm4, %xmm6             # 2 s4
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  LC_sixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 168(%rsp)
        # weight sum (same for both faces)
        vmulsd  LC_w1(%rip), %xmm12, %xmm5      # 0.1 c1
        vmulsd  LC_w2(%rip), %xmm13, %xmm6      # 0.6 c2
        vaddsd  %xmm6, %xmm5, %xmm15
        vmulsd  LC_w3(%rip), %xmm14, %xmm6      # 0.3 c3
        vaddsd  %xmm6, %xmm15, %xmm15
        # right-face value (weights 0.1 c1, 0.6 c2, 0.3 c3)
        vmovsd  128(%rsp), %xmm5
        vmulsd  %xmm12, %xmm5, %xmm5
        vmulsd  LC_w1(%rip), %xmm5, %xmm5
        vmovsd  136(%rsp), %xmm6
        vmulsd  %xmm13, %xmm6, %xmm6
        vmulsd  LC_w2(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  144(%rsp), %xmm6
        vmulsd  %xmm14, %xmm6, %xmm6
        vmulsd  LC_w3(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vdivsd  %xmm15, %xmm5, %xmm5
        vmulsd  \coefslot(%rsp), %xmm5, %xmm5   # * coeff
        vmovsd  LC_one(%rip), %xmm6
        vsubsd  \coefslot(%rsp), %xmm6, %xmm6   # 1 - coeff
        vmulsd  %xmm2, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5             # mixed right
        # left-face value (weights 0.3 c1, 0.6 c2, 0.1 c3)
        vmovsd  152(%rsp), %xmm7
        vmulsd  %xmm12, %xmm7, %xmm7
        vmulsd  LC_w3(%rip), %xmm7, %xmm7
        vmovsd  160(%rsp), %xmm6
        vmulsd  %xmm13, %xmm6, %xmm6
        vmulsd  LC_w2(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  168(%rsp), %xmm6
        vmulsd  %xmm14, %xmm6, %xmm6
        vmulsd  LC_w1(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vdivsd  %xmm15, %xmm7, %xmm7
        vmulsd  \coefslot(%rsp), %xmm7, %xmm7
        vmovsd  LC_one(%rip), %xmm6
        vsubsd  \coefslot(%rsp), %xmm6, %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7             # mixed left
        # limiter: (right-s2)*(s2-left) <= 0 -> both = s2
        vsubsd  %xmm2, %xmm5, %xmm6             # right - s2
        vsubsd  %xmm7, %xmm2, %xmm15            # s2 - left
        vmulsd  %xmm15, %xmm6, %xmm6
        comisd  LC_zero(%rip), %xmm6
        ja      .Lnolim\@
        vmovsd  %xmm2, %xmm2, %xmm5
        vmovsd  %xmm2, %xmm2, %xmm7
.Lnolim\@:
        # floors
        test    %r8, %r8
        jnz     .Lcp\@
.if \sel == 0
        vmaxsd  %xmm9, %xmm5, %xmm5             # rho >= smalldens
.else
        vmaxsd  %xmm9, %xmm7, %xmm7
.endif
.Lcp\@:
        cmp     $32, %r8
        jne     .Lst\@
.if \sel == 0
        vmaxsd  %xmm10, %xmm5, %xmm5            # p >= smallpres
.else
        vmaxsd  %xmm10, %xmm7, %xmm7
.endif
.Lst\@:
.if \sel == 0
        vmovsd  %xmm5, \storebase(%rsp,%r8,1)
.else
        vmovsd  %xmm7, \storebase(%rsp,%r8,1)
.endif
        add     $8, %r8
        cmp     $56, %r8
        jb      .Lvloop\@
.endm

        .align 16
spark_faceflux:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $200, %rsp

        mov     %rdi, %r12              # n
        mov     %rsi, %r13              # q
        mov     %rdx, %r14              # shock
        mov     %rcx, %r15              # hybrid
        mov     %r8, %r11               # flux (current face)
        vmovapd %xmm0, %xmm8            # tiny
        vmovapd %xmm1, %xmm9            # smalldens
        vmovapd %xmm2, %xmm10           # smallpres
        vmovapd %xmm3, %xmm11           # cvisc

        xor     %ebx, %ebx              # f = 0
.Lfaceloop:
# ---------------- step 1: flattening coefficients ----------------
        lea     112(%rsp), %rsi         # store pointer
        lea     -1(%rbx), %rbp          # c = f-1
.Lcoefc:
        vmovsd  LC_one(%rip), %xmm7     # coeff = 1
        lea     -1(%rbp), %rax          # j = c-1
        mov     $3, %r10d
.Lcoefj:
        imul    $56, %rax, %rdi
        add     %r13, %rdi
        add     $224, %rdi              # rdi = cell j base
        vmovsd  88(%rdi), %xmm5         # p[j+1]
        vsubsd  -24(%rdi), %xmm5, %xmm5 # - p[j-1]
        vandpd  LC_abs(%rip), %xmm5, %xmm5      # d
        vmovsd  144(%rdi), %xmm0        # p[j+2]
        vsubsd  -80(%rdi), %xmm0, %xmm0 # - p[j-2]
        vandpd  LC_abs(%rip), %xmm0, %xmm0
        vmaxsd  LC_e99(%rip), %xmm0, %xmm0
        vdivsd  %xmm0, %xmm5, %xmm1     # beta
        vmovsd  40(%rdi), %xmm2         # gamma_j
        vmulsd  32(%rdi), %xmm2, %xmm2  # * p_j
        vdivsd  %xmm2, %xmm5, %xmm3     # z
        vmovsd  64(%rdi), %xmm4         # u[j+1]
        comisd  -48(%rdi), %xmm4        # u[j+1] vs u[j-1]
        jae     .Lcoefone
        vmovsd  LC_0p85(%rip), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4     # 0.85 - beta
        vdivsd  LC_0p10(%rip), %xmm4, %xmm4
        vmaxsd  LC_zero(%rip), %xmm4, %xmm4
        vminsd  LC_one(%rip), %xmm4, %xmm4
        vmovsd  LC_0p75(%rip), %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6     # 0.75 - z
        vdivsd  LC_0p50(%rip), %xmm6, %xmm6
        vminsd  LC_one(%rip), %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm4, %xmm4
        jmp     .Lcoefmin
.Lcoefone:
        vmovsd  LC_one(%rip), %xmm4
.Lcoefmin:
        vminsd  %xmm4, %xmm7, %xmm7
        inc     %rax
        dec     %r10
        jnz     .Lcoefj
        vmovsd  %xmm7, (%rsi)
        add     $8, %rsi
        inc     %rbp
        cmp     %rbx, %rbp
        jle     .Lcoefc

# ---------------- step 2: reconstruction ----------------
        mov     %rbx, %rax
        imul    $56, %rax, %rax         # byte offset 56*f
        lea     168(%r13,%rax,1), %rdi  # cell f-1
        RECON   112, 0, 0               # right-face state -> 0(%rsp)
        lea     224(%r13,%rax,1), %rdi  # cell f
        RECON   120, 56, 1              # left-face state -> 56(%rsp)

# ---------------- step 3: tiny check ----------------
        vmovsd  (%rsp), %xmm0           # rhoL
        comisd  LC_zero(%rip), %xmm0
        jbe     .Lzc1
        comisd  %xmm8, %xmm0
        jb      .Lzeroflux
.Lzc1:
        vmovsd  56(%rsp), %xmm0         # rhoR
        comisd  LC_zero(%rip), %xmm0
        jbe     .Lzc2
        comisd  %xmm8, %xmm0
        jb      .Lzeroflux
.Lzc2:
        vmovsd  32(%rsp), %xmm0         # pL
        comisd  LC_zero(%rip), %xmm0
        jbe     .Lzc3
        comisd  %xmm8, %xmm0
        jb      .Lzeroflux
.Lzc3:
        vmovsd  88(%rsp), %xmm0         # pR
        comisd  LC_zero(%rip), %xmm0
        jbe     .Lzc4
        comisd  %xmm8, %xmm0
        jb      .Lzeroflux
.Lzc4:
        # sound speeds
        vmovsd  40(%rsp), %xmm0         # gL
        vmulsd  32(%rsp), %xmm0, %xmm0
        vdivsd  (%rsp), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 144(%rsp)        # cL
        vmovsd  96(%rsp), %xmm0         # gR
        vmulsd  88(%rsp), %xmm0, %xmm0
        vdivsd  56(%rsp), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 152(%rsp)        # cR
        # total energies
        vmovsd  8(%rsp), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vmovsd  16(%rsp), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  24(%rsp), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  (%rsp), %xmm0, %xmm0
        vmulsd  LC_half(%rip), %xmm0, %xmm0
        vaddsd  48(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 128(%rsp)        # EL
        vmovsd  64(%rsp), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vmovsd  72(%rsp), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  80(%rsp), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  56(%rsp), %xmm0, %xmm0
        vmulsd  LC_half(%rip), %xmm0, %xmm0
        vaddsd  104(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 136(%rsp)        # ER
        # SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
        vmovsd  8(%rsp), %xmm2          # uL
        vsubsd  144(%rsp), %xmm2, %xmm3 # uL - cL
        vmovsd  64(%rsp), %xmm4         # uR
        vsubsd  152(%rsp), %xmm4, %xmm5 # uR - cR
        vminsd  %xmm5, %xmm3, %xmm6     # SL
        vaddsd  144(%rsp), %xmm2, %xmm7 # uL + cL
        vaddsd  152(%rsp), %xmm4, %xmm5 # uR + cR
        vmaxsd  %xmm5, %xmm7, %xmm7     # SR
        # hybrid + shock flags?
        test    %r15, %r15
        jz      .Lriemann
        mov     %rbx, %rax
        shl     $3, %rax
        cmpq    $0, (%r14,%rax,1)       # shock[f]  (flag of cell f-1)
        jne     .Lhyb
        cmpq    $0, 8(%r14,%rax,1)      # shock[f+1] (flag of cell f)
        jne     .Lhyb
.Lriemann:
        comisd  LC_zero(%rip), %xmm6
        jae     .LfluxL                 # SL >= 0 -> left flux
        # qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
        #       / (rhoR (SR-uR) - rhoL (SL-uL))
        vmovsd  56(%rsp), %xmm0         # rhoR
        vsubsd  64(%rsp), %xmm7, %xmm1  # SR - uR
        vmulsd  64(%rsp), %xmm0, %xmm2  # rhoR*uR
        vmulsd  %xmm1, %xmm2, %xmm3     # rhoR*uR*(SR-uR)
        vmulsd  %xmm1, %xmm0, %xmm2     # rhoR*(SR-uR)
        vmovsd  (%rsp), %xmm4           # rhoL
        vsubsd  8(%rsp), %xmm6, %xmm5   # SL - uL
        vmulsd  8(%rsp), %xmm4, %xmm12  # rhoL*uL
        vmulsd  %xmm5, %xmm12, %xmm13   # rhoL*uL*(SL-uL)
        vsubsd  %xmm13, %xmm3, %xmm3
        vaddsd  32(%rsp), %xmm3, %xmm3
        vsubsd  88(%rsp), %xmm3, %xmm3  # numerator
        vmulsd  %xmm5, %xmm4, %xmm14    # rhoL*(SL-uL)
        vsubsd  %xmm14, %xmm2, %xmm2    # denominator
        vdivsd  %xmm2, %xmm3, %xmm3     # qs
        # ps = rhoL (SL-uL) (qs-uL) + pL
        vsubsd  8(%rsp), %xmm3, %xmm2   # qs - uL
        vmulsd  %xmm2, %xmm14, %xmm14
        vaddsd  32(%rsp), %xmm14, %xmm14
        vmovsd  %xmm3, 160(%rsp)        # qs
        vmovsd  %xmm14, 168(%rsp)       # ps
        comisd  LC_zero(%rip), %xmm3
        jae     .LhsL                   # qs >= 0 -> left star
        comisd  LC_zero(%rip), %xmm7
        jae     .LhsR                   # SR >= 0 -> right star
        jmp     .LfluxR                 # SR < 0 -> right flux
.Lhyb:
        comisd  LC_zero(%rip), %xmm6
        ja      .LfluxL                 # SL > 0 -> left flux
        comisd  LC_zero(%rip), %xmm7
        jb      .LfluxR                 # SR < 0 -> right flux
        # HLL: (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL)
        vmulsd  %xmm6, %xmm7, %xmm0     # SR*SL
        vsubsd  %xmm6, %xmm7, %xmm1     # SR - SL
        # component 0
        vmovsd  (%rsp), %xmm2           # rhoL
        vmovsd  56(%rsp), %xmm4         # rhoR
        vmulsd  8(%rsp), %xmm2, %xmm3   # FL0
        vmulsd  64(%rsp), %xmm4, %xmm5  # FR0
        vmulsd  %xmm7, %xmm3, %xmm3
        vmulsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm3, %xmm3
        vsubsd  %xmm2, %xmm4, %xmm5     # UR0-UL0 = rhoR - rhoL
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vdivsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11)
        # component 1
        vmulsd  8(%rsp), %xmm2, %xmm2   # UL1 = rhoL*uL
        vmulsd  64(%rsp), %xmm4, %xmm12 # UR1 = rhoR*uR
        vmulsd  8(%rsp), %xmm2, %xmm3
        vaddsd  32(%rsp), %xmm3, %xmm3  # FL1
        vmulsd  64(%rsp), %xmm12, %xmm5
        vaddsd  88(%rsp), %xmm5, %xmm5  # FR1
        vmulsd  %xmm7, %xmm3, %xmm3
        vmulsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm3, %xmm3
        vsubsd  %xmm2, %xmm12, %xmm5    # UR1-UL1
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vdivsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, 8(%r11)
        # component 2
        vmovsd  (%rsp), %xmm2           # rhoL
        vmulsd  16(%rsp), %xmm2, %xmm5  # UL2 = rhoL*vL
        vmulsd  8(%rsp), %xmm5, %xmm3   # FL2
        vmovsd  56(%rsp), %xmm4         # rhoR
        vmulsd  72(%rsp), %xmm4, %xmm12 # UR2 = rhoR*vR
        vmulsd  64(%rsp), %xmm12, %xmm4 # FR2
        vmulsd  %xmm7, %xmm3, %xmm3
        vmulsd  %xmm6, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm5, %xmm12, %xmm5    # UR2-UL2 = rhoR vR - rhoL vL
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vdivsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, 16(%r11)
        # component 3
        vmovsd  (%rsp), %xmm2           # rhoL
        vmulsd  24(%rsp), %xmm2, %xmm5  # UL3 = rhoL*wL
        vmulsd  8(%rsp), %xmm5, %xmm3   # FL3
        vmovsd  56(%rsp), %xmm4         # rhoR
        vmulsd  80(%rsp), %xmm4, %xmm12 # UR3 = rhoR*wR
        vmulsd  64(%rsp), %xmm12, %xmm4 # FR3
        vmulsd  %xmm7, %xmm3, %xmm3
        vmulsd  %xmm6, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm5, %xmm12, %xmm5    # UR3-UL3 = rhoR wR - rhoL wL
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vdivsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, 24(%r11)
        # component 4
        vmovsd  128(%rsp), %xmm2        # EL
        vaddsd  32(%rsp), %xmm2, %xmm3
        vmulsd  8(%rsp), %xmm3, %xmm3   # FL4
        vmovsd  136(%rsp), %xmm4        # ER
        vaddsd  88(%rsp), %xmm4, %xmm5
        vmulsd  64(%rsp), %xmm5, %xmm5  # FR4
        vmulsd  %xmm7, %xmm3, %xmm3
        vmulsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm5, %xmm3, %xmm3
        vsubsd  %xmm2, %xmm4, %xmm5     # ER - EL
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vdivsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, 32(%r11)
        jmp     .Lvisc
.LhsL:
        lea     (%rsp), %rdi            # left state
        vmovsd  %xmm6, %xmm6, %xmm5     # S = SL
        vmovsd  128(%rsp), %xmm15       # E
        jmp     .Lstar
.LhsR:
        lea     56(%rsp), %rdi          # right state
        vmovsd  %xmm7, %xmm7, %xmm5     # S = SR
        vmovsd  136(%rsp), %xmm15       # E
.Lstar:
        # r = (S-u)/(S-qs)
        vmovsd  8(%rdi), %xmm0          # u
        vsubsd  %xmm0, %xmm5, %xmm1     # S - u
        vsubsd  160(%rsp), %xmm5, %xmm12 # S - qs
        vdivsd  %xmm12, %xmm1, %xmm2    # r
        vsubsd  LC_one(%rip), %xmm2, %xmm3 # r-1
        vmovsd  (%rdi), %xmm4           # rho
        vmulsd  %xmm0, %xmm4, %xmm13    # rho*u  (= F0)
        vmulsd  %xmm3, %xmm4, %xmm6     # rho*(r-1)  (star0 - U0)
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm13, %xmm6
        vmovsd  %xmm6, (%r11)           # flux0
        vmulsd  %xmm2, %xmm4, %xmm6     # rho*r
        vmulsd  160(%rsp), %xmm6, %xmm6 # rho*r*qs
        vsubsd  %xmm13, %xmm6, %xmm6    # star1 - U1
        vmulsd  %xmm0, %xmm13, %xmm14   # rho*u*u
        vaddsd  32(%rdi), %xmm14, %xmm14 # F1
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm14, %xmm14
        vmovsd  %xmm14, 8(%r11)         # flux1
        vmovsd  16(%rdi), %xmm6         # v
        vmulsd  %xmm6, %xmm4, %xmm14    # rho*v = U2
        vmulsd  %xmm0, %xmm14, %xmm7    # F2
        vmulsd  %xmm3, %xmm14, %xmm6    # U2*(r-1)
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, 16(%r11)         # flux2
        vmovsd  24(%rdi), %xmm6         # w
        vmulsd  %xmm6, %xmm4, %xmm14    # rho*w = U3
        vmulsd  %xmm0, %xmm14, %xmm7    # F3
        vmulsd  %xmm3, %xmm14, %xmm6    # U3*(r-1)
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, 24(%r11)         # flux3
        vmovsd  32(%rdi), %xmm6         # p
        vmovsd  168(%rsp), %xmm14       # ps
        vmulsd  160(%rsp), %xmm14, %xmm14 # ps*qs
        vmulsd  %xmm6, %xmm0, %xmm7     # p*u
        vsubsd  %xmm7, %xmm14, %xmm14   # ps*qs - p*u
        vdivsd  %xmm12, %xmm14, %xmm14  # / (S-qs)  -> C4
        vaddsd  %xmm15, %xmm6, %xmm7    # E + p
        vmulsd  %xmm0, %xmm7, %xmm7     # F4
        vmulsd  %xmm3, %xmm15, %xmm6    # E*(r-1)
        vaddsd  %xmm14, %xmm6, %xmm6    # delta4
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, 32(%r11)         # flux4
        jmp     .Lvisc
.LfluxL:
        vmovsd  (%rsp), %xmm2           # rhoL
        vmulsd  8(%rsp), %xmm2, %xmm0   # F0
        vmovsd  %xmm0, (%r11)
        vmulsd  8(%rsp), %xmm0, %xmm0
        vaddsd  32(%rsp), %xmm0, %xmm0  # F1
        vmovsd  %xmm0, 8(%r11)
        vmulsd  16(%rsp), %xmm2, %xmm0
        vmulsd  8(%rsp), %xmm0, %xmm0   # F2
        vmovsd  %xmm0, 16(%r11)
        vmulsd  24(%rsp), %xmm2, %xmm0
        vmulsd  8(%rsp), %xmm0, %xmm0   # F3
        vmovsd  %xmm0, 24(%r11)
        vmovsd  128(%rsp), %xmm0        # EL
        vaddsd  32(%rsp), %xmm0, %xmm0
        vmulsd  8(%rsp), %xmm0, %xmm0   # F4
        vmovsd  %xmm0, 32(%r11)
        jmp     .Lvisc
.LfluxR:
        vmovsd  56(%rsp), %xmm2         # rhoR
        vmulsd  64(%rsp), %xmm2, %xmm0
        vmovsd  %xmm0, (%r11)
        vmulsd  64(%rsp), %xmm0, %xmm0
        vaddsd  88(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r11)
        vmulsd  72(%rsp), %xmm2, %xmm0
        vmulsd  64(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%r11)
        vmulsd  80(%rsp), %xmm2, %xmm0
        vmulsd  64(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%r11)
        vmovsd  136(%rsp), %xmm0        # ER
        vaddsd  88(%rsp), %xmm0, %xmm0
        vmulsd  64(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%r11)
        jmp     .Lvisc
.Lzeroflux:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        vmovsd  %xmm0, 8(%r11)
        vmovsd  %xmm0, 16(%r11)
        vmovsd  %xmm0, 24(%r11)
        vmovsd  %xmm0, 32(%r11)
        # fall through to viscosity
.Lvisc:
# ---------------- step 4: viscosity ----------------
        imul    $56, %rbx, %rax         # 56*f
        vmovsd  176(%r13,%rax,1), %xmm0 # u_A
        vmovsd  232(%r13,%rax,1), %xmm1 # u_B
        vsubsd  %xmm1, %xmm0, %xmm0
        vmaxsd  LC_zero(%rip), %xmm0, %xmm0
        vmulsd  %xmm11, %xmm0, %xmm0    # nu
        # component 0
        vmovsd  168(%r13,%rax,1), %xmm2 # rhoA
        vmovsd  224(%r13,%rax,1), %xmm3 # rhoB
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  (%r11), %xmm2, %xmm2
        vmovsd  %xmm2, (%r11)
        # component 1
        vmovsd  168(%r13,%rax,1), %xmm2
        vmulsd  176(%r13,%rax,1), %xmm2, %xmm2
        vmovsd  224(%r13,%rax,1), %xmm3
        vmulsd  232(%r13,%rax,1), %xmm3, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  8(%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r11)
        # component 2
        vmovsd  168(%r13,%rax,1), %xmm2
        vmulsd  184(%r13,%rax,1), %xmm2, %xmm2
        vmovsd  224(%r13,%rax,1), %xmm3
        vmulsd  240(%r13,%rax,1), %xmm3, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  16(%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 16(%r11)
        # component 3
        vmovsd  168(%r13,%rax,1), %xmm2
        vmulsd  192(%r13,%rax,1), %xmm2, %xmm2
        vmovsd  224(%r13,%rax,1), %xmm3
        vmulsd  248(%r13,%rax,1), %xmm3, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  24(%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 24(%r11)
        # component 4
        vmovsd  176(%r13,%rax,1), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vmovsd  184(%r13,%rax,1), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  192(%r13,%rax,1), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  168(%r13,%rax,1), %xmm2, %xmm2
        vmulsd  LC_half(%rip), %xmm2, %xmm2
        vaddsd  216(%r13,%rax,1), %xmm2, %xmm2  # EA
        vmovsd  232(%r13,%rax,1), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vmovsd  240(%r13,%rax,1), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  248(%r13,%rax,1), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  224(%r13,%rax,1), %xmm3, %xmm3
        vmulsd  LC_half(%rip), %xmm3, %xmm3
        vaddsd  272(%r13,%rax,1), %xmm3, %xmm3  # EB
        vsubsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  32(%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r11)
# ---------------- next face ----------------
        add     $40, %r11
        inc     %rbx
        cmp     %r12, %rbx
        jle     .Lfaceloop

        add     $200, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
.size   spark_faceflux, .-spark_faceflux

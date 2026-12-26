# spark_riemann: per-face HLLE/HLLC Riemann fluxes (scalar SSE2, AT&T syntax)
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# Arguments: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# STATE base, uoff, foff
#   Computes U_K and F_K for the state at \base and stores them on the stack
#   at offsets \uoff (5 doubles) and \foff (5 doubles) relative to %rsp.
#   Clobbers xmm0-xmm7.
        .macro STATE base, uoff, foff
        movsd   0(\base), %xmm0             # rho
        movsd   8(\base), %xmm1             # u
        movsd   16(\base), %xmm2            # v
        movsd   24(\base), %xmm3            # w
        movsd   32(\base), %xmm4            # p
        movsd   48(\base), %xmm5            # re
        movapd  %xmm1, %xmm6
        mulsd   %xmm1, %xmm6                # u*u
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7                # v*v
        addsd   %xmm7, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   %xmm3, %xmm7                # w*w
        addsd   %xmm7, %xmm6                # u^2+v^2+w^2
        movapd  %xmm0, %xmm7
        mulsd   %xmm6, %xmm7                # rho*(u^2+v^2+w^2)
        mulsd   .Lhalf(%rip), %xmm7         # 0.5*rho*(...)
        addsd   %xmm5, %xmm7                # E = 0.5*rho*|v|^2 + re
        movsd   %xmm0, (\uoff)(%rsp)        # U[0] = rho
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6                # rho*u
        movsd   %xmm6, (\uoff+8)(%rsp)      # U[1] = rho*u
        movapd  %xmm0, %xmm5
        mulsd   %xmm2, %xmm5                # rho*v
        movsd   %xmm5, (\uoff+16)(%rsp)     # U[2]
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5                # rho*w
        movsd   %xmm5, (\uoff+24)(%rsp)     # U[3]
        movsd   %xmm7, (\uoff+32)(%rsp)     # U[4] = E
        movsd   %xmm6, (\foff)(%rsp)        # F[0] = rho*u
        movapd  %xmm6, %xmm5
        mulsd   %xmm1, %xmm5                # rho*u*u
        addsd   %xmm4, %xmm5                # + p
        movsd   %xmm5, (\foff+8)(%rsp)      # F[1]
        movapd  %xmm6, %xmm5
        mulsd   %xmm2, %xmm5                # rho*u*v
        movsd   %xmm5, (\foff+16)(%rsp)     # F[2]
        movapd  %xmm6, %xmm5
        mulsd   %xmm3, %xmm5                # rho*u*w
        movsd   %xmm5, (\foff+24)(%rsp)     # F[3]
        movapd  %xmm7, %xmm5
        addsd   %xmm4, %xmm5                # E + p
        mulsd   %xmm1, %xmm5                # (E+p)*u
        movsd   %xmm5, (\foff+32)(%rsp)     # F[4]
        .endm

# TINYCHK base, off
#   If 0 < x < tiny, jump to zero_flux.
        .macro TINYCHK base, off
        movsd   \off(\base), %xmm1
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm1                # x vs 0
        jbe     1f                          # x <= 0 (or NaN): not in range
        comisd  200(%rsp), %xmm1            # x vs tiny
        jb      zero_flux                   # x < tiny
1:
        .endm

# Stack frame (312 bytes):
#   0..39    U_L        40..79   U_R
#   80..119  F_L        120..159 F_R
#   160..199 F result   200      tiny
#   224      SL         232      SR
#   240      qs         248      ps
#   256      S          272..311 Us[5]

        .globl spark_riemann
spark_riemann:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $312, %rsp

        movsd   %xmm0, 200(%rsp)            # save tiny
        movq    %rdi, %r13                  # r13 = n
        xorl    %r12d, %r12d                # r12 = f = 0
        movq    %rdx, %r14                  # r14 = L state ptr (qp + 56*f)
        leaq    56(%rsi), %r15              # r15 = R state ptr (qm + 56*(f+1))
        movq    %r9, %rbx                   # rbx = flux ptr (flux + 40*f)
        # rcx = shock, r8 = hybrid (unchanged)

face_loop:
        cmpq    %r13, %r12
        jg      done

        TINYCHK %r14, 0
        TINYCHK %r14, 32
        TINYCHK %r15, 0
        TINYCHK %r15, 32

        # c_L = sqrt(gamma_L*p_L/rho_L), c_R likewise
        movsd   40(%r14), %xmm1
        mulsd   32(%r14), %xmm1
        divsd   0(%r14), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   40(%r15), %xmm2
        mulsd   32(%r15), %xmm2
        divsd   0(%r15), %xmm2
        sqrtsd  %xmm2, %xmm2

        # SL = min(uL - cL, uR - cR)
        movsd   8(%r14), %xmm3
        subsd   %xmm1, %xmm3
        movsd   8(%r15), %xmm4
        subsd   %xmm2, %xmm4
        minsd   %xmm4, %xmm3
        movsd   %xmm3, 224(%rsp)

        # SR = max(uL + cL, uR + cR)
        movsd   8(%r14), %xmm3
        addsd   %xmm1, %xmm3
        movsd   8(%r15), %xmm4
        addsd   %xmm2, %xmm4
        maxsd   %xmm4, %xmm3
        movsd   %xmm3, 232(%rsp)

        STATE   %r14, 0, 80
        STATE   %r15, 40, 120

        testq   %r8, %r8
        jz      hllc
        cmpq    $0, (%rcx,%r12,8)           # shock[f]   = shock of cell f-1
        jne     hlle
        cmpq    $0, 8(%rcx,%r12,8)          # shock[f+1] = shock of cell f
        jne     hlle
        jmp     hllc

# ---------------- HLLE ----------------
hlle:
        movsd   224(%rsp), %xmm0            # SL
        movsd   232(%rsp), %xmm1            # SR
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        ja      use_L                       # SL > 0
        comisd  %xmm2, %xmm1
        jb      use_R                       # SR < 0

        movapd  %xmm1, %xmm6
        mulsd   %xmm0, %xmm6                # SR*SL
        movapd  %xmm1, %xmm7
        subsd   %xmm0, %xmm7                # SR-SL
        xorl    %eax, %eax
hlle_loop:
        movsd   80(%rsp,%rax,8), %xmm3      # F_L[k]
        mulsd   %xmm1, %xmm3                # SR*F_L
        movsd   120(%rsp,%rax,8), %xmm4     # F_R[k]
        mulsd   %xmm0, %xmm4                # SL*F_R
        subsd   %xmm4, %xmm3                # SR*F_L - SL*F_R
        movsd   40(%rsp,%rax,8), %xmm5      # U_R[k]
        subsd   (%rsp,%rax,8), %xmm5        # U_R[k] - U_L[k]
        mulsd   %xmm6, %xmm5                # SR*SL*(U_R-U_L)
        addsd   %xmm5, %xmm3
        divsd   %xmm7, %xmm3
        movsd   %xmm3, 160(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      hlle_loop
        leaq    160(%rsp), %rsi
        jmp     copy_out

# ---------------- HLLC ----------------
hllc:
        movsd   224(%rsp), %xmm0            # SL
        xorpd   %xmm2, %xmm2
        comisd  %xmm2, %xmm0
        jae     use_L                       # SL >= 0 -> F_L

        # a = SR - uR, b = SL - uL
        movsd   232(%rsp), %xmm0
        subsd   8(%r15), %xmm0              # a
        movsd   0(%r15), %xmm1
        mulsd   8(%r15), %xmm1              # rhoR*uR
        mulsd   %xmm0, %xmm1                # A = rhoR*uR*a
        movsd   224(%rsp), %xmm2
        subsd   8(%r14), %xmm2              # b
        movsd   0(%r14), %xmm3
        mulsd   8(%r14), %xmm3              # rhoL*uL
        mulsd   %xmm2, %xmm3                # B = rhoL*uL*b
        subsd   %xmm3, %xmm1                # A - B
        addsd   32(%r14), %xmm1             # + pL
        subsd   32(%r15), %xmm1             # - pR  (numerator)
        movsd   0(%r15), %xmm4
        mulsd   %xmm0, %xmm4                # rhoR*a
        movsd   0(%r14), %xmm5
        mulsd   %xmm2, %xmm5                # rhoL*b
        subsd   %xmm5, %xmm4                # denominator
        divsd   %xmm4, %xmm1                # qs
        movsd   %xmm1, 240(%rsp)

        # ps = rhoL*b*(qs-uL) + pL
        movsd   0(%r14), %xmm3
        mulsd   %xmm2, %xmm3                # rhoL*b
        movapd  %xmm1, %xmm4
        subsd   8(%r14), %xmm4              # qs - uL
        mulsd   %xmm4, %xmm3
        addsd   32(%r14), %xmm3             # ps
        movsd   %xmm3, 248(%rsp)

        # choose the upwind state
        xorpd   %xmm5, %xmm5
        comisd  %xmm5, %xmm1                # qs vs 0
        jae     choose_L
        movsd   232(%rsp), %xmm6
        comisd  %xmm5, %xmm6                # SR vs 0
        jae     choose_R
        leaq    120(%rsp), %rsi             # F = F_R
        jmp     copy_out

choose_L:
        movq    %r14, %rbp                  # K state ptr
        movq    %rsp, %r11                  # U_K slot
        leaq    80(%rsp), %r10              # F_K slot
        movsd   224(%rsp), %xmm6
        movsd   %xmm6, 256(%rsp)            # S = SL
        jmp     hllc_common

choose_R:
        movq    %r15, %rbp
        leaq    40(%rsp), %r11
        leaq    120(%rsp), %r10
        movsd   232(%rsp), %xmm6
        movsd   %xmm6, 256(%rsp)            # S = SR

hllc_common:
        # d = S - qs (kept in xmm0)
        movsd   256(%rsp), %xmm0
        subsd   240(%rsp), %xmm0
        # a = S - u_K
        movsd   256(%rsp), %xmm1
        subsd   8(%rbp), %xmm1
        # Us[0] = rhoK*a/d
        movsd   0(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movapd  %xmm2, %xmm3
        divsd   %xmm0, %xmm3
        movsd   %xmm3, 272(%rsp)
        # Us[1] = Us[0]*qs
        movapd  %xmm3, %xmm4
        mulsd   240(%rsp), %xmm4
        movsd   %xmm4, 280(%rsp)
        # Us[2] = rhoK*vK*a/d
        movsd   0(%rbp), %xmm4
        mulsd   16(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        divsd   %xmm0, %xmm4
        movsd   %xmm4, 288(%rsp)
        # Us[3] = rhoK*wK*a/d
        movsd   0(%rbp), %xmm4
        mulsd   24(%rbp), %xmm4
        mulsd   %xmm1, %xmm4
        divsd   %xmm0, %xmm4
        movsd   %xmm4, 296(%rsp)
        # Us[4] = E_K*a/d + (ps*qs - pK*uK)/d
        movsd   32(%r11), %xmm4             # E_K
        mulsd   %xmm1, %xmm4
        divsd   %xmm0, %xmm4
        movsd   248(%rsp), %xmm5
        mulsd   240(%rsp), %xmm5            # ps*qs
        movsd   32(%rbp), %xmm6
        mulsd   8(%rbp), %xmm6              # pK*uK
        subsd   %xmm6, %xmm5
        divsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, 304(%rsp)

        # F = F_K + S*(Us - U_K)
        movsd   256(%rsp), %xmm7            # S
        xorl    %eax, %eax
hllc_loop:
        movsd   272(%rsp,%rax,8), %xmm0     # Us[k]
        subsd   (%r11,%rax,8), %xmm0        # - U_K[k]
        mulsd   %xmm7, %xmm0                # * S
        addsd   (%r10,%rax,8), %xmm0        # + F_K[k]
        movsd   %xmm0, 160(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      hllc_loop
        leaq    160(%rsp), %rsi
        jmp     copy_out

# ---------------- common output paths ----------------
use_L:
        leaq    80(%rsp), %rsi
        jmp     copy_out

use_R:
        leaq    120(%rsp), %rsi
        jmp     copy_out

# Copy 5 doubles from (%rsi) to flux face (%rbx), then advance to next face.
copy_out:
        xorl    %eax, %eax
copy_loop:
        movsd   (%rsi,%rax,8), %xmm0
        movsd   %xmm0, (%rbx,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jb      copy_loop
        jmp     next

zero_flux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   %xmm0, 8(%rbx)
        movsd   %xmm0, 16(%rbx)
        movsd   %xmm0, 24(%rbx)
        movsd   %xmm0, 32(%rbx)
        jmp     next

next:
        addq    $56, %r14
        addq    $56, %r15
        addq    $40, %rbx
        incq    %r12
        jmp     face_loop

done:
        addq    $312, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits

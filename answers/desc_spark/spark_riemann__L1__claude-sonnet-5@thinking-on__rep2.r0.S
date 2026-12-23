# spark_riemann: HLLE/HLLC Riemann solver for a 1-D array of faces.
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = qm
#   rdx = qp
#   rcx = shock
#   r8  = hybrid
#   xmm0 = tiny
#   r9  = flux

    .text

#------------------------------------------------------------------
# stack frame offsets (relative to %rsp inside the function body)
#------------------------------------------------------------------
    .equ SL_OFF, 0
    .equ SR_OFF, 8
    .equ EL_OFF, 16
    .equ ER_OFF, 24
    .equ UL_OFF, 32
    .equ UR_OFF, 72
    .equ FL_OFF, 112
    .equ FR_OFF, 152
    .equ QS_OFF, 192
    .equ PS_OFF, 200
    .equ S_OFF,  208
    .equ D_OFF,  216
    .equ SU_OFF, 224
    .equ US_OFF, 232
    .equ FRAME_SIZE, 272

#------------------------------------------------------------------
# helper macros
#------------------------------------------------------------------

# copy 5 contiguous doubles at stack offset \off into (%r14)
    .macro copy5 off
    movsd \off+0(%rsp), %xmm5
    movsd %xmm5, 0(%r14)
    movsd \off+8(%rsp), %xmm5
    movsd %xmm5, 8(%r14)
    movsd \off+16(%rsp), %xmm5
    movsd %xmm5, 16(%r14)
    movsd \off+24(%rsp), %xmm5
    movsd %xmm5, 24(%r14)
    movsd \off+32(%rsp), %xmm5
    movsd %xmm5, 32(%r14)
    .endm

# F[i] = F_K[i] + S*(Us[i]-U_K[i]) for i=0..4, written to (%r14)
# Us is at US_OFF, S at S_OFF, U_K at \uoff, F_K at \foff
    .macro combine5 uoff, foff
    movsd US_OFF+0(%rsp), %xmm5
    subsd \uoff+0(%rsp), %xmm5
    mulsd S_OFF(%rsp), %xmm5
    addsd \foff+0(%rsp), %xmm5
    movsd %xmm5, 0(%r14)

    movsd US_OFF+8(%rsp), %xmm5
    subsd \uoff+8(%rsp), %xmm5
    mulsd S_OFF(%rsp), %xmm5
    addsd \foff+8(%rsp), %xmm5
    movsd %xmm5, 8(%r14)

    movsd US_OFF+16(%rsp), %xmm5
    subsd \uoff+16(%rsp), %xmm5
    mulsd S_OFF(%rsp), %xmm5
    addsd \foff+16(%rsp), %xmm5
    movsd %xmm5, 16(%r14)

    movsd US_OFF+24(%rsp), %xmm5
    subsd \uoff+24(%rsp), %xmm5
    mulsd S_OFF(%rsp), %xmm5
    addsd \foff+24(%rsp), %xmm5
    movsd %xmm5, 24(%r14)

    movsd US_OFF+32(%rsp), %xmm5
    subsd \uoff+32(%rsp), %xmm5
    mulsd S_OFF(%rsp), %xmm5
    addsd \foff+32(%rsp), %xmm5
    movsd %xmm5, 32(%r14)
    .endm

# one component of HLLE blended flux, SL in %xmm5, SR in %xmm6,
# denom (SR-SL) at D_OFF
    .macro hlle_comp off
    movsd FL_OFF+\off(%rsp), %xmm12
    mulsd %xmm6, %xmm12
    movsd FR_OFF+\off(%rsp), %xmm13
    mulsd %xmm5, %xmm13
    subsd %xmm13, %xmm12
    movsd UR_OFF+\off(%rsp), %xmm13
    subsd UL_OFF+\off(%rsp), %xmm13
    mulsd %xmm6, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm13, %xmm12
    divsd D_OFF(%rsp), %xmm12
    movsd %xmm12, \off(%r14)
    .endm

#------------------------------------------------------------------
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $FRAME_SIZE, %rsp

    movsd %xmm0, %xmm14        # tiny, kept for the whole function
    xorpd %xmm15, %xmm15       # constant 0.0, kept for the whole function

    movq %rdx, %rbx            # Lptr = qp + 7*f   (cell f-1, right face)
    movq %rsi, %r12
    addq $56, %r12              # Rptr = qm + 7*(f+1) (cell f, left face)
    movq %rcx, %r13             # shockLptr = &shock[f]
    movq %rcx, %r15
    addq $8, %r15                # shockRptr = &shock[f+1]
    movq %r9, %r14                # fluxptr = &flux[5*f]
    movq %rdi, %r9                 # r9 = n
    addq $1, %r9                    # r9 = n+1 (number of faces)

.Lloop:
    # ---- tiny check -------------------------------------------------
    movsd 0(%rbx), %xmm0        # rho_L
    ucomisd %xmm15, %xmm0
    jbe .Lcheck2
    ucomisd %xmm14, %xmm0
    jae .Lcheck2
    jmp .Lzero_flux
.Lcheck2:
    movsd 0(%r12), %xmm0        # rho_R
    ucomisd %xmm15, %xmm0
    jbe .Lcheck3
    ucomisd %xmm14, %xmm0
    jae .Lcheck3
    jmp .Lzero_flux
.Lcheck3:
    movsd 32(%rbx), %xmm0       # p_L
    ucomisd %xmm15, %xmm0
    jbe .Lcheck4
    ucomisd %xmm14, %xmm0
    jae .Lcheck4
    jmp .Lzero_flux
.Lcheck4:
    movsd 32(%r12), %xmm0       # p_R
    ucomisd %xmm15, %xmm0
    jbe .Lchecks_done
    ucomisd %xmm14, %xmm0
    jae .Lchecks_done
    jmp .Lzero_flux
.Lchecks_done:

    # ---- load state ---------------------------------------------------
    movsd 0(%rbx), %xmm0         # rho_L
    movsd 8(%rbx), %xmm1         # u_L
    movsd 16(%rbx), %xmm2        # v_L
    movsd 24(%rbx), %xmm3        # w_L
    movsd 32(%rbx), %xmm4        # p_L
    movsd 40(%rbx), %xmm5        # gamma_L
    movsd 48(%rbx), %xmm6        # re_L

    movsd 0(%r12), %xmm7         # rho_R
    movsd 8(%r12), %xmm8         # u_R
    movsd 16(%r12), %xmm9        # v_R
    movsd 24(%r12), %xmm10       # w_R
    movsd 32(%r12), %xmm11       # p_R
    movsd 40(%r12), %xmm12       # gamma_R
    movsd 48(%r12), %xmm13       # re_R

    # ---- sound speeds (stash temporarily in QS/PS slots) --------------
    mulsd %xmm4, %xmm5            # gamma_L*p_L
    divsd %xmm0, %xmm5            # /rho_L
    sqrtsd %xmm5, %xmm5           # c_L
    movsd %xmm5, QS_OFF(%rsp)

    mulsd %xmm11, %xmm12          # gamma_R*p_R
    divsd %xmm7, %xmm12           # /rho_R
    sqrtsd %xmm12, %xmm12         # c_R
    movsd %xmm12, PS_OFF(%rsp)

    # ---- SL, SR ---------------------------------------------------------
    movsd %xmm1, %xmm5
    subsd QS_OFF(%rsp), %xmm5     # u_L - c_L
    movsd %xmm8, %xmm12
    subsd PS_OFF(%rsp), %xmm12    # u_R - c_R
    minsd %xmm12, %xmm5            # SL
    movsd %xmm5, SL_OFF(%rsp)

    movsd %xmm1, %xmm5
    addsd QS_OFF(%rsp), %xmm5     # u_L + c_L
    movsd %xmm8, %xmm12
    addsd PS_OFF(%rsp), %xmm12    # u_R + c_R
    maxsd %xmm12, %xmm5             # SR
    movsd %xmm5, SR_OFF(%rsp)

    # ---- E_L, E_R ---------------------------------------------------------
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm5
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    addsd %xmm12, %xmm5
    mulsd %xmm0, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    addsd %xmm6, %xmm5
    movsd %xmm5, EL_OFF(%rsp)

    movsd %xmm8, %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm9, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm5
    movsd %xmm10, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm5
    mulsd %xmm7, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    addsd %xmm13, %xmm5
    movsd %xmm5, ER_OFF(%rsp)

    # ---- U_L, U_R ------------------------------------------------------
    movsd %xmm0, UL_OFF+0(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, UL_OFF+8(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, UL_OFF+16(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, UL_OFF+24(%rsp)
    movsd EL_OFF(%rsp), %xmm5
    movsd %xmm5, UL_OFF+32(%rsp)

    movsd %xmm7, UR_OFF+0(%rsp)
    movsd %xmm7, %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm5, UR_OFF+8(%rsp)
    movsd %xmm7, %xmm5
    mulsd %xmm9, %xmm5
    movsd %xmm5, UR_OFF+16(%rsp)
    movsd %xmm7, %xmm5
    mulsd %xmm10, %xmm5
    movsd %xmm5, UR_OFF+24(%rsp)
    movsd ER_OFF(%rsp), %xmm5
    movsd %xmm5, UR_OFF+32(%rsp)

    # ---- F_L, F_R ------------------------------------------------------
    movsd UL_OFF+8(%rsp), %xmm5
    movsd %xmm5, FL_OFF+0(%rsp)
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, FL_OFF+8(%rsp)
    movsd UL_OFF+8(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, FL_OFF+16(%rsp)
    movsd UL_OFF+8(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, FL_OFF+24(%rsp)
    movsd EL_OFF(%rsp), %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, FL_OFF+32(%rsp)

    movsd UR_OFF+8(%rsp), %xmm5
    movsd %xmm5, FR_OFF+0(%rsp)
    mulsd %xmm8, %xmm5
    addsd %xmm11, %xmm5
    movsd %xmm5, FR_OFF+8(%rsp)
    movsd UR_OFF+8(%rsp), %xmm5
    mulsd %xmm9, %xmm5
    movsd %xmm5, FR_OFF+16(%rsp)
    movsd UR_OFF+8(%rsp), %xmm5
    mulsd %xmm10, %xmm5
    movsd %xmm5, FR_OFF+24(%rsp)
    movsd ER_OFF(%rsp), %xmm5
    addsd %xmm11, %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm5, FR_OFF+32(%rsp)

    # ---- choose scheme ---------------------------------------------------
    testq %r8, %r8
    jz .Luse_hllc
    movq (%r13), %rax
    testq %rax, %rax
    jnz .Luse_hlle
    movq (%r15), %rax
    testq %rax, %rax
    jnz .Luse_hlle
    jmp .Luse_hllc

.Luse_hlle:
    movsd SL_OFF(%rsp), %xmm5
    ucomisd %xmm15, %xmm5
    ja .Lhlle_FL
    movsd SR_OFF(%rsp), %xmm5
    ucomisd %xmm15, %xmm5
    jb .Lhlle_FR

    movsd SL_OFF(%rsp), %xmm5     # SL
    movsd SR_OFF(%rsp), %xmm6     # SR
    movsd %xmm6, %xmm12
    subsd %xmm5, %xmm12
    movsd %xmm12, D_OFF(%rsp)      # SR-SL

    hlle_comp 0
    hlle_comp 8
    hlle_comp 16
    hlle_comp 24
    hlle_comp 32
    jmp .Lnext

.Lhlle_FL:
    copy5 FL_OFF
    jmp .Lnext

.Lhlle_FR:
    copy5 FR_OFF
    jmp .Lnext

.Luse_hllc:
    movsd SL_OFF(%rsp), %xmm5
    ucomisd %xmm15, %xmm5
    jae .Lhllc_FL

    # t1 = SR-u_R, t2 = SL-u_L
    movsd SR_OFF(%rsp), %xmm5
    subsd %xmm8, %xmm5
    movsd SL_OFF(%rsp), %xmm6
    subsd %xmm1, %xmm6

    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    mulsd %xmm5, %xmm12            # rho_R*u_R*t1
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm6, %xmm13            # rho_L*u_L*t2
    subsd %xmm13, %xmm12
    addsd %xmm4, %xmm12
    subsd %xmm11, %xmm12           # numerator

    movsd %xmm7, %xmm13
    mulsd %xmm5, %xmm13            # rho_R*t1
    movsd %xmm0, %xmm5
    mulsd %xmm6, %xmm5             # rho_L*t2
    subsd %xmm5, %xmm13            # denom

    divsd %xmm13, %xmm12           # qs
    movsd %xmm12, QS_OFF(%rsp)

    movsd %xmm12, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5             # ps
    movsd %xmm5, PS_OFF(%rsp)

    ucomisd %xmm15, %xmm12
    jae .Lhllc_K_L
    movsd SR_OFF(%rsp), %xmm5
    ucomisd %xmm15, %xmm5
    jae .Lhllc_K_R
    jmp .Lhllc_FR

.Lhllc_K_L:
    movsd SL_OFF(%rsp), %xmm5
    movsd %xmm5, S_OFF(%rsp)
    jmp .Lhllc_compute_L

.Lhllc_K_R:
    movsd %xmm5, S_OFF(%rsp)
    jmp .Lhllc_compute_R

.Lhllc_compute_L:
    movsd S_OFF(%rsp), %xmm5
    movsd QS_OFF(%rsp), %xmm6
    movsd %xmm5, %xmm12
    subsd %xmm6, %xmm12
    movsd %xmm12, D_OFF(%rsp)        # d = S-qs

    movsd %xmm5, %xmm12
    subsd %xmm1, %xmm12
    movsd %xmm12, SU_OFF(%rsp)       # S-u_L

    movsd %xmm0, %xmm13
    mulsd %xmm12, %xmm13
    divsd D_OFF(%rsp), %xmm13         # Us0
    movsd %xmm13, US_OFF+0(%rsp)

    movsd %xmm13, %xmm12
    mulsd %xmm6, %xmm12                # Us1
    movsd %xmm12, US_OFF+8(%rsp)

    movsd %xmm2, %xmm12
    mulsd %xmm13, %xmm12                # Us2
    movsd %xmm12, US_OFF+16(%rsp)

    movsd %xmm3, %xmm12
    mulsd %xmm13, %xmm12                 # Us3
    movsd %xmm12, US_OFF+24(%rsp)

    movsd SU_OFF(%rsp), %xmm5
    movsd D_OFF(%rsp), %xmm6
    divsd %xmm6, %xmm5
    mulsd EL_OFF(%rsp), %xmm5             # term1

    movsd PS_OFF(%rsp), %xmm6
    mulsd QS_OFF(%rsp), %xmm6
    movsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    subsd %xmm12, %xmm6
    divsd D_OFF(%rsp), %xmm6               # term2
    addsd %xmm6, %xmm5                      # Us4
    movsd %xmm5, US_OFF+32(%rsp)

    combine5 UL_OFF, FL_OFF
    jmp .Lnext

.Lhllc_compute_R:
    movsd S_OFF(%rsp), %xmm5
    movsd QS_OFF(%rsp), %xmm6
    movsd %xmm5, %xmm12
    subsd %xmm6, %xmm12
    movsd %xmm12, D_OFF(%rsp)

    movsd %xmm5, %xmm12
    subsd %xmm8, %xmm12
    movsd %xmm12, SU_OFF(%rsp)

    movsd %xmm7, %xmm13
    mulsd %xmm12, %xmm13
    divsd D_OFF(%rsp), %xmm13
    movsd %xmm13, US_OFF+0(%rsp)

    movsd %xmm13, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, US_OFF+8(%rsp)

    movsd %xmm9, %xmm12
    mulsd %xmm13, %xmm12
    movsd %xmm12, US_OFF+16(%rsp)

    movsd %xmm10, %xmm12
    mulsd %xmm13, %xmm12
    movsd %xmm12, US_OFF+24(%rsp)

    movsd SU_OFF(%rsp), %xmm5
    movsd D_OFF(%rsp), %xmm6
    divsd %xmm6, %xmm5
    mulsd ER_OFF(%rsp), %xmm5

    movsd PS_OFF(%rsp), %xmm6
    mulsd QS_OFF(%rsp), %xmm6
    movsd %xmm11, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm6
    divsd D_OFF(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, US_OFF+32(%rsp)

    combine5 UR_OFF, FR_OFF
    jmp .Lnext

.Lhllc_FL:
    copy5 FL_OFF
    jmp .Lnext

.Lhllc_FR:
    copy5 FR_OFF
    jmp .Lnext

.Lzero_flux:
    movsd %xmm15, 0(%r14)
    movsd %xmm15, 8(%r14)
    movsd %xmm15, 16(%r14)
    movsd %xmm15, 24(%r14)
    movsd %xmm15, 32(%r14)
    jmp .Lnext

.Lnext:
    addq $56, %rbx
    addq $56, %r12
    addq $8, %r13
    addq $8, %r15
    addq $40, %r14
    subq $1, %r9
    jnz .Lloop

    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

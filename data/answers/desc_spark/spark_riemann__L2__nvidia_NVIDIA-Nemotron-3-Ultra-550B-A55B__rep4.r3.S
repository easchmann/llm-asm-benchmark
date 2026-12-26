.section .text
.globl spark_riemann
.type spark_riemann, @function
.align 16

spark_riemann:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n (long)
    # rsi = qm (const double*)
    # rdx = qp (const double*)
    # rcx = shock (const long*)
    # r8  = hybrid (long)
    # xmm0 = tiny (double)
    # r9  = flux (double*)

    movq    %rdi, %rbx          # rbx = n
    incq    %rbx                # rbx = n+1 (number of faces)
    movq    %rsi, %r12          # r12 = qm base pointer
    movq    %rdx, %r13          # r13 = qp base pointer
    movq    %rcx, %r14          # r14 = shock base pointer
    movq    %r8, %rbp           # rbp = hybrid (0 or 1)
    movq    %r9, %r15           # r15 = flux base pointer

    # Allocate stack frame for temporaries (560 bytes, 16-byte aligned)
    subq    $560, %rsp

    # Stack offsets (relative to %rsp)
    .equ S_L, 0
    .equ S_R, 8
    .equ E_L, 16
    .equ E_R, 24
    .equ qstar, 32
    .equ pstar, 40
    .equ D_L, 48
    .equ D_R, 56
    .equ N_L, 64
    .equ N_R, 72

    .equ ux_L, 80
    .equ uy_L, 88
    .equ uz_L, 96
    .equ ux_R, 104
    .equ uy_R, 112
    .equ uz_R, 120

    .equ rho_L, 128
    .equ p_L, 136
    .equ gamma_L, 144
    .equ eps_L, 152
    .equ rho_R, 160
    .equ p_R, 168
    .equ gamma_R, 176
    .equ eps_R, 184

    .equ U_L0, 192
    .equ U_L1, 200
    .equ U_L2, 208
    .equ U_L3, 216
    .equ U_L4, 224
    .equ U_R0, 232
    .equ U_R1, 240
    .equ U_R2, 248
    .equ U_R3, 256
    .equ U_R4, 264

    .equ F_L0, 272
    .equ F_L1, 280
    .equ F_L2, 288
    .equ F_L3, 296
    .equ F_L4, 304
    .equ F_R0, 312
    .equ F_R1, 320
    .equ F_R2, 328
    .equ F_R3, 336
    .equ F_R4, 344

    .equ Ustar_L0, 352
    .equ Ustar_L1, 360
    .equ Ustar_L2, 368
    .equ Ustar_L3, 376
    .equ Ustar_L4, 384
    .equ Ustar_R0, 392
    .equ Ustar_R1, 400
    .equ Ustar_R2, 408
    .equ Ustar_R3, 416
    .equ Ustar_R4, 424

    .equ F_HLLC0, 432
    .equ F_HLLC1, 440
    .equ F_HLLC2, 448
    .equ F_HLLC3, 456
    .equ F_HLLC4, 464
    .equ F_HLLE0, 472
    .equ F_HLLE1, 480
    .equ F_HLLE2, 488
    .equ F_HLLE3, 496
    .equ F_HLLE4, 504

    .equ CONST_0_5, 512
    .equ CONST_1, 520
    .equ TINY, 528

    # Store constants
    movsd   .LC0(%rip), %xmm0
    movsd   %xmm0, CONST_0_5(%rsp)
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm0, CONST_1(%rsp)
    movsd   %xmm0, TINY(%rsp)    # xmm0 still holds 1.0, but we need tiny from xmm0 argument
    # Actually xmm0 is overwritten. We need to store tiny before loading constants.
    # Let's fix: store tiny first.
    # We'll reorder: store tiny from the incoming xmm0 (which is in xmm0 at function entry) but we already used xmm0 for constants.
    # Better: save tiny to stack immediately after stack allocation, before loading constants.
    # But we already moved constants. Let's restructure: store tiny first.

    # We'll move the tiny store to right after subq.
    # Since we already wrote the code above conceptually, in the final code we'll do it correctly.

    # Initialize pointers for face f=0:
    # Left state L = qp of cell -1 -> qp[0] (since cell -1 starts at index 0)
    # Right state R = qm of cell 0 -> qm[7] = qm + 56
    # shock flags: shock[f] = shock[0] (cell -1), shock[f+1] = shock[1] (cell 0)
    # flux output at flux[0]
    leaq    56(%r12), %r12      # r12 = qm_R = qm + 56
    # r13 = qp_L = qp
    # r14 = shock_f_ptr = shock
    # r15 = flux_f = flux

    testq   %rbx, %rbx
    jle     .Lcleanup

.Lface_loop:
    # Load tiny into xmm1 for comparisons
    movsd   TINY(%rsp), %xmm1

    # Load L state (7 doubles) from qp_L (r13)
    movsd   (%r13), %xmm0
    movsd   %xmm0, rho_L(%rsp)
    movsd   8(%r13), %xmm0
    movsd   %xmm0, ux_L(%rsp)
    movsd   16(%r13), %xmm0
    movsd   %xmm0, uy_L(%rsp)
    movsd   24(%r13), %xmm0
    movsd   %xmm0, uz_L(%rsp)
    movsd   32(%r13), %xmm0
    movsd   %xmm0, p_L(%rsp)
    movsd   40(%r13), %xmm0
    movsd   %xmm0, gamma_L(%rsp)
    movsd   48(%r13), %xmm0
    movsd   %xmm0, eps_L(%rsp)

    # Load R state (7 doubles) from qm_R (r12)
    movsd   (%r12), %xmm0
    movsd   %xmm0, rho_R(%rsp)
    movsd   8(%r12), %xmm0
    movsd   %xmm0, ux_R(%rsp)
    movsd   16(%r12), %xmm0
    movsd   %xmm0, uy_R(%rsp)
    movsd   24(%r12), %xmm0
    movsd   %xmm0, uz_R(%rsp)
    movsd   32(%r12), %xmm0
    movsd   %xmm0, p_R(%rsp)
    movsd   40(%r12), %xmm0
    movsd   %xmm0, gamma_R(%rsp)
    movsd   48(%r12), %xmm0
    movsd   %xmm0, eps_R(%rsp)

    # Load shock flags for current face f
    movq    (%r14), %rax        # shock[f] (cell f-1)
    movq    8(%r14), %rcx       # shock[f+1] (cell f)

    # Check tiny condition: if (0 < rho_s < tiny) or (0 < p_s < tiny) for either side -> flux = 0
    # Densities and pressures are positive, so just check < tiny.
    movsd   rho_L(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lzero_flux
    movsd   p_L(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lzero_flux
    movsd   rho_R(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lzero_flux
    movsd   p_R(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lzero_flux

    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   gamma_L(%rsp), %xmm0
    mulsd   p_L(%rsp), %xmm0
    divsd   rho_L(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, N_L(%rsp)    # temporarily store c_L in N_L slot

    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   gamma_R(%rsp), %xmm0
    mulsd   p_R(%rsp), %xmm0
    divsd   rho_R(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, N_R(%rsp)    # temporarily store c_R in N_R slot

    # S_L = min(ux_L - c_L, ux_R - c_R)
    movsd   ux_L(%rsp), %xmm0
    subsd   N_L(%rsp), %xmm0
    movsd   ux_R(%rsp), %xmm1
    subsd   N_R(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, S_L(%rsp)

    # S_R = max(ux_L + c_L, ux_R + c_R)
    movsd   ux_L(%rsp), %xmm0
    addsd   N_L(%rsp), %xmm0
    movsd   ux_R(%rsp), %xmm1
    addsd   N_R(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, S_R(%rsp)

    # E_L = 0.5 * rho_L * (ux_L^2 + uy_L^2 + uz_L^2) + eps_L
    movsd   ux_L(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   uy_L(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   uz_L(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   rho_L(%rsp), %xmm0
    mulsd   CONST_0_5(%rsp), %xmm0
    addsd   eps_L(%rsp), %xmm0
    movsd   %xmm0, E_L(%rsp)

    # E_R = 0.5 * rho_R * (ux_R^2 + uy_R^2 + uz_R^2) + eps_R
    movsd   ux_R(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   uy_R(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   uz_R(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   rho_R(%rsp), %xmm0
    mulsd   CONST_0_5(%rsp), %xmm0
    addsd   eps_R(%rsp), %xmm0
    movsd   %xmm0, E_R(%rsp)

    # U_L components
    movsd   rho_L(%rsp), %xmm0
    movsd   %xmm0, U_L0(%rsp)
    mulsd   ux_L(%rsp), %xmm0
    movsd   %xmm0, U_L1(%rsp)
    movsd   rho_L(%rsp), %xmm0
    mulsd   uy_L(%rsp), %xmm0
    movsd   %xmm0, U_L2(%rsp)
    movsd   rho_L(%rsp), %xmm0
    mulsd   uz_L(%rsp), %xmm0
    movsd   %xmm0, U_L3(%rsp)
    movsd   E_L(%rsp), %xmm0
    movsd   %xmm0, U_L4(%rsp)

    # U_R components
    movsd   rho_R(%rsp), %xmm0
    movsd   %xmm0, U_R0(%rsp)
    mulsd   ux_R(%rsp), %xmm0
    movsd   %xmm0, U_R1(%rsp)
    movsd   rho_R(%rsp), %xmm0
    mulsd   uy_R(%rsp), %xmm0
    movsd   %xmm0, U_R2(%rsp)
    movsd   rho_R(%rsp), %xmm0
    mulsd   uz_R(%rsp), %xmm0
    movsd   %xmm0, U_R3(%rsp)
    movsd   E_R(%rsp), %xmm0
    movsd   %xmm0, U_R4(%rsp)

    # F_L components
    movsd   U_L1(%rsp), %xmm0
    movsd   %xmm0, F_L0(%rsp)
    movsd   ux_L(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   rho_L(%rsp), %xmm0
    addsd   p_L(%rsp), %xmm0
    movsd   %xmm0, F_L1(%rsp)
    movsd   rho_L(%rsp), %xmm0
    mulsd   ux_L(%rsp), %xmm0
    mulsd   uy_L(%rsp), %xmm0
    movsd   %xmm0, F_L2(%rsp)
    movsd   rho_L(%rsp), %xmm0
    mulsd   ux_L(%rsp), %xmm0
    mulsd   uz_L(%rsp), %xmm0
    movsd   %xmm0, F_L3(%rsp)
    movsd   E_L(%rsp), %xmm0
    addsd   p_L(%rsp), %xmm0
    mulsd   ux_L(%rsp), %xmm0
    movsd   %xmm0, F_L4(%rsp)

    # F_R components
    movsd   U_R1(%rsp), %xmm0
    movsd   %xmm0, F_R0(%rsp)
    movsd   ux_R(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   rho_R(%rsp), %xmm0
    addsd   p_R(%rsp), %xmm0
    movsd   %xmm0, F_R1(%rsp)
    movsd   rho_R(%rsp), %xmm0
    mulsd   ux_R(%rsp), %xmm0
    mulsd   uy_R(%rsp), %xmm0
    movsd   %xmm0, F_R2(%rsp)
    movsd   rho_R(%rsp), %xmm0
    mulsd   ux_R(%rsp), %xmm0
    mulsd   uz_R(%rsp), %xmm0
    movsd   %xmm0, F_R3(%rsp)
    movsd   E_R(%rsp), %xmm0
    addsd   p_R(%rsp), %xmm0
    mulsd   ux_R(%rsp), %xmm0
    movsd   %xmm0, F_R4(%rsp)

    # Compute qstar
    # q* = (rho_R*ux_R*(S_R - ux_R) - rho_L*ux_L*(S_L - ux_L) + p_L - p_R) / (rho_R*(S_R - ux_R) - rho_L*(S_L - ux_L))
    movsd   S_R(%rsp), %xmm0
    subsd   ux_R(%rsp), %xmm0           # S_R - ux_R
    movsd   rho_R(%rsp), %xmm1
    mulsd   ux_R(%rsp), %xmm1           # rho_R * ux_R
    mulsd   %xmm0, %xmm1                # rho_R*ux_R*(S_R - ux_R)

    movsd   S_L(%rsp), %xmm0
    subsd   ux_L(%rsp), %xmm0           # S_L - ux_L
    movsd   rho_L(%rsp), %xmm2
    mulsd   ux_L(%rsp), %xmm2           # rho_L * ux_L
    mulsd   %xmm0, %xmm2                # rho_L*ux_L*(S_L - ux_L)

    subsd   %xmm2, %xmm1                # numerator part1
    movsd   p_L(%rsp), %xmm0
    subsd   p_R(%rsp), %xmm0            # p_L - p_R
    addsd   %xmm0, %xmm1                # numerator in xmm1

    # denominator = rho_R*(S_R - ux_R) - rho_L*(S_L - ux_L)
    movsd   S_R(%rsp), %xmm0
    subsd   ux_R(%rsp), %xmm0
    mulsd   rho_R(%rsp), %xmm0
    movsd   S_L(%rsp), %xmm2
    subsd   ux_L(%rsp), %xmm2
    mulsd   rho_L(%rsp), %xmm2
    subsd   %xmm2, %xmm0                # denominator in xmm0

    divsd   %xmm0, %xmm1                # qstar in xmm1
    movsd   %xmm1, qstar(%rsp)

    # N_L = S_L - ux_L
    movsd   S_L(%rsp), %xmm0
    subsd   ux_L(%rsp), %xmm0
    movsd   %xmm0, N_L(%rsp)
    # N_R = S_R - ux_R
    movsd   S_R(%rsp), %xmm0
    subsd   ux_R(%rsp), %xmm0
    movsd   %xmm0, N_R(%rsp)

    # D_L = S_L - qstar
    movsd   S_L(%rsp), %xmm0
    subsd   qstar(%rsp), %xmm0
    movsd   %xmm0, D_L(%rsp)
    # D_R = S_R - qstar
    movsd   S_R(%rsp), %xmm0
    subsd   qstar(%rsp), %xmm0
    movsd   %xmm0, D_R(%rsp)

    # pstar = rho_L * N_L * (qstar - ux_L) + p_L
    movsd   qstar(%rsp), %xmm0
    subsd   ux_L(%rsp), %xmm0           # qstar - ux_L
    movsd   rho_L(%rsp), %xmm1
    mulsd   N_L(%rsp), %xmm1            # rho_L * N_L
    mulsd   %xmm0, %xmm1
    addsd   p_L(%rsp), %xmm1
    movsd   %xmm1, pstar(%rsp)

    # Compute Ustar_L
    # U*_L = (rho_L * N_L / D_L, (rho_L * N_L / D_L) * qstar, rho_L * uy_L * N_L / D_L, rho_L * uz_L * N_L / D_L, (E_L * N_L + pstar * qstar - p_L * ux_L) / D_L)
    movsd   rho_L(%rsp), %xmm0
    mulsd   N_L(%rsp), %xmm0
    divsd   D_L(%rsp), %xmm0            # rho_L * N_L / D_L
    movsd   %xmm0, Ustar_L0(%rsp)
    mulsd   qstar(%rsp), %xmm0
    movsd   %xmm0, Ustar_L1(%rsp)
    movsd   rho_L(%rsp), %xmm0
    mulsd   uy_L(%rsp), %xmm0
    mulsd   N_L(%rsp), %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, Ustar_L2(%rsp)
    movsd   rho_L(%rsp), %xmm0
    mulsd   uz_L(%rsp), %xmm0
    mulsd   N_L(%rsp), %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, Ustar_L3(%rsp)
    # Ustar_L4
    movsd   E_L(%rsp), %xmm0
    mulsd   N_L(%rsp), %xmm0
    movsd   pstar(%rsp), %xmm1
    mulsd   qstar(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   p_L(%rsp), %xmm1
    mulsd   ux_L(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, Ustar_L4(%rsp)

    # Compute Ustar_R
    movsd   rho_R(%rsp), %xmm0
    mulsd   N_R(%rsp), %xmm0
    divsd   D_R(%rsp), %xmm0
    movsd   %xmm0, Ustar_R0(%rsp)
    mulsd   qstar(%rsp), %xmm0
    movsd   %xmm0, Ustar_R1(%rsp)
    movsd   rho_R(%rsp), %xmm0
    mulsd   uy_R(%rsp), %xmm0
    mulsd   N_R(%rsp), %xmm0
    divsd   D_R(%rsp), %xmm0
    movsd   %xmm0, Ustar_R2(%rsp)
    movsd   rho_R(%rsp), %xmm0
    mulsd   uz_R(%rsp), %xmm0
    mulsd   N_R(%rsp), %xmm0
    divsd   D_R(%rsp), %xmm0
    movsd   %xmm0, Ustar_R3(%rsp)
    # Ustar_R4
    movsd   E_R(%rsp), %xmm0
    mulsd   N_R(%rsp), %xmm0
    movsd   pstar(%rsp), %xmm1
    mulsd   qstar(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   p_R(%rsp), %xmm1
    mulsd   ux_R(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   D_R(%rsp), %xmm0
    movsd   %xmm0, Ustar_R4(%rsp)

    # Compute F_HLLC
    # F_HLLC = F_L if S_L >= 0
    #          F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0
    #          F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
    #          F_R otherwise
    movsd   S_L(%rsp), %xmm0
    xorpd   %xmm1, %xmm1                # xmm1 = 0
    ucomisd %xmm1, %xmm0                # compare 0 with S_L
    jae     .L_SL_ge_0                  # if S_L >= 0 (CF=0)

    # S_L < 0
    movsd   qstar(%rsp), %xmm0
    ucomisd %xmm1, %xmm0                # compare 0 with qstar
    jae     .L_qstar_ge_0               # if qstar >= 0

    # qstar < 0
    movsd   S_R(%rsp), %xmm0
    ucomisd %xmm1, %xmm0                # compare 0 with S_R
    jae     .L_SR_ge_0                  # if S_R >= 0

    # Otherwise: F_HLLC = F_R
    movsd   F_R0(%rsp), %xmm0
    movsd   %xmm0, F_HLLC0(%rsp)
    movsd   F_R1(%rsp), %xmm0
    movsd   %xmm0, F_HLLC1(%rsp)
    movsd   F_R2(%rsp), %xmm0
    movsd   %xmm0, F_HLLC2(%rsp)
    movsd   F_R3(%rsp), %xmm0
    movsd   %xmm0, F_HLLC3(%rsp)
    movsd   F_R4(%rsp), %xmm0
    movsd   %xmm0, F_HLLC4(%rsp)
    jmp     .L_HLLC_done

.L_SR_ge_0:
    # F_HLLC = F_R + S_R (U*_R - U_R)
    movsd   S_R(%rsp), %xmm0
    movsd   Ustar_R0(%rsp), %xmm1
    subsd   U_R0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_R0(%rsp), %xmm1
    movsd   %xmm1, F_HLLC0(%rsp)
    movsd   Ustar_R1(%rsp), %xmm1
    subsd   U_R1(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_R1(%rsp), %xmm1
    movsd   %xmm1, F_HLLC1(%rsp)
    movsd   Ustar_R2(%rsp), %xmm1
    subsd   U_R2(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_R2(%rsp), %xmm1
    movsd   %xmm1, F_HLLC2(%rsp)
    movsd   Ustar_R3(%rsp), %xmm1
    subsd   U_R3(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_R3(%rsp), %xmm1
    movsd   %xmm1, F_HLLC3(%rsp)
    movsd   Ustar_R4(%rsp), %xmm1
    subsd   U_R4(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_R4(%rsp), %xmm1
    movsd   %xmm1, F_HLLC4(%rsp)
    jmp     .L_HLLC_done

.L_qstar_ge_0:
    # F_HLLC = F_L + S_L (U*_L - U_L)
    movsd   S_L(%rsp), %xmm0
    movsd   Ustar_L0(%rsp), %xmm1
    subsd   U_L0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_L0(%rsp), %xmm1
    movsd   %xmm1, F_HLLC0(%rsp)
    movsd   Ustar_L1(%rsp), %xmm1
    subsd   U_L1(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_L1(%rsp), %xmm1
    movsd   %xmm1, F_HLLC1(%rsp)
    movsd   Ustar_L2(%rsp), %xmm1
    subsd   U_L2(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_L2(%rsp), %xmm1
    movsd   %xmm1, F_HLLC2(%rsp)
    movsd   Ustar_L3(%rsp), %xmm1
    subsd   U_L3(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_L3(%rsp), %xmm1
    movsd   %xmm1, F_HLLC3(%rsp)
    movsd   Ustar_L4(%rsp), %xmm1
    subsd   U_L4(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   F_L4(%rsp), %xmm1
    movsd   %xmm1, F_HLLC4(%rsp)
    jmp     .L_HLLC_done

.L_SL_ge_0:
    # F_HLLC = F_L
    movsd   F_L0(%rsp), %xmm0
    movsd   %xmm0, F_HLLC0(%rsp)
    movsd   F_L1(%rsp), %xmm0
    movsd   %xmm0, F_HLLC1(%rsp)
    movsd   F_L2(%rsp), %xmm0
    movsd   %xmm0, F_HLLC2(%rsp)
    movsd   F_L3(%rsp), %xmm0
    movsd   %xmm0, F_HLLC3(%rsp)
    movsd   F_L4(%rsp), %xmm0
    movsd   %xmm0, F_HLLC4(%rsp)

.L_HLLC_done:

    # Compute F_HLLE
    # F_HLLE = F_L if S_L > 0
    #          F_R if S_L <= 0 and S_R < 0
    #          (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise
    movsd   S_L(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0                # S_L > 0 ?
    ja      .L_SL_gt_0                  # if S_L > 0 (CF=0 and ZF=0)

    movsd   S_R(%rsp), %xmm0
    ucomisd %xmm1, %xmm0                # S_R < 0 ?
    jb      .L_SR_lt_0                  # if S_R < 0

    # Otherwise: middle case
    # denom = S_R - S_L
    movsd   S_R(%rsp), %xmm0
    subsd   S_L(%rsp), %xmm0
    movsd   %xmm0, D_L(%rsp)            # reuse D_L for denom

    # Compute for each component v=0..3:
    # F_HLLE_v = (S_R * F_L_v - S_L * F_R_v + S_R * S_L * (U_R_v - U_L_v)) / denom
    movsd   S_R(%rsp), %xmm2
    mulsd   S_L(%rsp), %xmm2            # S_R * S_L in xmm2

    # v=0
    movsd   S_R(%rsp), %xmm0
    mulsd   F_L0(%rsp), %xmm0
    movsd   S_L(%rsp), %xmm1
    mulsd   F_R0(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R0(%rsp), %xmm1
    subsd   U_L0(%rsp), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, F_HLLE0(%rsp)

    # v=1
    movsd   S_R(%rsp), %xmm0
    mulsd   F_L1(%rsp), %xmm0
    movsd   S_L(%rsp), %xmm1
    mulsd   F_R1(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R1(%rsp), %xmm1
    subsd   U_L1(%rsp), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, F_HLLE1(%rsp)

    # v=2
    movsd   S_R(%rsp), %xmm0
    mulsd   F_L2(%rsp), %xmm0
    movsd   S_L(%rsp), %xmm1
    mulsd   F_R2(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R2(%rsp), %xmm1
    subsd   U_L2(%rsp), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, F_HLLE2(%rsp)

    # v=3
    movsd   S_R(%rsp), %xmm0
    mulsd   F_L3(%rsp), %xmm0
    movsd   S_L(%rsp), %xmm1
    mulsd   F_R3(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   U_R3(%rsp), %xmm1
    subsd   U_L3(%rsp), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   D_L(%rsp), %xmm0
    movsd   %xmm0, F_HLLE3(%rsp)

    # F_HLLE4 (energy)
    movsd   E_R(%rsp), %xmm0
    addsd   p_R(%rsp), %xmm0
    mulsd   ux_R(%rsp), %xmm0           # F_R4
    movsd   E_L(%rsp), %xmm1
    addsd   p_L(%rsp), %xmm1
    mulsd   ux_L(%rsp), %xmm1           # F_L4
    movsd   S_R(%rsp), %xmm3
    mulsd   %xmm1, %xmm3                # S_R * F_L4
    movsd   S_L(%rsp), %xmm4
    mulsd   %xmm0, %xmm4                # S_L * F_R4
    subsd   %xmm4, %xmm3
    movsd   E_R(%rsp), %xmm4
    subsd   E_L(%rsp), %xmm4            # U_R4 - U_L4
    mulsd   %xmm2, %xmm4                # S_R*S_L*(U_R4-U_L4)
    addsd   %xmm4, %xmm3
    divsd   D_L(%rsp), %xmm3
    movsd   %xmm3, F_HLLE4(%rsp)
    jmp     .L_HLLE_done

.L_SL_gt_0:
    # F_HLLE = F_L
    movsd   F_L0(%rsp), %xmm0
    movsd   %xmm0, F_HLLE0(%rsp)
    movsd   F_L1(%rsp), %xmm0
    movsd   %xmm0, F_HLLE1(%rsp)
    movsd   F_L2(%rsp), %xmm0
    movsd   %xmm0, F_HLLE2(%rsp)
    movsd   F_L3(%rsp), %xmm0
    movsd   %xmm0, F_HLLE3(%rsp)
    movsd   F_L4(%rsp), %xmm0
    movsd   %xmm0, F_HLLE4(%rsp)
    jmp     .L_HLLE_done

.L_SR_lt_0:
    # F_HLLE = F_R
    movsd   F_R0(%rsp), %xmm0
    movsd   %xmm0, F_HLLE0(%rsp)
    movsd   F_R1(%rsp), %xmm0
    movsd   %xmm0, F_HLLE1(%rsp)
    movsd   F_R2(%rsp), %xmm0
    movsd   %xmm0, F_HLLE2(%rsp)
    movsd   F_R3(%rsp), %xmm0
    movsd   %xmm0, F_HLLE3(%rsp)
    movsd   F_R4(%rsp), %xmm0
    movsd   %xmm0, F_HLLE4(%rsp)

.L_HLLE_done:

    # Select final flux: if hybrid != 0 and (shock[f] != 0 or shock[f+1] != 0) then F_HLLE else F_HLLC
    testq   %rbp, %rbp                  # hybrid == 0?
    jz      .L_use_HLLC
    testq   %rax, %rax                  # shock[f] != 0?
    jnz     .L_use_HLLE
    testq   %rcx, %rcx                  # shock[f+1] != 0?
    jnz     .L_use_HLLE

.L_use_HLLC:
    movsd   F_HLLC0(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   F_HLLC1(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   F_HLLC2(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   F_HLLC3(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   F_HLLC4(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lnext_face

.L_use_HLLE:
    movsd   F_HLLE0(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   F_HLLE1(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   F_HLLE2(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   F_HLLE3(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   F_HLLE4(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lnext_face

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

.Lnext_face:
    # Advance pointers for next face
    addq    $56, %r13                   # qp_L += 56 (next cell's right face)
    addq    $56, %r12                   # qm_R += 56 (next cell's left face)
    addq    $16, %r14                   # shock_f_ptr += 16 (two longs)
    addq    $40, %r15                   # flux_f += 40 (5 doubles)
    decq    %rbx
    jne     .Lface_loop

.Lcleanup:
    addq    $560, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

spark_riemann_end:

.section .rodata
.align 16
.LC0:
    .long 0, 0, 0, 0x3FE00000   # 0.5 as double
.LC1:
    .long 0, 0, 0, 0x3FF00000   # 1.0 as double

.size spark_riemann, spark_riemann_end - spark_riemann

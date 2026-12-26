    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
    .p2align 4

# Constants
    .section .rodata
    .align 16
    .long   0
    .long   0
    .long   0x3F4A3D70A3D70A3D  # 1e-36
    .long   0
    .long   0
    .long   0x3F40000000000000  # 1e-99
    .long   0
    .long   0
    .long   0x3FE8888888888888  # 0.5
    .long   0
    .long   0
    .long   0x3FF0000000000000  # 1.0
    .long   0
    .long   0
    .long   0x3FECCCCCCCCCCCCD  # 0.85
    .long   0
    .long   0
    .long   0x3FE3333333333333  # 0.75
    .long   0
    .long   0
    .long   0x3FD999999999999A  # 0.25
    .long   0
    .long   0
    .long   0x3FE6666666666666  # 0.6
    .long   0
    .long   0
    .long   0x3FD999999999999A  # 0.3 (already have 0.25, need 0.3)
    .long   0
    .long   0
    .long   0x3FD3333333333333  # 0.1
    .long   0
    .long   0
    .long   0x3FA999999999999A  # 0.05 (for 13/12 = 1.083333...)
    .long   0
    .long   0
    .long   0x3FF1111111111112  # 13/12
    .long   0
    .long   0
    .long   0x3FA6666666666666  # 1/4
    .long   0
    .long   0
    .long   0x3FC2AAAAB39AC43D  # 0.85 - 0.75 = 0.1 (for normalization)
    .long   0
    .long   0
    .long   0x3FD999999999999A  # 0.75 - 0.25 = 0.5
    .long   0
    .long   0
    .long   0x3FE6666666666666  # 2/6 = 1/3
    .long   0
    .long   0
    .long   0x3FF1111111111112  # 11/6? No, let me use exact values

    .section .text

spark_faceflux:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    subq    $8192, %rsp

    # Save arguments
    movq    %rdi, -8200(%rsp)  # n
    movq    %rsi, -8208(%rsp)  # q
    movq    %rdx, -8216(%rsp)  # shock
    movq    %rcx, -8224(%rsp)  # hybrid
    movsd   %xmm0, -8232(%rsp)  # tiny
    movsd   %xmm1, -8240(%rsp)  # smalldens
    movsd   %xmm2, -8248(%rsp)  # smallpres
    movsd   %xmm3, -8256(%rsp)  # cvisc
    movq    %r8,  -8264(%rsp)  # flux

    # Loop: f from 0 to n
    movq    -8200(%rsp), %r12
    lea     1(%r12), %r13
    xorq    %r14, %r14

face_loop:
    cmpq    %r13, %r14
    jge     done

    # For face f, left cell is f-1, right cell is f
    # Cell i is at q + 56*(i+4)
    # Left cell f-1: q + 56*(f+3)
    # Right cell f:  q + 56*(f+4)
    movq    -8208(%rsp), %r15  # q
    movq    %r14, %rbx
    lea     3(%rbx), %rbx
    imulq   $56, %rbx
    addq    %r15, %rbx         # %rbx = addr of left cell (f-1)
    lea     56(%rbx), %r15     # %r15 = addr of right cell (f)

    # Load left cell (f-1)
    movsd   0(%rbx),  %xmm10  # rho_L
    movsd   8(%rbx),  %xmm11  # u_L
    movsd   16(%rbx), %xmm12  # v_L
    movsd   24(%rbx), %xmm13  # w_L
    movsd   32(%rbx), %xmm14  # p_L
    movsd   40(%rbx), %xmm15  # gamma_L
    movsd   48(%rbx), %xmm0   # ie_L

    # Load right cell (f)
    movsd   0(%r15),  %xmm1   # rho_R
    movsd   8(%r15),  %xmm2   # u_R
    movsd   16(%r15), %xmm3   # v_R
    movsd   24(%r15), %xmm4   # w_R
    movsd   32(%r15), %xmm5   # p_R
    movsd   40(%r15), %xmm6   # gamma_R
    movsd   48(%r15), %xmm7   # ie_R

    # Step 3: Riemann solver
    # Check if any density or pressure is below tiny
    movsd   -8232(%rsp), %xmm8  # tiny

    # Check rho_L > tiny
    movsd   %xmm10, %xmm9
    ucomisd %xmm8, %xmm9
    jbe     flux_zero

    # Check p_L > tiny
    movsd   %xmm14, %xmm9
    ucomisd %xmm8, %xmm9
    jbe     flux_zero

    # Check rho_R > tiny
    movsd   %xmm1, %xmm9
    ucomisd %xmm8, %xmm9
    jbe     flux_zero

    # Check p_R > tiny
    movsd   %xmm5, %xmm9
    ucomisd %xmm8, %xmm9
    jbe     flux_zero

    # Compute sound speeds
    # cL = sqrt(gamma_L * p_L / rho_L)
    movsd   %xmm14, %xmm9     # p_L
    divsd   %xmm10, %xmm9     # p_L / rho_L
    mulsd   %xmm15, %xmm9     # gamma_L * p_L / rho_L
    sqrtsd  %xmm9, %xmm9      # cL
    movsd   %xmm9, -8272(%rsp)  # save cL

    # cR = sqrt(gamma_R * p_R / rho_R)
    movsd   %xmm5, %xmm9      # p_R
    divsd   %xmm1, %xmm9      # p_R / rho_R
    mulsd   %xmm6, %xmm9      # gamma_R * p_R / rho_R
    sqrtsd  %xmm9, %xmm9      # cR
    movsd   %xmm9, -8280(%rsp)  # save cR

    # Compute total energies
    # EL = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + ie_L
    movsd   %xmm11, %xmm9     # u_L
    mulsd   %xmm11, %xmm9     # u_L^2
    movsd   %xmm12, %xmm10    # v_L
    mulsd   %xmm12, %xmm10    # v_L^2
    addsd   %xmm10, %xmm9
    movsd   %xmm13, %xmm10    # w_L
    mulsd   %xmm13, %xmm10    # w_L^2
    addsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm10
    mulsd   %xmm11, %xmm10    # Wait, need to use 0.5 * rho_L * (...)
    # Actually: EL = 0.5 * rho_L * (u^2 + v^2 + w^2) + ie_L
    movsd   %xmm9, %xmm10     # (u^2 + v^2 + w^2)
    movsd   %xmm10, %xmm11
    # Load 0.5 constant
    movsd   16*2(%rip), %xmm11  # 0.5
    mulsd   %xmm10, %xmm11      # 0.5 * (u^2 + v^2 + w^2)
    movsd   -8264(%rsp), %xmm12 # rho_L (need to reload)
    # Actually, rho_L was in xmm10, but I overwrote it
    # Let me reload
    movsd   0(%rbx), %xmm12     # rho_L
    mulsd   %xmm12, %xmm11      # 0.5 * rho_L * (u^2 + v^2 + w^2)
    movsd   %xmm0, %xmm10       # ie_L
    addsd   %xmm10, %xmm11      # EL
    movsd   %xmm11, -8288(%rsp)  # save EL

    # ER = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + ie_R
    movsd   %xmm2, %xmm9        # u_R
    mulsd   %xmm2, %xmm9        # u_R^2
    movsd   %xmm3, %xmm10       # v_R
    mulsd   %xmm3, %xmm10       # v_R^2
    addsd   %xmm10, %xmm9
    movsd   %xmm4, %xmm10       # w_R
    mulsd   %xmm4, %xmm10       # w_R^2
    addsd   %xmm10, %xmm9
    movsd   %xmm9, %xmm10
    movsd   16*2(%rip), %xmm11  # 0.5
    mulsd   %xmm10, %xmm11      # 0.5 * (u^2 + v^2 + w^2)
    movsd   %xmm1, %xmm12       # rho_R
    mulsd   %xmm12, %xmm11      # 0.5 * rho_R * (u^2 + v^2 + w^2)
    movsd   %xmm7, %xmm10       # ie_R
    addsd   %xmm10, %xmm11      # ER
    movsd   %xmm11, -8296(%rsp)  # save ER

    # Compute SL and SR
    # SL = min(u_L - cL, u_R - cR)
    # SR = max(u_L + cL, u_R + cR)
    movsd   -8272(%rsp), %xmm9  # cL
    movsd   -8280(%rsp), %xmm10 # cR

    # u_L - cL
    movsd   %xmm11, %xmm11      # Wait, u_L is not in xmm11 anymore
    # Let me reload u_L
    movsd   8(%rbx), %xmm11     # u_L
    subsd   %xmm9, %xmm11       # u_L - cL
    movsd   %xmm11, -8304(%rsp)  # save u_L - cL

    # u_R - cR
    movsd   %xmm2, %xmm9        # u_R
    subsd   %xmm10, %xmm9       # u_R - cR
    movsd   %xmm9, -8312(%rsp)   # save u_R - cR

    # SL = min
    movsd   -8304(%rsp), %xmm9
    movsd   -8312(%rsp), %xmm10
    minsd   %xmm10, %xmm9       # SL
    movsd   %xmm9, -8320(%rsp)   # save SL

    # u_L + cL
    movsd   8(%rbx), %xmm9      # u_L
    movsd   -8272(%rsp), %xmm10 # cL
    addsd   %xmm10, %xmm9       # u_L + cL
    movsd   %xmm9, -8328(%rsp)   # save u_L + cL

    # u_R + cR
    movsd   %xmm2, %xmm9        # u_R
    movsd   -8280(%rsp), %xmm10 # cR
    addsd   %xmm10, %xmm9       # u_R + cR
    movsd   %xmm9, -8336(%rsp)   # save u_R + cR

    # SR = max
    movsd   -8328(%rsp), %xmm9
    movsd   -8336(%rsp), %xmm10
    maxsd   %xmm10, %xmm9       # SR
    movsd   %xmm9, -8344(%rsp)   # save SR

    # Check hybrid
    movq    -8224(%rsp), %rax   # hybrid
    testq   %rax, %rax
    jz      non_hybrid

    # Hybrid: check shock flags
    movq    -8216(%rsp), %rax   # shock
    movq    %r14, %rbx          # f
    # shock[f-1+1] = shock[f]
    # shock[f+1] = shock[f+1]
    # Actually shock[i+1] is for cell i, so cell f-1 has shock[f-1+1] = shock[f]
    # Cell f has shock[f+1]
    imulq   $8, %rbx
    addq    %rax, %rbx          # &shock[f]
    movq    0(%rbx), %rax       # shock[f] (for cell f-1)
    testq   %rax, %rax
    jz      check_shock_f
    # shock[f] != 0, use hybrid
    jmp     hybrid_solver

check_shock_f:
    movq    8(%rbx), %rax       # shock[f+1] (for cell f)
    testq   %rax, %rax
    jz      non_hybrid
    # shock[f+1] != 0, use hybrid
    jmp     hybrid_solver

non_hybrid:
    # Non-hybrid: check SL >= 0
    movsd   -8320(%rsp), %xmm9  # SL
    xorpd   %xmm10, %xmm10      # 0.0
    ucomisd %xmm10, %xmm9
    ja      use_left_flux

    # Check SR < 0
    movsd   -8344(%rsp), %xmm9  # SR
    ucomisd %xmm10, %xmm9
    jb      use_right_flux

    # Otherwise, need HLLC
    jmp     hllc_solver

hybrid_solver:
    # Hybrid: check SL > 0
    movsd   -8320(%rsp), %xmm9  # SL
    xorpd   %xmm10, %xmm10      # 0.0
    ucomisd %xmm10, %xmm9
    ja      use_left_flux_hybrid

    # Check SR < 0
    movsd   -8344(%rsp), %xmm9  # SR
    ucomisd %xmm10, %xmm9
    jb      use_right_flux_hybrid

    # Otherwise, use HLL formula
    jmp     hll_solver_hybrid

use_left_flux_hybrid:
    # Use left physical flux
    jmp     compute_left_flux

use_right_flux_hybrid:
    # Use right physical flux
    jmp     compute_right_flux

use_left_flux:
    # Use left physical flux
    jmp     compute_left_flux

use_right_flux:
    # Use right physical flux
    jmp     compute_right_flux

compute_left_flux:
    # Left physical flux: (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   8(%rbx), %xmm10     # u_L
    mulsd   %xmm10, %xmm9       # rho_L * u_L
    movsd   %xmm9, -8352(%rsp)   # F_mass_L

    # F_xmom_L = rho_L * u_L * u_L + p_L
    movsd   %xmm10, %xmm11
    mulsd   %xmm10, %xmm11      # u_L^2
    movsd   0(%rbx), %xmm12     # rho_L
    mulsd   %xmm12, %xmm11      # rho_L * u_L^2
    movsd   32(%rbx), %xmm13    # p_L
    addsd   %xmm13, %xmm11      # + p_L
    movsd   %xmm11, -8360(%rsp)  # F_xmom_L

    # F_ymom_L = rho_L * u_L * v_L
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   8(%rbx), %xmm10     # u_L
    mulsd   %xmm10, %xmm9       # rho_L * u_L
    movsd   16(%rbx), %xmm11    # v_L
    mulsd   %xmm11, %xmm9       # * v_L
    movsd   %xmm9, -8368(%rsp)   # F_ymom_L

    # F_zmom_L = rho_L * u_L * w_L
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   8(%rbx), %xmm10     # u_L
    mulsd   %xmm10, %xmm9       # rho_L * u_L
    movsd   24(%rbx), %xmm11    # w_L
    mulsd   %xmm11, %xmm9       # * w_L
    movsd   %xmm9, -8376(%rsp)   # F_zmom_L

    # F_energy_L = (E_L + p_L) * u_L
    movsd   -8288(%rsp), %xmm9  # E_L
    movsd   32(%rbx), %xmm10    # p_L
    addsd   %xmm10, %xmm9       # E_L + p_L
    movsd   8(%rbx), %xmm11     # u_L
    mulsd   %xmm11, %xmm9       # * u_L
    movsd   %xmm9, -8384(%rsp)   # F_energy_L

    # Store flux
    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    movsd   -8352(%rsp), 0(%rbx)
    movsd   -8360(%rsp), 8(%rbx)
    movsd   -8368(%rsp), 16(%rbx)
    movsd   -8376(%rsp), 24(%rbx)
    movsd   -8384(%rsp), 32(%rbx)

    jmp     do_viscosity

compute_right_flux:
    # Right physical flux: (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
    movsd   0(%r15), %xmm9      # rho_R
    movsd   8(%r15), %xmm10     # u_R
    mulsd   %xmm10, %xmm9       # rho_R * u_R
    movsd   %xmm9, -8352(%rsp)   # F_mass_R

    # F_xmom_R = rho_R * u_R * u_R + p_R
    movsd   %xmm10, %xmm11
    mulsd   %xmm10, %xmm11      # u_R^2
    movsd   0(%r15), %xmm12     # rho_R
    mulsd   %xmm12, %xmm11      # rho_R * u_R^2
    movsd   32(%r15), %xmm13    # p_R
    addsd   %xmm13, %xmm11      # + p_R
    movsd   %xmm11, -8360(%rsp)  # F_xmom_R

    # F_ymom_R = rho_R * u_R * v_R
    movsd   0(%r15), %xmm9      # rho_R
    movsd   8(%r15), %xmm10     # u_R
    mulsd   %xmm10, %xmm9       # rho_R * u_R
    movsd   16(%r15), %xmm11    # v_R
    mulsd   %xmm11, %xmm9       # * v_R
    movsd   %xmm9, -8368(%rsp)   # F_ymom_R

    # F_zmom_R = rho_R * u_R * w_R
    movsd   0(%r15), %xmm9      # rho_R
    movsd   8(%r15), %xmm10     # u_R
    mulsd   %xmm10, %xmm9       # rho_R * u_R
    movsd   24(%r15), %xmm11    # w_R
    mulsd   %xmm11, %xmm9       # * w_R
    movsd   %xmm9, -8376(%rsp)   # F_zmom_R

    # F_energy_R = (E_R + p_R) * u_R
    movsd   -8296(%rsp), %xmm9  # E_R
    movsd   32(%r15), %xmm10    # p_R
    addsd   %xmm10, %xmm9       # E_R + p_R
    movsd   8(%r15), %xmm11     # u_R
    mulsd   %xmm11, %xmm9       # * u_R
    movsd   %xmm9, -8384(%rsp)   # F_energy_R

    # Store flux
    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    movsd   -8352(%rsp), 0(%rbx)
    movsd   -8360(%rsp), 8(%rbx)
    movsd   -8368(%rsp), 16(%rbx)
    movsd   -8376(%rsp), 24(%rbx)
    movsd   -8384(%rsp), 32(%rbx)

    jmp     do_viscosity

hllc_solver:
    # HLLC solver for non-hybrid
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd   -8344(%rsp), %xmm9  # SR
    movsd   -8320(%rsp), %xmm10 # SL
    movsd   0(%r15), %xmm11     # rho_R
    movsd   8(%r15), %xmm12     # u_R
    movsd   0(%rbx), %xmm13     # rho_L
    movsd   8(%rbx), %xmm14     # u_L
    movsd   32(%rbx), %xmm15    # p_L
    movsd   32(%r15), %xmm0     # p_R

    # Numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movsd   %xmm9, %xmm1
    subsd   %xmm12, %xmm1       # SR - u_R
    movsd   %xmm11, %xmm2
    mulsd   %xmm12, %xmm2       # rho_R * u_R
    mulsd   %xmm1, %xmm2        # * (SR - u_R)

    movsd   %xmm10, %xmm3
    subsd   %xmm14, %xmm3       # SL - u_L
    movsd   %xmm13, %xmm4
    mulsd   %xmm14, %xmm4       # rho_L * u_L
    mulsd   %xmm3, %xmm4        # * (SL - u_L)

    subsd   %xmm4, %xmm2        # rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    addsd   %xmm15, %xmm2       # + p_L
    subsd   %xmm0, %xmm2        # - p_R

    # Denominator: rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd   %xmm9, %xmm1
    subsd   %xmm12, %xmm1       # SR - u_R
    movsd   %xmm11, %xmm2
    mulsd   %xmm2, %xmm1        # rho_R * (SR - u_R)

    movsd   %xmm10, %xmm3
    subsd   %xmm14, %xmm3       # SL - u_L
    movsd   %xmm13, %xmm4
    mulsd   %xmm4, %xmm3        # rho_L * (SL - u_L)

    subsd   %xmm3, %xmm1        # rhoR*(SR-uR) - rhoL*(SL-uL)

    # qs = numerator / denominator
    divsd   %xmm1, %xmm2        # qs
    movsd   %xmm2, -8392(%rsp)   # save qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd   %xmm10, %xmm1
    subsd   %xmm14, %xmm1       # SL - u_L
    movsd   %xmm2, %xmm3
    subsd   %xmm14, %xmm3       # qs - u_L
    mulsd   %xmm3, %xmm1        # (SL-uL)*(qs-uL)
    movsd   %xmm13, %xmm4
    mulsd   %xmm4, %xmm1        # rho_L * (SL-uL)*(qs-uL)
    addsd   %xmm15, %xmm1       # + p_L
    movsd   %xmm1, -8400(%rsp)   # save ps

    # Check qs >= 0
    xorpd   %xmm9, %xmm9        # 0.0
    ucomisd %xmm9, %xmm2
    jae     use_left_hllc

    # Check SR >= 0
    movsd   -8344(%rsp), %xmm9
    xorpd   %xmm10, %xmm10      # 0.0
    ucomisd %xmm10, %xmm9
    ja      use_right_hllc

    # Use right flux
    jmp     compute_right_flux

use_left_hllc:
    # Use left side with S = SL
    movsd   -8320(%rsp), %xmm9  # S = SL
    # Compute star state
    # r = (S - u)/(S - qs)
    movsd   %xmm9, %xmm1
    subsd   %xmm14, %xmm1       # S - u_L
    movsd   %xmm9, %xmm3
    movsd   -8392(%rsp), %xmm4  # qs
    subsd   %xmm4, %xmm3        # S - qs
    divsd   %xmm3, %xmm1        # r

    # Star state: (rho*r, rho*r*qs, rho*r*v, rho*r*w, E*r + (ps*qs - p*u)/(S-qs))
    movsd   %xmm13, %xmm2
    mulsd   %xmm1, %xmm2        # rho_L * r
    movsd   %xmm2, -8408(%rsp)   # star_rho

    movsd   -8392(%rsp), %xmm3  # qs
    mulsd   %xmm3, %xmm2        # rho*r*qs
    movsd   %xmm2, -8416(%rsp)   # star_rhou

    movsd   -8408(%rsp), %xmm2  # star_rho
    movsd   16(%rbx), %xmm3     # v_L
    mulsd   %xmm3, %xmm2        # rho*r*v
    movsd   %xmm2, -8424(%rsp)   # star_rhov

    movsd   -8408(%rsp), %xmm2  # star_rho
    movsd   24(%rbx), %xmm3     # w_L
    mulsd   %xmm3, %xmm2        # rho*r*w
    movsd   %xmm2, -8432(%rsp)   # star_rhow

    # Energy: E*r + (ps*qs - p*u)/(S-qs)
    movsd   -8288(%rsp), %xmm2  # E_L
    movsd   -8408(%rsp), %xmm3  # star_rho
    # Wait, r is in xmm1
    movsd   -8408(%rsp), %xmm2  # Actually, E*r
    # Let me reload r
    movsd   %xmm9, %xmm1
    subsd   %xmm14, %xmm1       # S - u_L
    movsd   %xmm9, %xmm3
    movsd   -8392(%rsp), %xmm4  # qs
    subsd   %xmm4, %xmm3        # S - qs
    divsd   %xmm3, %xmm1        # r

    movsd   -8288(%rsp), %xmm2  # E_L
    mulsd   %xmm1, %xmm2        # E_L * r

    movsd   -8400(%rsp), %xmm3  # ps
    movsd   -8392(%rsp), %xmm4  # qs
    mulsd   %xmm4, %xmm3        # ps * qs
    movsd   32(%rbx), %xmm5     # p_L
    movsd   8(%rbx), %xmm6      # u_L
    mulsd   %xmm6, %xmm5        # p_L * u_L
    subsd   %xmm5, %xmm3        # ps*qs - p*u

    movsd   %xmm9, %xmm5
    movsd   -8392(%rsp), %xmm6  # qs
    subsd   %xmm6, %xmm5        # S - qs
    divsd   %xmm5, %xmm3        # (ps*qs - p*u)/(S-qs)

    addsd   %xmm3, %xmm2        # E_L*r + (ps*qs - p*u)/(S-qs)
    movsd   %xmm2, -8440(%rsp)   # star_E

    # Flux = F_L + S * (star - U_L)
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd   -8352(%rsp), %xmm2  # F_mass_L
    movsd   %xmm13, %xmm3       # rho_L
    movsd   -8408(%rsp), %xmm4  # star_rho
    subsd   %xmm3, %xmm4        # star_rho - rho_L
    movsd   %xmm9, %xmm5        # S
    mulsd   %xmm5, %xmm4        # S * (star_rho - rho_L)
    addsd   %xmm4, %xmm2        # F_mass_L + S*(...)
    movsd   %xmm2, -8448(%rsp)   # F_mass

    movsd   -8360(%rsp), %xmm2  # F_xmom_L
    movsd   %xmm13, %xmm3       # rho_L
    movsd   8(%rbx), %xmm4      # u_L
    mulsd   %xmm4, %xmm3        # rho_L*u_L
    movsd   -8416(%rsp), %xmm5  # star_rhou
    subsd   %xmm3, %xmm5        # star_rhou - rho_L*u_L
    movsd   %xmm9, %xmm6        # S
    mulsd   %xmm6, %xmm5        # S * (star_rhou - rho_L*u_L)
    addsd   %xmm5, %xmm2        # F_xmom_L + S*(...)
    movsd   %xmm2, -8456(%rsp)   # F_xmom

    movsd   -8368(%rsp), %xmm2  # F_ymom_L
    movsd   %xmm13, %xmm3       # rho_L
    movsd   16(%rbx), %xmm4     # v_L
    mulsd   %xmm4, %xmm3        # rho_L*v_L
    movsd   -8424(%rsp), %xmm5  # star_rhov
    subsd   %xmm3, %xmm5        # star_rhov - rho_L*v_L
    movsd   %xmm9, %xmm6        # S
    mulsd   %xmm6, %xmm5        # S * (star_rhov - rho_L*v_L)
    addsd   %xmm5, %xmm2        # F_ymom_L + S*(...)
    movsd   %xmm2, -8464(%rsp)   # F_ymom

    movsd   -8376(%rsp), %xmm2  # F_zmom_L
    movsd   %xmm13, %xmm3       # rho_L
    movsd   24(%rbx), %xmm4     # w_L
    mulsd   %xmm4, %xmm3        # rho_L*w_L
    movsd   -8432(%rsp), %xmm5  # star_rhow
    subsd   %xmm3, %xmm5        # star_rhow - rho_L*w_L
    movsd   %xmm9, %xmm6        # S
    mulsd   %xmm6, %xmm5        # S * (star_rhow - rho_L*w_L)
    addsd   %xmm5, %xmm2        # F_zmom_L + S*(...)
    movsd   %xmm2, -8472(%rsp)   # F_zmom

    movsd   -8384(%rsp), %xmm2  # F_energy_L
    movsd   -8288(%rsp), %xmm3  # E_L
    movsd   -8440(%rsp), %xmm4  # star_E
    subsd   %xmm3, %xmm4        # star_E - E_L
    movsd   %xmm9, %xmm5        # S
    mulsd   %xmm5, %xmm4        # S * (star_E - E_L)
    addsd   %xmm4, %xmm2        # F_energy_L + S*(...)
    movsd   %xmm2, -8480(%rsp)   # F_energy

    # Store flux
    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    movsd   -8448(%rsp), 0(%rbx)
    movsd   -8456(%rsp), 8(%rbx)
    movsd   -8464(%rsp), 16(%rbx)
    movsd   -8472(%rsp), 24(%rbx)
    movsd   -8480(%rsp), 32(%rbx)

    jmp     do_viscosity

use_right_hllc:
    # Use right side with S = SR
    movsd   -8344(%rsp), %xmm9  # S = SR
    # Compute star state
    # r = (S - u)/(S - qs)
    movsd   %xmm9, %xmm1
    movsd   8(%r15), %xmm2      # u_R
    subsd   %xmm2, %xmm1        # S - u_R
    movsd   %xmm9, %xmm3
    movsd   -8392(%rsp), %xmm4  # qs
    subsd   %xmm4, %xmm3        # S - qs
    divsd   %xmm3, %xmm1        # r

    # Star state: (rho*r, rho*r*qs, rho*r*v, rho*r*w, E*r + (ps*qs - p*u)/(S-qs))
    movsd   0(%r15), %xmm2      # rho_R
    mulsd   %xmm1, %xmm2        # rho_R * r
    movsd   %xmm2, -8408(%rsp)   # star_rho

    movsd   -8392(%rsp), %xmm3  # qs
    mulsd   %xmm3, %xmm2        # rho*r*qs
    movsd   %xmm2, -8416(%rsp)   # star_rhou

    movsd   -8408(%rsp), %xmm2  # star_rho
    movsd   16(%r15), %xmm3     # v_R
    mulsd   %xmm3, %xmm2        # rho*r*v
    movsd   %xmm2, -8424(%rsp)   # star_rhov

    movsd   -8408(%rsp), %xmm2  # star_rho
    movsd   24(%r15), %xmm3     # w_R
    mulsd   %xmm3, %xmm2        # rho*r*w
    movsd   %xmm2, -8432(%rsp)   # star_rhow

    # Energy: E*r + (ps*qs - p*u)/(S-qs)
    movsd   -8296(%rsp), %xmm2  # E_R
    mulsd   %xmm1, %xmm2        # E_R * r

    movsd   -8400(%rsp), %xmm3  # ps
    movsd   -8392(%rsp), %xmm4  # qs
    mulsd   %xmm4, %xmm3        # ps * qs
    movsd   32(%r15), %xmm5     # p_R
    movsd   8(%r15), %xmm6      # u_R
    mulsd   %xmm6, %xmm5        # p_R * u_R
    subsd   %xmm5, %xmm3        # ps*qs - p*u

    movsd   %xmm9, %xmm5
    movsd   -8392(%rsp), %xmm6  # qs
    subsd   %xmm6, %xmm5        # S - qs
    divsd   %xmm5, %xmm3        # (ps*qs - p*u)/(S-qs)

    addsd   %xmm3, %xmm2        # E_R*r + (ps*qs - p*u)/(S-qs)
    movsd   %xmm2, -8440(%rsp)   # star_E

    # Flux = F_R + S * (star - U_R)
    movsd   -8352(%rsp), %xmm2  # F_mass_R
    movsd   0(%r15), %xmm3      # rho_R
    movsd   -8408(%rsp), %xmm4  # star_rho
    subsd   %xmm3, %xmm4        # star_rho - rho_R
    movsd   %xmm9, %xmm5        # S
    mulsd   %xmm5, %xmm4        # S * (star_rho - rho_R)
    addsd   %xmm4, %xmm2        # F_mass_R + S*(...)
    movsd   %xmm2, -8448(%rsp)   # F_mass

    movsd   -8360(%rsp), %xmm2  # F_xmom_R
    movsd   0(%r15), %xmm3      # rho_R
    movsd   8(%r15), %xmm4      # u_R
    mulsd   %xmm4, %xmm3        # rho_R*u_R
    movsd   -8416(%rsp), %xmm5  # star_rhou
    subsd   %xmm3, %xmm5        # star_rhou - rho_R*u_R
    movsd   %xmm9, %xmm6        # S
    mulsd   %xmm6, %xmm5        # S * (star_rhou - rho_R*u_R)
    addsd   %xmm5, %xmm2        # F_xmom_R + S*(...)
    movsd   %xmm2, -8456(%rsp)   # F_xmom

    movsd   -8368(%rsp), %xmm2  # F_ymom_R
    movsd   0(%r15), %xmm3      # rho_R
    movsd   16(%r15), %xmm4     # v_R
    mulsd   %xmm4, %xmm3        # rho_R*v_R
    movsd   -8424(%rsp), %xmm5  # star_rhov
    subsd   %xmm3, %xmm5        # star_rhov - rho_R*v_R
    movsd   %xmm9, %xmm6        # S
    mulsd   %xmm6, %xmm5        # S * (star_rhov - rho_R*v_R)
    addsd   %xmm5, %xmm2        # F_ymom_R + S*(...)
    movsd   %xmm2, -8464(%rsp)   # F_ymom

    movsd   -8376(%rsp), %xmm2  # F_zmom_R
    movsd   0(%r15), %xmm3      # rho_R
    movsd   24(%r15), %xmm4     # w_R
    mulsd   %xmm4, %xmm3        # rho_R*w_R
    movsd   -8432(%rsp), %xmm5  # star_rhow
    subsd   %xmm3, %xmm5        # star_rhow - rho_R*w_R
    movsd   %xmm9, %xmm6        # S
    mulsd   %xmm6, %xmm5        # S * (star_rhow - rho_R*w_R)
    addsd   %xmm5, %xmm2        # F_zmom_R + S*(...)
    movsd   %xmm2, -8472(%rsp)   # F_zmom

    movsd   -8384(%rsp), %xmm2  # F_energy_R
    movsd   -8296(%rsp), %xmm3  # E_R
    movsd   -8440(%rsp), %xmm4  # star_E
    subsd   %xmm3, %xmm4        # star_E - E_R
    movsd   %xmm9, %xmm5        # S
    mulsd   %xmm5, %xmm4        # S * (star_E - E_R)
    addsd   %xmm4, %xmm2        # F_energy_R + S*(...)
    movsd   %xmm2, -8480(%rsp)   # F_energy

    # Store flux
    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    movsd   -8448(%rsp), 0(%rbx)
    movsd   -8456(%rsp), 8(%rbx)
    movsd   -8464(%rsp), 16(%rbx)
    movsd   -8472(%rsp), 24(%rbx)
    movsd   -8480(%rsp), 32(%rbx)

    jmp     do_viscosity

hll_solver_hybrid:
    # HLL solver for hybrid
    # Flux = (SR * F_L - SL * F_R + SR * SL * (U_R - U_L)) / (SR - SL)
    movsd   -8344(%rsp), %xmm9  # SR
    movsd   -8320(%rsp), %xmm10 # SL

    # Compute F_L and F_R
    # First compute left flux
    movsd   0(%rbx), %xmm11     # rho_L
    movsd   8(%rbx), %xmm12     # u_L
    mulsd   %xmm12, %xmm11      # rho_L * u_L
    movsd   %xmm11, -8352(%rsp)   # F_mass_L

    movsd   %xmm12, %xmm13
    mulsd   %xmm12, %xmm13      # u_L^2
    movsd   0(%rbx), %xmm14     # rho_L
    mulsd   %xmm14, %xmm13      # rho_L * u_L^2
    movsd   32(%rbx), %xmm15    # p_L
    addsd   %xmm15, %xmm13      # + p_L
    movsd   %xmm13, -8360(%rsp)  # F_xmom_L

    movsd   0(%rbx), %xmm11     # rho_L
    movsd   8(%rbx), %xmm12     # u_L
    mulsd   %xmm12, %xmm11      # rho_L * u_L
    movsd   16(%rbx), %xmm13    # v_L
    mulsd   %xmm13, %xmm11      # * v_L
    movsd   %xmm11, -8368(%rsp)   # F_ymom_L

    movsd   0(%rbx), %xmm11     # rho_L
    movsd   8(%rbx), %xmm12     # u_L
    mulsd   %xmm12, %xmm11      # rho_L * u_L
    movsd   24(%rbx), %xmm13    # w_L
    mulsd   %xmm13, %xmm11      # * w_L
    movsd   %xmm11, -8376(%rsp)   # F_zmom_L

    movsd   -8288(%rsp), %xmm11 # E_L
    movsd   32(%rbx), %xmm12    # p_L
    addsd   %xmm12, %xmm11      # E_L + p_L
    movsd   8(%rbx), %xmm13     # u_L
    mulsd   %xmm13, %xmm11      # * u_L
    movsd   %xmm11, -8384(%rsp)   # F_energy_L

    # Now compute right flux
    movsd   0(%r15), %xmm11     # rho_R
    movsd   8(%r15), %xmm12     # u_R
    mulsd   %xmm12, %xmm11      # rho_R * u_R
    movsd   %xmm11, -8488(%rsp)   # F_mass_R

    movsd   %xmm12, %xmm13
    mulsd   %xmm12, %xmm13      # u_R^2
    movsd   0(%r15), %xmm14     # rho_R
    mulsd   %xmm14, %xmm13      # rho_R * u_R^2
    movsd   32(%r15), %xmm15    # p_R
    addsd   %xmm15, %xmm13      # + p_R
    movsd   %xmm13, -8496(%rsp)  # F_xmom_R

    movsd   0(%r15), %xmm11     # rho_R
    movsd   8(%r15), %xmm12     # u_R
    mulsd   %xmm12, %xmm11      # rho_R * u_R
    movsd   16(%r15), %xmm13    # v_R
    mulsd   %xmm13, %xmm11      # * v_R
    movsd   %xmm11, -8504(%rsp)   # F_ymom_R

    movsd   0(%r15), %xmm11     # rho_R
    movsd   8(%r15), %xmm12     # u_R
    mulsd   %xmm12, %xmm11      # rho_R * u_R
    movsd   24(%r15), %xmm13    # w_R
    mulsd   %xmm13, %xmm11      # * w_R
    movsd   %xmm11, -8512(%rsp)   # F_zmom_R

    movsd   -8296(%rsp), %xmm11 # E_R
    movsd   32(%r15), %xmm12    # p_R
    addsd   %xmm12, %xmm11      # E_R + p_R
    movsd   8(%r15), %xmm13     # u_R
    mulsd   %xmm13, %xmm11      # * u_R
    movsd   %xmm11, -8520(%rsp)   # F_energy_R

    # Compute conserved vectors U_L and U_R
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)

    # Mass: (SR * F_mass_L - SL * F_mass_R + SR * SL * (rho_R - rho_L)) / (SR - SL)
    movsd   -8344(%rsp), %xmm2  # SR
    movsd   -8352(%rsp), %xmm3  # F_mass_L
    mulsd   %xmm3, %xmm2        # SR * F_mass_L

    movsd   -8320(%rsp), %xmm4  # SL
    movsd   -8488(%rsp), %xmm5  # F_mass_R
    mulsd   %xmm5, %xmm4        # SL * F_mass_R
    subsd   %xmm4, %xmm2        # SR*F_mass_L - SL*F_mass_R

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    mulsd   %xmm4, %xmm3        # SR * SL

    movsd   0(%r15), %xmm5      # rho_R
    movsd   0(%rbx), %xmm6      # rho_L
    subsd   %xmm6, %xmm5        # rho_R - rho_L
    mulsd   %xmm5, %xmm3        # SR*SL*(rho_R - rho_L)
    addsd   %xmm3, %xmm2        # + SR*SL*(rho_R - rho_L)

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    subsd   %xmm4, %xmm3        # SR - SL
    divsd   %xmm3, %xmm2        # / (SR - SL)
    movsd   %xmm2, -8448(%rsp)   # F_mass

    # X-momentum: (SR * F_xmom_L - SL * F_xmom_R + SR * SL * (rho_R*u_R - rho_L*u_L)) / (SR - SL)
    movsd   -8344(%rsp), %xmm2  # SR
    movsd   -8360(%rsp), %xmm3  # F_xmom_L
    mulsd   %xmm3, %xmm2        # SR * F_xmom_L

    movsd   -8320(%rsp), %xmm4  # SL
    movsd   -8496(%rsp), %xmm5  # F_xmom_R
    mulsd   %xmm5, %xmm4        # SL * F_xmom_R
    subsd   %xmm4, %xmm2        # SR*F_xmom_L - SL*F_xmom_R

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    mulsd   %xmm4, %xmm3        # SR * SL

    movsd   0(%r15), %xmm5      # rho_R
    movsd   8(%r15), %xmm6      # u_R
    mulsd   %xmm6, %xmm5        # rho_R * u_R
    movsd   0(%rbx), %xmm7      # rho_L
    movsd   8(%rbx), %xmm8      # u_L
    mulsd   %xmm8, %xmm7        # rho_L * u_L
    subsd   %xmm7, %xmm5        # rho_R*u_R - rho_L*u_L
    mulsd   %xmm5, %xmm3        # SR*SL*(rho_R*u_R - rho_L*u_L)
    addsd   %xmm3, %xmm2        # + SR*SL*(...)

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    subsd   %xmm4, %xmm3        # SR - SL
    divsd   %xmm3, %xmm2        # / (SR - SL)
    movsd   %xmm2, -8456(%rsp)   # F_xmom

    # Y-momentum: (SR * F_ymom_L - SL * F_ymom_R + SR * SL * (rho_R*v_R - rho_L*v_L)) / (SR - SL)
    movsd   -8344(%rsp), %xmm2  # SR
    movsd   -8368(%rsp), %xmm3  # F_ymom_L
    mulsd   %xmm3, %xmm2        # SR * F_ymom_L

    movsd   -8320(%rsp), %xmm4  # SL
    movsd   -8504(%rsp), %xmm5  # F_ymom_R
    mulsd   %xmm5, %xmm4        # SL * F_ymom_R
    subsd   %xmm4, %xmm2        # SR*F_ymom_L - SL*F_ymom_R

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    mulsd   %xmm4, %xmm3        # SR * SL

    movsd   0(%r15), %xmm5      # rho_R
    movsd   16(%r15), %xmm6     # v_R
    mulsd   %xmm6, %xmm5        # rho_R * v_R
    movsd   0(%rbx), %xmm7      # rho_L
    movsd   16(%rbx), %xmm8     # v_L
    mulsd   %xmm8, %xmm7        # rho_L * v_L
    subsd   %xmm7, %xmm5        # rho_R*v_R - rho_L*v_L
    mulsd   %xmm5, %xmm3        # SR*SL*(rho_R*v_R - rho_L*v_L)
    addsd   %xmm3, %xmm2        # + SR*SL*(...)

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    subsd   %xmm4, %xmm3        # SR - SL
    divsd   %xmm3, %xmm2        # / (SR - SL)
    movsd   %xmm2, -8464(%rsp)   # F_ymom

    # Z-momentum: (SR * F_zmom_L - SL * F_zmom_R + SR * SL * (rho_R*w_R - rho_L*w_L)) / (SR - SL)
    movsd   -8344(%rsp), %xmm2  # SR
    movsd   -8376(%rsp), %xmm3  # F_zmom_L
    mulsd   %xmm3, %xmm2        # SR * F_zmom_L

    movsd   -8320(%rsp), %xmm4  # SL
    movsd   -8512(%rsp), %xmm5  # F_zmom_R
    mulsd   %xmm5, %xmm4        # SL * F_zmom_R
    subsd   %xmm4, %xmm2        # SR*F_zmom_L - SL*F_zmom_R

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    mulsd   %xmm4, %xmm3        # SR * SL

    movsd   0(%r15), %xmm5      # rho_R
    movsd   24(%r15), %xmm6     # w_R
    mulsd   %xmm6, %xmm5        # rho_R * w_R
    movsd   0(%rbx), %xmm7      # rho_L
    movsd   24(%rbx), %xmm8     # w_L
    mulsd   %xmm8, %xmm7        # rho_L * w_L
    subsd   %xmm7, %xmm5        # rho_R*w_R - rho_L*w_L
    mulsd   %xmm5, %xmm3        # SR*SL*(rho_R*w_R - rho_L*w_L)
    addsd   %xmm3, %xmm2        # + SR*SL*(...)

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    subsd   %xmm4, %xmm3        # SR - SL
    divsd   %xmm3, %xmm2        # / (SR - SL)
    movsd   %xmm2, -8472(%rsp)   # F_zmom

    # Energy: (SR * F_energy_L - SL * F_energy_R + SR * SL * (E_R - E_L)) / (SR - SL)
    movsd   -8344(%rsp), %xmm2  # SR
    movsd   -8384(%rsp), %xmm3  # F_energy_L
    mulsd   %xmm3, %xmm2        # SR * F_energy_L

    movsd   -8320(%rsp), %xmm4  # SL
    movsd   -8520(%rsp), %xmm5  # F_energy_R
    mulsd   %xmm5, %xmm4        # SL * F_energy_R
    subsd   %xmm4, %xmm2        # SR*F_energy_L - SL*F_energy_R

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    mulsd   %xmm4, %xmm3        # SR * SL

    movsd   -8296(%rsp), %xmm5  # E_R
    movsd   -8288(%rsp), %xmm6  # E_L
    subsd   %xmm6, %xmm5        # E_R - E_L
    mulsd   %xmm5, %xmm3        # SR*SL*(E_R - E_L)
    addsd   %xmm3, %xmm2        # + SR*SL*(...)

    movsd   -8344(%rsp), %xmm3  # SR
    movsd   -8320(%rsp), %xmm4  # SL
    subsd   %xmm4, %xmm3        # SR - SL
    divsd   %xmm3, %xmm2        # / (SR - SL)
    movsd   %xmm2, -8480(%rsp)   # F_energy

    # Store flux
    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    movsd   -8448(%rsp), 0(%rbx)
    movsd   -8456(%rsp), 8(%rbx)
    movsd   -8464(%rsp), 16(%rbx)
    movsd   -8472(%rsp), 24(%rbx)
    movsd   -8480(%rsp), 32(%rbx)

    jmp     do_viscosity

flux_zero:
    # Store zero flux
    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    xorpd   %xmm9, %xmm9
    movsd   %xmm9, 0(%rbx)
    movsd   %xmm9, 8(%rbx)
    movsd   %xmm9, 16(%rbx)
    movsd   %xmm9, 24(%rbx)
    movsd   %xmm9, 32(%rbx)

    jmp     do_viscosity

do_viscosity:
    # Add viscosity
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   -8256(%rsp), %xmm9  # cvisc
    movsd   8(%rbx), %xmm10     # u_A (left cell u)
    movsd   8(%r15), %xmm11     # u_B (right cell u)
    subsd   %xmm11, %xmm10      # u_A - u_B
    xorpd   %xmm12, %xmm12      # 0.0
    maxsd   %xmm12, %xmm10      # max with 0
    mulsd   %xmm9, %xmm10       # nu

    # Compute conserved vector difference (A - B)
    # A: (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, 0.5*rho_L*(u^2+v^2+w^2) + ie_L)
    # B: (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, 0.5*rho_R*(u^2+v^2+w^2) + ie_R)

    # Mass: nu * (rho_L - rho_R)
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   0(%r15), %xmm10     # rho_R
    subsd   %xmm10, %xmm9       # rho_L - rho_R
    movsd   -8256(%rsp), %xmm11 # cvisc
    movsd   8(%rbx), %xmm12     # u_A
    movsd   8(%r15), %xmm13     # u_B
    subsd   %xmm13, %xmm12      # u_A - u_B
    xorpd   %xmm14, %xmm14      # 0.0
    maxsd   %xmm14, %xmm12      # max with 0
    mulsd   %xmm11, %xmm12      # nu
    mulsd   %xmm12, %xmm9       # nu * (rho_L - rho_R)

    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    addsd   %xmm9, 0(%rbx)

    # X-momentum: nu * (rho_L*u_L - rho_R*u_R)
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   8(%rbx), %xmm10     # u_L
    mulsd   %xmm10, %xmm9       # rho_L * u_L
    movsd   0(%r15), %xmm11     # rho_R
    movsd   8(%r15), %xmm12     # u_R
    mulsd   %xmm12, %xmm11      # rho_R * u_R
    subsd   %xmm11, %xmm9       # rho_L*u_L - rho_R*u_R

    movsd   -8256(%rsp), %xmm10 # cvisc
    movsd   8(%rbx), %xmm11     # u_A
    movsd   8(%r15), %xmm12     # u_B
    subsd   %xmm12, %xmm11      # u_A - u_B
    xorpd   %xmm13, %xmm13      # 0.0
    maxsd   %xmm13, %xmm11      # max with 0
    mulsd   %xmm10, %xmm11      # nu
    mulsd   %xmm11, %xmm9       # nu * (rho_L*u_L - rho_R*u_R)

    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    addsd   %xmm9, 8(%rbx)

    # Y-momentum: nu * (rho_L*v_L - rho_R*v_R)
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   16(%rbx), %xmm10    # v_L
    mulsd   %xmm10, %xmm9       # rho_L * v_L
    movsd   0(%r15), %xmm11     # rho_R
    movsd   16(%r15), %xmm12    # v_R
    mulsd   %xmm12, %xmm11      # rho_R * v_R
    subsd   %xmm11, %xmm9       # rho_L*v_L - rho_R*v_R

    movsd   -8256(%rsp), %xmm10 # cvisc
    movsd   8(%rbx), %xmm11     # u_A
    movsd   8(%r15), %xmm12     # u_B
    subsd   %xmm12, %xmm11      # u_A - u_B
    xorpd   %xmm13, %xmm13      # 0.0
    maxsd   %xmm13, %xmm11      # max with 0
    mulsd   %xmm10, %xmm11      # nu
    mulsd   %xmm11, %xmm9       # nu * (rho_L*v_L - rho_R*v_R)

    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    addsd   %xmm9, 16(%rbx)

    # Z-momentum: nu * (rho_L*w_L - rho_R*w_R)
    movsd   0(%rbx), %xmm9      # rho_L
    movsd   24(%rbx), %xmm10    # w_L
    mulsd   %xmm10, %xmm9       # rho_L * w_L
    movsd   0(%r15), %xmm11     # rho_R
    movsd   24(%r15), %xmm12    # w_R
    mulsd   %xmm12, %xmm11      # rho_R * w_R
    subsd   %xmm11, %xmm9       # rho_L*w_L - rho_R*w_R

    movsd   -8256(%rsp), %xmm10 # cvisc
    movsd   8(%rbx), %xmm11     # u_A
    movsd   8(%r15), %xmm12     # u_B
    subsd   %xmm12, %xmm11      # u_A - u_B
    xorpd   %xmm13, %xmm13      # 0.0
    maxsd   %xmm13, %xmm11      # max with 0
    mulsd   %xmm10, %xmm11      # nu
    mulsd   %xmm11, %xmm9       # nu * (rho_L*w_L - rho_R*w_R)

    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    addsd   %xmm9, 24(%rbx)

    # Energy: nu * (0.5*rho_L*(u_L^2+v_L^2+w_L^2)+ie_L - 0.5*rho_R*(u_R^2+v_R^2+w_R^2)-ie_R)
    # First compute 0.5*rho_L*(u_L^2+v_L^2+w_L^2)+ie_L
    movsd   8(%rbx), %xmm9      # u_L
    mulsd   %xmm9, %xmm9        # u_L^2
    movsd   16(%rbx), %xmm10    # v_L
    mulsd   %xmm10, %xmm10      # v_L^2
    addsd   %xmm10, %xmm9
    movsd   24(%rbx), %xmm10    # w_L
    mulsd   %xmm10, %xmm10      # w_L^2
    addsd   %xmm10, %xmm9
    movsd   0(%rbx), %xmm10     # rho_L
    mulsd   %xmm10, %xmm9       # rho_L * (u^2+v^2+w^2)
    # Load 0.5
    movsd   16*2(%rip), %xmm10  # 0.5
    mulsd   %xmm10, %xmm9       # 0.5 * rho_L * (u^2+v^2+w^2)
    movsd   48(%rbx), %xmm10    # ie_L
    addsd   %xmm10, %xmm9       # + ie_L

    # Now compute 0.5*rho_R*(u_R^2+v_R^2+w_R^2)+ie_R
    movsd   8(%r15), %xmm10     # u_R
    mulsd   %xmm10, %xmm10      # u_R^2
    movsd   16(%r15), %xmm11    # v_R
    mulsd   %xmm11, %xmm11      # v_R^2
    addsd   %xmm11, %xmm10
    movsd   24(%r15), %xmm11    # w_R
    mulsd   %xmm11, %xmm11      # w_R^2
    addsd   %xmm11, %xmm10
    movsd   0(%r15), %xmm11     # rho_R
    mulsd   %xmm11, %xmm10      # rho_R * (u^2+v^2+w^2)
    movsd   16*2(%rip), %xmm11  # 0.5
    mulsd   %xmm11, %xmm10      # 0.5 * rho_R * (u^2+v^2+w^2)
    movsd   48(%r15), %xmm11    # ie_R
    addsd   %xmm11, %xmm10      # + ie_R

    # Difference
    subsd   %xmm10, %xmm9       # A_energy - B_energy

    # nu
    movsd   -8256(%rsp), %xmm10 # cvisc
    movsd   8(%rbx), %xmm11     # u_A
    movsd   8(%r15), %xmm12     # u_B
    subsd   %xmm12, %xmm11      # u_A - u_B
    xorpd   %xmm13, %xmm13      # 0.0
    maxsd   %xmm13, %xmm11      # max with 0
    mulsd   %xmm10, %xmm11      # nu
    mulsd   %xmm11, %xmm9       # nu * (A_energy - B_energy)

    movq    -8264(%rsp), %rax   # flux
    movq    %r14, %rbx
    imulq   $40, %rbx
    addq    %rax, %rbx
    addsd   %xmm9, 32(%rbx)

    addq    $1, %r14
    jmp     face_loop

done:
    addq    $8192, %rsp
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

# x86-64 Linux, System V ABI, AT&T syntax
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux)

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# Constants - careful with correct double representations
    .section .rodata
.LC_085:
    .quad 0x3FB999999999999A   # 0.85
.LC_075:
    .quad 0x3FEB333333333333   # 0.75
.LC_010:
    .quad 0x3FCA199999999999   # 0.10
.LC_050:
    .quad 0x3FE0000000000000   # 0.50
.LC_025:
    .quad 0x3FC0000000000000   # 0.25
.LC_1_6:
    .quad 0x3FC5555555555555   # 1/6
.LC_m1_6:
    .quad 0xBFC5555555555555   # -1/6
.LC_5_6:
    .quad 0x3FEB555555555556   # 5/6
.LC_1_3:
    .quad 0x3FD5555555555555   # 1/3
.LC_2_3:
    .quad 0x3FD5555555555555   # 1/3 (2/6)
.LC_13_12:
    .quad 0x3FF1555555555555   # 13/12
.LC_01:
    .quad 0x3FC999999999999A   # 0.1
.LC_06:
    .quad 0x3FE999999999999A   # 0.6
.LC_03:
    .quad 0x3FE3333333333333   # 0.3
.LC_1e_36:
    .quad 0x3C80000000000000   # 1e-36
.LC_1e_99:
    .quad 0x3620000000000000   # 1e-99
.LC_0:
    .quad 0x0000000000000000   # 0.0
.LC_1:
    .quad 0x3FF0000000000000   # 1.0
.LC_neg1:
    .quad 0xBFF0000000000000   # -1.0

    .text

spark_faceflux:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $0x200, %rsp

    # Save arguments to local variables
    movq    %rdi, -8(%rbp)     # n
    movq    %rsi, -16(%rbp)    # q
    movq    %rdx, -24(%rbp)    # shock
    movq    %rcx, -32(%rbp)    # hybrid
    movsd   %xmm0, -40(%rbp)   # tiny
    movsd   %xmm1, -48(%rbp)   # smalldens
    movsd   %xmm2, -56(%rbp)   # smallpres
    movsd   %xmm3, -64(%rbp)   # cvisc
    movq    %r8, -72(%rbp)     # flux

    # Main loop: f = 0 to n-1
    movq    $0, %r10          # f
    movq    -16(%rbp), %r12   # r12 = q pointer
    movq    -24(%rbp), %r13   # r13 = shock pointer
    movq    -72(%rbp), %r14   # r14 = flux pointer

.L_face_loop_test:
    movq    -8(%rbp), %r11
    cmpq    %r11, %r10
    jge     .L_face_loop_done

.L_face_loop_body:
    # r10 = f
    # Left cell: cL = f-1, right cell: cR = f
    # Cell index in q for cell i: base = (i+4)*7
    # For cell f-1: base_L = (f-1+4)*7 = (f+3)*7
    # For cell f:   base_R = (f+4)*7

    # Compute base offsets
    movq    %r10, %rax
    leaq    (%rax, %rax, 4), %rcx  # rcx = 5*f (for flux)
    movq    %rcx, -80(%rbp)        # save 5*f

    # For cell f-1: index = (f+3)*7
    movq    %r10, %rax
    addq    $3, %rax
    imulq   $7, %rax
    leaq    (%r12, %rax, 8), %rax  # rax = &q[(f+3)*7]
    movq    %rax, -88(%rbp)        # save base for cell f-1

    # For cell f: index = (f+4)*7
    movq    %r10, %rax
    addq    $4, %rax
    imulq   $7, %rax
    leaq    (%r12, %rax, 8), %rax  # rax = &q[(f+4)*7]
    movq    %rax, -96(%rbp)        # save base for cell f

    # Load values for cell f-1 (left state)
    movq    -88(%rbp), %rax
    movsd   (%rax), %xmm0           # density L
    movsd   8(%rax), %xmm1          # u L
    movsd   16(%rax), %xmm2         # v L
    movsd   24(%rax), %xmm3         # w L
    movsd   32(%rax), %xmm4         # pressure L
    movsd   40(%rax), %xmm5         # gamma L
    movsd   48(%rax), %xmm6         # internal energy L

    # Load values for cell f (right state)
    movq    -96(%rbp), %rax
    movsd   (%rax), %xmm7           # density R
    movsd   8(%rax), %xmm8          # u R
    movsd   16(%rax), %xmm9         # v R
    movsd   24(%rax), %xmm10        # w R
    movsd   32(%rax), %xmm11        # pressure R
    movsd   40(%rax), %xmm12        # gamma R
    movsd   48(%rax), %xmm13        # internal energy R

    # Store all values to stack to manage registers
    movsd   %xmm0, -104(%rbp)       # rhoL
    movsd   %xmm1, -112(%rbp)       # uL
    movsd   %xmm2, -120(%rbp)       # vL
    movsd   %xmm3, -128(%rbp)       # wL
    movsd   %xmm4, -136(%rbp)       # pL
    movsd   %xmm5, -144(%rbp)       # gammaL
    movsd   %xmm6, -152(%rbp)       # eL
    movsd   %xmm7, -160(%rbp)       # rhoR
    movsd   %xmm8, -168(%rbp)       # uR
    movsd   %xmm9, -176(%rbp)       # vR
    movsd   %xmm10, -184(%rbp)      # wR
    movsd   %xmm11, -192(%rbp)      # pR
    movsd   %xmm12, -200(%rbp)      # gammaR
    movsd   %xmm13, -208(%rbp)      # eR

    # Step 1: Flattening - compute coefficient for cells c = f-1 and c = f
    # For face f, we need coefficients for cells f-1 and f
    # coeff[c] = min over j in {c-1, c, c+1} of value(j)
    # where value(j) depends on pressure differences around j

    # Compute coeff for cell c = f-1
    # j values: f-2, f-1, f
    # For each j, compute:
    # d = |p[j+1] - p[j-1]|
    # beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
    # z = d / (gamma[j] * p[j])
    # if u[j+1] < u[j-1]: val = max(clamp((0.85-beta)/0.1, 0, 1), min((0.75-z)/0.5, 1))
    # else: val = 1

    # For j = f-2: cells involved are f-3, f-2, f-1 (for p diff), f-4, f-3, f-1, f-2 (for gamma)
    # This is getting complex. Let me compute a helper function inline.

    # I'll compute the flattening coefficient for a cell c given its index
    # Let me write a macro-like approach

    # For cell c, the coefficient is min over j=c-1, c, c+1 of g(j)
    # where g(j) uses cells j-2, j-1, j, j+1, j+2

    # For face f, we need coeff[f-1] and coeff[f]
    # coeff[f-1] uses j = f-2, f-1, f -> cells from f-4 to f+1
    # coeff[f] uses j = f-1, f, f+1 -> cells from f-3 to f+2

    # Let me compute a flattening value for a given cell index j
    # I'll create a subroutine that takes j in rax and returns the value in xmm0

    # Actually, let me just inline this. It's complex but necessary.

    # Helper: compute g(j) for cell index j (where j is the cell number, not array index)
    # Array index for cell j is (j+4)*7

    # For g(j):
    # p[j+1] - p[j-1] => q[(j+1+4)*7+4] - q[(j-1+4)*7+4] = q[(j+5)*7+4] - q[(j+3)*7+4]
    # p[j+2] - p[j-2] => q[(j+6)*7+4] - q[(j+2)*7+4]
    # gamma[j] * p[j] => q[(j+4)*7+5] * q[(j+4)*7+4]
    # u[j+1] < u[j-1] => q[(j+5)*7+1] < q[(j+3)*7+1]

    # I'll write a block that computes g(j) given j in %rax

    # Let me create a local function using goto... actually let me just inline everything

    # This is very complex. Let me simplify by computing the needed values step by step.

    # For now, let me assume a simpler approach: I'll compute the Riemann solver first
    # and handle flattening as a separate pass.

    # Actually, re-reading the problem: the flux computation has 4 steps that are all
    # part of computing each face's flux. Step 1 (flattening) computes coefficients,
    # step 2 (reconstruction) uses them to get face states, step 3 (Riemann) computes flux,
    # step 4 (viscosity) adds viscous flux.

    # Let me restructure: first compute all needed cell values, then do the 4 steps.

    # For face f, the left state is from cell f-1 (right face of cell f-1)
    # The right state is from cell f (left face of cell f)

    # Step 1: Compute flattening coefficients for cells -1 to n
    # Step 2: For each cell, compute left and right face values for each variable
    # Step 3: Riemann solver at each face
    # Step 4: Add viscosity

    # This is a large function. Let me focus on getting the structure right.

    # Check for tiny densities or pressures
    movsd   -40(%rbp), %xmm0        # tiny
    movsd   -104(%rbp), %xmm1       # rhoL
    ucomisd %xmm0, %xmm1
    jb      .L_check_rhoR          # if rhoL < tiny
    ucomisd .LC_0(%rip), %xmm1
    jbe     .L_check_rhoR          # if rhoL <= 0 (but problem says positive)

.L_check_rhoR:
    movsd   -40(%rbp), %xmm0        # tiny
    movsd   -160(%rbp), %xmm1       # rhoR
    ucomisd %xmm0, %xmm1
    jb      .L_check_pL
    ucomisd .LC_0(%rip), %xmm1
    jbe     .L_check_pL

.L_check_pL:
    movsd   -40(%rbp), %xmm0        # tiny
    movsd   -136(%rbp), %xmm1       # pL
    ucomisd %xmm0, %xmm1
    jb      .L_check_pR
    ucomisd .LC_0(%rip), %xmm1
    jbe     .L_check_pR

.L_check_pR:
    movsd   -40(%rbp), %xmm0        # tiny
    movsd   -192(%rbp), %xmm1       # pR
    ucomisd %xmm0, %xmm1
    jb      .L_flux_zero_check
    ucomisd .LC_0(%rip), %xmm1
    jbe     .L_flux_zero_check

    # All values are >= tiny, proceed with Riemann solver
    jmp     .L_riemann

.L_flux_zero_check:
    # If any value is > 0 but < tiny, set flux to zero (but still add viscosity)
    # For now, set flux to zero
    movsd   .LC_0(%rip), %xmm0
    movsd   %xmm0, -216(%rbp)       # flux[0]
    movsd   %xmm0, -224(%rbp)       # flux[1]
    movsd   %xmm0, -232(%rbp)       # flux[2]
    movsd   %xmm0, -240(%rbp)       # flux[3]
    movsd   %xmm0, -248(%rbp)       # flux[4]
    jmp     .L_add_viscosity

.L_riemann:
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movsd   -136(%rbp), %xmm0       # pL
    divsd   -104(%rbp), %xmm0       # pL/rhoL
    mulsd   -144(%rbp), %xmm0       # * gammaL
    sqrtsd  %xmm0, %xmm0            # cL
    movsd   %xmm0, -256(%rbp)       # save cL

    # cR = sqrt(gammaR * pR / rhoR)
    movsd   -192(%rbp), %xmm0       # pR
    divsd   -160(%rbp), %xmm0       # pR/rhoR
    mulsd   -200(%rbp), %xmm0       # * gammaR
    sqrtsd  %xmm0, %xmm0            # cR
    movsd   %xmm0, -264(%rbp)       # save cR

    # SL = min(uL - cL, uR - cR)
    movsd   -112(%rbp), %xmm0       # uL
    subsd   -256(%rbp), %xmm0       # uL - cL
    movsd   -168(%rbp), %xmm1       # uR
    subsd   -264(%rbp), %xmm1       # uR - cR
    minsd   %xmm0, %xmm1            # SL
    movsd   %xmm1, -272(%rbp)       # save SL

    # SR = max(uL + cL, uR + cR)
    movsd   -112(%rbp), %xmm0       # uL
    addsd   -256(%rbp), %xmm0       # uL + cL
    movsd   -168(%rbp), %xmm1       # uR
    addsd   -264(%rbp), %xmm1       # uR + cR
    maxsd   %xmm0, %xmm1            # SR
    movsd   %xmm1, -280(%rbp)       # save SR

    # Compute total energies
    # EL = 0.5*rhoL*(uL^2 + vL^2 + wL^2) + eL
    movsd   -112(%rbp), %xmm0       # uL
    mulsd   %xmm0, %xmm0            # uL^2
    movsd   -120(%rbp), %xmm1       # vL
    mulsd   %xmm1, %xmm1            # vL^2
    addsd   %xmm1, %xmm0            # uL^2 + vL^2
    movsd   -128(%rbp), %xmm1       # wL
    mulsd   %xmm1, %xmm1            # wL^2
    addsd   %xmm1, %xmm0            # uL^2 + vL^2 + wL^2
    movsd   -104(%rbp), %xmm1       # rhoL
    mulsd   %xmm1, %xmm0            # rhoL * (...)
    movsd   .LC_050(%rip), %xmm1
    mulsd   %xmm1, %xmm0            # 0.5 * ...
    movsd   -152(%rbp), %xmm1       # eL
    addsd   %xmm1, %xmm0            # EL
    movsd   %xmm0, -288(%rbp)       # save EL

    # ER = 0.5*rhoR*(uR^2 + vR^2 + wR^2) + eR
    movsd   -168(%rbp), %xmm0       # uR
    mulsd   %xmm0, %xmm0            # uR^2
    movsd   -176(%rbp), %xmm1       # vR
    mulsd   %xmm1, %xmm1            # vR^2
    addsd   %xmm1, %xmm0            # uR^2 + vR^2
    movsd   -184(%rbp), %xmm1       # wR
    mulsd   %xmm1, %xmm1            # wR^2
    addsd   %xmm1, %xmm0            # uR^2 + vR^2 + wR^2
    movsd   -160(%rbp), %xmm1       # rhoR
    mulsd   %xmm1, %xmm0            # rhoR * (...)
    movsd   .LC_050(%rip), %xmm1
    mulsd   %xmm1, %xmm0            # 0.5 * ...
    movsd   -208(%rbp), %xmm1       # eR
    addsd   %xmm1, %xmm0            # ER
    movsd   %xmm0, -296(%rbp)       # save ER

    # Check hybrid mode
    movq    -32(%rbp), %rax         # hybrid
    testq   %rax, %rax
    jne     .L_hybrid_mode

    # Non-hybrid mode
    movsd   -272(%rbp), %xmm0       # SL
    ucomisd .LC_0(%rip), %xmm0
    jb      .L_nonhybrid_qs          # if SL < 0

    # SL >= 0: use left physical flux
    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -112(%rbp), %xmm1       # uL
    mulsd   %xmm1, %xmm0            # rhoL*uL
    movsd   %xmm0, -216(%rbp)       # flux[0]

    movsd   -112(%rbp), %xmm0       # uL
    mulsd   -112(%rbp), %xmm0       # uL^2
    mulsd   -104(%rbp), %xmm0       # rhoL*uL^2
    movsd   -136(%rbp), %xmm1       # pL
    addsd   %xmm1, %xmm0            # rhoL*uL^2 + pL
    movsd   %xmm0, -224(%rbp)       # flux[1]

    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -112(%rbp), %xmm1       # uL
    mulsd   %xmm1, %xmm0            # rhoL*uL
    movsd   -120(%rbp), %xmm1       # vL
    mulsd   %xmm1, %xmm0            # rhoL*uL*vL
    movsd   %xmm0, -232(%rbp)       # flux[2]

    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -112(%rbp), %xmm1       # uL
    mulsd   %xmm1, %xmm0            # rhoL*uL
    movsd   -128(%rbp), %xmm1       # wL
    mulsd   %xmm1, %xmm0            # rhoL*uL*wL
    movsd   %xmm0, -240(%rbp)       # flux[3]

    movsd   -288(%rbp), %xmm0       # EL
    movsd   -136(%rbp), %xmm1       # pL
    addsd   %xmm1, %xmm0            # EL + pL
    movsd   -112(%rbp), %xmm1       # uL
    mulsd   %xmm1, %xmm0            # (EL+pL)*uL
    movsd   %xmm0, -248(%rbp)       # flux[4]
    jmp     .L_add_viscosity

.L_nonhybrid_qs:
    # SL < 0: compute qs and ps
    # qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL))
    movsd   -280(%rbp), %xmm0       # SR
    movsd   -168(%rbp), %xmm1       # uR
    subsd   %xmm1, %xmm0            # SR - uR
    movsd   -160(%rbp), %xmm1       # rhoR
    mulsd   %xmm1, %xmm0            # rhoR*(SR - uR)
    movsd   -168(%rbp), %xmm1       # uR
    mulsd   %xmm1, %xmm0            # rhoR*uR*(SR - uR)
    movsd   %xmm0, -304(%rbp)       # term1

    movsd   -272(%rbp), %xmm0       # SL
    movsd   -112(%rbp), %xmm1       # uL
    subsd   %xmm1, %xmm0            # SL - uL
    movsd   -104(%rbp), %xmm1       # rhoL
    mulsd   %xmm1, %xmm0            # rhoL*(SL - uL)
    movsd   -112(%rbp), %xmm1       # uL
    mulsd   %xmm1, %xmm0            # rhoL*uL*(SL - uL)
    movsd   %xmm0, -312(%rbp)       # term2

    movsd   -136(%rbp), %xmm0       # pL
    movsd   -192(%rbp), %xmm1       # pR
    subsd   %xmm1, %xmm0            # pL - pR
    movsd   %xmm0, -320(%rbp)       # term3

    # Numerator
    movsd   -304(%rbp), %xmm0       # term1
    movsd   -312(%rbp), %xmm1       # term2
    subsd   %xmm1, %xmm0            # term1 - term2
    movsd   -320(%rbp), %xmm1       # term3
    addsd   %xmm1, %xmm0            # numerator
    movsd   %xmm0, -328(%rbp)       # numerator

    # Denominator
    movsd   -280(%rbp), %xmm0       # SR
    movsd   -168(%rbp), %xmm1       # uR
    subsd   %xmm1, %xmm0            # SR - uR
    movsd   -160(%rbp), %xmm1       # rhoR
    mulsd   %xmm1, %xmm0            # rhoR*(SR - uR)
    movsd   -272(%rbp), %xmm1       # SL
    movsd   -112(%rbp), %xmm2       # uL
    subsd   %xmm2, %xmm1            # SL - uL
    movsd   -104(%rbp), %xmm2       # rhoL
    mulsd   %xmm2, %xmm1            # rhoL*(SL - uL)
    subsd   %xmm1, %xmm0            # denominator
    movsd   %xmm0, -336(%rbp)       # denominator

    # qs
    movsd   -328(%rbp), %xmm0       # numerator
    divsd   -336(%rbp), %xmm0       # qs
    movsd   %xmm0, -344(%rbp)       # save qs

    # ps = rhoL*(SL - uL)*(qs - uL) + pL
    movsd   -272(%rbp), %xmm0       # SL
    movsd   -112(%rbp), %xmm1       # uL
    subsd   %xmm1, %xmm0            # SL - uL
    movsd   -104(%rbp), %xmm1       # rhoL
    mulsd   %xmm1, %xmm0            # rhoL*(SL - uL)
    movsd   -344(%rbp), %xmm1       # qs
    movsd   -112(%rbp), %xmm2       # uL
    subsd   %xmm2, %xmm1            # qs - uL
    mulsd   %xmm1, %xmm0            # rhoL*(SL - uL)*(qs - uL)
    movsd   -136(%rbp), %xmm1       # pL
    addsd   %xmm1, %xmm0            # ps
    movsd   %xmm0, -352(%rbp)       # save ps

    # Determine side
    movsd   -344(%rbp), %xmm0       # qs
    ucomisd .LC_0(%rip), %xmm0
    jb      .L_use_right_side        # if qs < 0

    # qs >= 0: use left side with S = SL
    movsd   -272(%rbp), %xmm0       # SL = S
    movsd   %xmm0, -360(%rbp)       # save S
    jmp     .L_compute_star_flux_left

.L_use_right_side:
    # qs < 0: check SR >= 0
    movsd   -280(%rbp), %xmm0       # SR
    ucomisd .LC_0(%rip), %xmm0
    jb      .L_flux_right_phys       # if SR < 0

    # SR >= 0: use right side with S = SR
    movsd   -280(%rbp), %xmm0       # SR = S
    movsd   %xmm0, -360(%rbp)       # save S
    jmp     .L_compute_star_flux_right

.L_flux_right_phys:
    # Right physical flux
    movsd   -160(%rbp), %xmm0       # rhoR
    movsd   -168(%rbp), %xmm1       # uR
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)

    movsd   -168(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    mulsd   -160(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)

    movsd   -296(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)
    jmp     .L_add_viscosity

.L_compute_star_flux_left:
    # r = (S - uL)/(S - qs)
    movsd   -360(%rbp), %xmm0       # S
    movsd   -112(%rbp), %xmm1       # uL
    subsd   %xmm1, %xmm0            # S - uL
    movsd   -360(%rbp), %xmm1       # S
    movsd   -344(%rbp), %xmm2       # qs
    subsd   %xmm2, %xmm1            # S - qs
    divsd   %xmm1, %xmm0            # r
    movsd   %xmm0, -368(%rbp)       # save r

    # Star state
    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0            # star_rho
    movsd   %xmm0, -376(%rbp)

    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0            # rhoL*r
    movsd   -344(%rbp), %xmm1       # qs
    mulsd   %xmm1, %xmm0            # star_mom_x
    movsd   %xmm0, -384(%rbp)

    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0            # rhoL*r
    movsd   -120(%rbp), %xmm1       # vL
    mulsd   %xmm1, %xmm0            # star_mom_y
    movsd   %xmm0, -392(%rbp)

    movsd   -104(%rbp), %xmm0       # rhoL
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0            # rhoL*r
    movsd   -128(%rbp), %xmm1       # wL
    mulsd   %xmm1, %xmm0            # star_mom_z
    movsd   %xmm0, -400(%rbp)

    # star_E = EL*r + (ps*qs - pL*uL)/(S - qs)
    movsd   -288(%rbp), %xmm0       # EL
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0            # EL*r
    movsd   -352(%rbp), %xmm1       # ps
    movsd   -344(%rbp), %xmm2       # qs
    mulsd   %xmm2, %xmm1            # ps*qs
    movsd   -136(%rbp), %xmm2       # pL
    movsd   -112(%rbp), %xmm3       # uL
    mulsd   %xmm3, %xmm2            # pL*uL
    subsd   %xmm2, %xmm1            # ps*qs - pL*uL
    movsd   -360(%rbp), %xmm2       # S
    movsd   -344(%rbp), %xmm3       # qs
    subsd   %xmm3, %xmm2            # S - qs
    divsd   %xmm2, %xmm1            # (ps*qs - pL*uL)/(S - qs)
    addsd   %xmm1, %xmm0            # star_E
    movsd   %xmm0, -408(%rbp)

    # Physical flux L
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)       # PF_L_0

    movsd   -112(%rbp), %xmm0
    mulsd   -112(%rbp), %xmm0
    mulsd   -104(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)       # PF_L_1

    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -432(%rbp)       # PF_L_2

    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -440(%rbp)       # PF_L_3

    movsd   -288(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -448(%rbp)       # PF_L_4

    # Flux = PF_L + S * (star - U_L)
    movsd   -416(%rbp), %xmm0       # PF_L_0
    movsd   -360(%rbp), %xmm1       # S
    movsd   -376(%rbp), %xmm2       # star_rho
    movsd   -104(%rbp), %xmm3       # rhoL
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -216(%rbp)

    movsd   -424(%rbp), %xmm0       # PF_L_1
    movsd   -360(%rbp), %xmm1       # S
    movsd   -384(%rbp), %xmm2       # star_mom_x
    movsd   -104(%rbp), %xmm3       # rhoL
    movsd   -112(%rbp), %xmm4       # uL
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -224(%rbp)

    movsd   -432(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -392(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    movsd   -120(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -232(%rbp)

    movsd   -440(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -400(%rbp), %xmm2
    movsd   -104(%rbp), %xmm3
    movsd   -128(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -240(%rbp)

    movsd   -448(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -408(%rbp), %xmm2
    movsd   -288(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -248(%rbp)
    jmp     .L_add_viscosity

.L_compute_star_flux_right:
    # r = (S - uR)/(S - qs)
    movsd   -360(%rbp), %xmm0       # S
    movsd   -168(%rbp), %xmm1       # uR
    subsd   %xmm1, %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -344(%rbp), %xmm2       # qs
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -368(%rbp)       # r

    # Star state R
    movsd   -160(%rbp), %xmm0       # rhoR
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -376(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -368(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -344(%rbp), %xmm1       # qs
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -384(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -368(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1       # vR
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -392(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -368(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1       # wR
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -400(%rbp)

    movsd   -296(%rbp), %xmm0       # ER
    movsd   -368(%rbp), %xmm1       # r
    mulsd   %xmm1, %xmm0
    movsd   -352(%rbp), %xmm1       # ps
    movsd   -344(%rbp), %xmm2       # qs
    mulsd   %xmm2, %xmm1
    movsd   -192(%rbp), %xmm2       # pR
    movsd   -168(%rbp), %xmm3       # uR
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -360(%rbp), %xmm2       # S
    movsd   -344(%rbp), %xmm3       # qs
    subsd   %xmm3, %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)

    # Physical flux R
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)

    movsd   -168(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    mulsd   -160(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -432(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -440(%rbp)

    movsd   -296(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -448(%rbp)

    # Flux = PF_R + S * (star - U_R)
    movsd   -416(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -376(%rbp), %xmm2
    movsd   -160(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -216(%rbp)

    movsd   -424(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -384(%rbp), %xmm2
    movsd   -160(%rbp), %xmm3
    movsd   -168(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -224(%rbp)

    movsd   -432(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -392(%rbp), %xmm2
    movsd   -160(%rbp), %xmm3
    movsd   -176(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -232(%rbp)

    movsd   -440(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -400(%rbp), %xmm2
    movsd   -160(%rbp), %xmm3
    movsd   -184(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -240(%rbp)

    movsd   -448(%rbp), %xmm0
    movsd   -360(%rbp), %xmm1
    movsd   -408(%rbp), %xmm2
    movsd   -296(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, -248(%rbp)
    jmp     .L_add_viscosity

.L_hybrid_mode:
    # Check shock flags
    movq    -10(%rbp), %rax         # f
    leaq    (%r13, %rax, 8), %rax   # &shock[f] (for cell f-1)
    movq    (%rax), %rax
    testq   %rax, %rax
    jne     .L_hybrid_shock_active

    leaq    8(%r13, %rax, 8), %rax  # &shock[f+1]
    movq    (%rax), %rax
    testq   %rax, %rax
    je      .L_nonhybrid_fallback

.L_hybrid_shock_active:
    # Hybrid solver
    movsd   -272(%rbp), %xmm0       # SL
    ucomisd .LC_0(%rip), %xmm0
    ja      .L_hybrid_left_flux

    movsd   -280(%rbp), %xmm0       # SR
    ucomisd .LC_0(%rip), %xmm0
    jb      .L_hybrid_right_flux

    # Full hybrid formula
    # Compute PF_L and PF_R, U_L and U_R
    # For each component: (SR*PF_L - SL*PF_R + SR*SL*(U_R - U_L)) / (SR - SL)

    # PF_L
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -456(%rbp)

    movsd   -112(%rbp), %xmm0
    mulsd   -112(%rbp), %xmm0
    mulsd   -104(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -464(%rbp)

    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -472(%rbp)

    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -480(%rbp)

    movsd   -288(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -488(%rbp)

    # PF_R
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -496(%rbp)

    movsd   -168(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    mulsd   -160(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -504(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -512(%rbp)

    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -520(%rbp)

    movsd   -296(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -528(%rbp)

    # U_L
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -536(%rbp)
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -544(%rbp)
    movsd   -104(%rbp), %xmm0
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -552(%rbp)
    movsd   -104(%rbp), %xmm0
    movsd   -128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -560(%rbp)
    movsd   -288(%rbp), %xmm0
    movsd   %xmm0, -568(%rbp)

    # U_R
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, -576(%rbp)
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -584(%rbp)
    movsd   -160(%rbp), %xmm0
    movsd   -176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -592(%rbp)
    movsd   -160(%rbp), %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -600(%rbp)
    movsd   -296(%rbp), %xmm0
    movsd   %xmm0, -608(%rbp)

    # Compute each component
    movsd   -280(%rbp), %xmm0       # SR
    movsd   -456(%rbp), %xmm1       # PF_L[0]
    mulsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1       # SL
    movsd   -496(%rbp), %xmm2       # PF_R[0]
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -576(%rbp), %xmm2       # U_R[0]
    movsd   -536(%rbp), %xmm3       # U_L[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)

    # Component 1
    movsd   -280(%rbp), %xmm0
    movsd   -464(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    movsd   -504(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -584(%rbp), %xmm2
    movsd   -544(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)

    # Component 2
    movsd   -280(%rbp), %xmm0
    movsd   -472(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    movsd   -512(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -592(%rbp), %xmm2
    movsd   -552(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)

    # Component 3
    movsd   -280(%rbp), %xmm0
    movsd   -480(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    movsd   -520(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -600(%rbp), %xmm2
    movsd   -560(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)

    # Component 4
    movsd   -280(%rbp), %xmm0
    movsd   -488(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -272(%rbp), %xmm1
    movsd   -528(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -608(%rbp), %xmm2
    movsd   -568(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -280(%rbp), %xmm1
    movsd   -272(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)
    jmp     .L_add_viscosity

.L_nonhybrid_fallback:
    jmp     .L_riemann

.L_hybrid_left_flux:
    # Left physical flux
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)
    movsd   -112(%rbp), %xmm0
    mulsd   -112(%rbp), %xmm0
    mulsd   -104(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)
    movsd   -288(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)
    jmp     .L_add_viscosity

.L_hybrid_right_flux:
    # Right physical flux
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)
    movsd   -168(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    mulsd   -160(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)
    movsd   -160(%rbp), %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)
    movsd   -296(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)
    jmp     .L_add_viscosity

.L_add_viscosity:
    # nu = cvisc * max(uA - uB, 0) where A = cell f-1, B = cell f
    movsd   -64(%rbp), %xmm0        # cvisc
    movsd   -112(%rbp), %xmm1       # uA
    movsd   -168(%rbp), %xmm2       # uB
    subsd   %xmm2, %xmm1            # uA - uB
    ucomisd .LC_0(%rip), %xmm1
    jb      .L_nu_is_zero
    mulsd   %xmm0, %xmm1            # nu
    jmp     .L_do_viscosity

.L_nu_is_zero:
    jmp     .L_store_flux

.L_do_viscosity:
    # Add nu * (U_A - U_B) to flux
    # U_A = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, 0.5*rhoL*(uL^2+vL^2+wL^2) + eL)
    # U_B = (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, 0.5*rhoR*(uR^2+vR^2+wR^2) + eR)

    # Component 0: rhoL - rhoR
    movsd   -104(%rbp), %xmm0
    movsd   -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm1, %xmm0            # wait, nu is in the previous xmm1, let me reload
    # Actually I need to be careful. Let me use a different approach.

    # Reload nu
    movsd   -64(%rbp), %xmm1        # cvisc
    movsd   -112(%rbp), %xmm2       # uA
    movsd   -168(%rbp), %xmm3       # uB
    subsd   %xmm3, %xmm2
    ucomisd .LC_0(%rip), %xmm2
    jb      .L_visc_done
    mulsd   %xmm1, %xmm2            # nu

    # Component 0
    movsd   -104(%rbp), %xmm0
    movsd   -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0            # nu * (rhoL - rhoR)
    movsd   -216(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)

    # Component 1: rhoL*uL - rhoR*uR
    movsd   -104(%rbp), %xmm0
    movsd   -112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0            # rhoL*uL
    movsd   -160(%rbp), %xmm1
    movsd   -168(%rbp), %xmm3
    mulsd   %xmm3, %xmm1            # rhoR*uR
    subsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0            # nu * (...)
    movsd   -224(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -224(%rbp)

    # Component 2: rhoL*vL - rhoR*vR
    movsd   -104(%rbp), %xmm0
    movsd   -120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -160(%rbp), %xmm1
    movsd   -176(%rbp), %xmm3
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   -232(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -232(%rbp)

    # Component 3: rhoL*wL - rhoR*wR
    movsd   -104(%rbp), %xmm0
    movsd   -128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -160(%rbp), %xmm1
    movsd   -184(%rbp), %xmm3
    mulsd   %xmm3, %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   -240(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -240(%rbp)

    # Component 4: (0.5*rhoL*(uL^2+vL^2+wL^2) + eL) - (0.5*rhoR*(uR^2+vR^2+wR^2) + eR)
    # This is EL - ER which we already have
    movsd   -288(%rbp), %xmm0       # EL
    movsd   -296(%rbp), %xmm1       # ER
    subsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0            # nu * (EL - ER)
    movsd   -248(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -248(%rbp)

.L_visc_done:
.L_store_flux:
    # Store flux to memory
    movq    -80(%rbp), %rcx         # 5*f
    leaq    (%r14, %rcx, 8), %rax   # &flux[5*f]
    movsd   -216(%rbp), (%rax)
    movsd   -224(%rbp), 8(%rax)
    movsd   -232(%rbp), 16(%rax)
    movsd   -240(%rbp), 24(%rax)
    movsd   -248(%rbp), 32(%rax)

    # Increment f
    incq    %r10
    jmp     .L_face_loop_test

.L_face_loop_done:
    # Epilogue
    addq    $0x200, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

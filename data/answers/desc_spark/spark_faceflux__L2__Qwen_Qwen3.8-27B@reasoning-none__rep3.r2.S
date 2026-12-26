    .file   "spark_faceflux.S"
    .globl  spark_faceflux
    .type   spark_faceflux, @function

    # System V ABI x86-64 register args for
    # void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
    #                     double tiny, double smalldens, double smallpres,
    #                     double cvisc, double *flux)
    #
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux

    .section .rodata
    .align 8
.LC_eta:       .double 1e-99
.LC_one:       .double 1.0
.LC_zero:      .double 0.0
.LC_half:      .double 0.5
.LC_0_1:       .double 0.1
.LC_0_3:       .double 0.3
.LC_0_6:       .double 0.6
.LC_0_75:      .double 0.75
.LC_0_85:      .double 0.85
.LC_1e36:      .double 1e-36
.LC_2:         .double 2.0
.LC_3:         .double 3.0
.LC_1_6:       .double 0.16666666666666666
.LC_5_6:       .double 0.8333333333333333
.LC_1_3:       .double 0.3333333333333333
.LC_7_6:       .double 1.1666666666666667
.LC_11_6:      .double 1.8333333333333333
.LC_13_12:     .double 1.0833333333333333
.LC_0_25:      .double 0.25
.LC_0_10:      .double 0.1

    .text
spark_faceflux:
    push    rbp
    mov     rbp, rsp
    sub     rsp, 4096
    # Save callee-saved registers
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Save arguments to stack
    mov     [rbp-16], rdi      # n
    mov     [rbp-24], rsi      # q
    mov     [rbp-32], rdx      # shock
    mov     [rbp-40], rcx      # hybrid
    movsd   [rbp-48], xmm0     # tiny
    movsd   [rbp-56], xmm1    # smalldens
    movsd   [rbp-64], xmm2     # smallpres
    movsd   [rbp-72], xmm3     # cvisc
    mov     [rbp-80], r8       # flux

    # Load into callee-saved registers
    mov     r12, [rbp-16]     # r12 = n
    mov     r13, [rbp-24]     # r13 = q
    mov     r14, [rbp-32]     # r14 = shock
    mov     r15, [rbp-40]     # r15 = hybrid

    # Loop over faces f = 0..n
    xor     rax, rax          # rax = f

.Lface_loop:
    cmp     rax, r12
    jg      .Lface_done

    # Face f is between cell A = f-1 and cell B = f
    # Compute f_C for C = f-1 and C = f
    # f_C = min(f~_{C-1}, f~_C, f~_{C+1})
    # For C = f-1: need f~_{f-2}, f~_{f-1}, f~_f
    # For C = f: need f~_{f-1}, f~_f, f~_{f+1}

    # Store temporary values for f~ computation
    # We'll compute f~_j for j = f-2, f-1, f, f+1
    # and store in stack

    # Helper to compute f~_j given cell index in rdi
    # We'll inline this computation

    # f~_{f-2}
    lea     rdi, [rax-2]
    call    .Lftilde
    movsd   [rbp-96], xmm0     # f~_{f-2}

    # f~_{f-1}
    lea     rdi, [rax-1]
    call    .Lftilde
    movsd   [rbp-104], xmm0    # f~_{f-1}

    # f~_f
    mov     rdi, rax
    call    .Lftilde
    movsd   [rbp-112], xmm0    # f~_f

    # f~_{f+1}
    lea     rdi, [rax+1]
    call    .Lftilde
    movsd   [rbp-120], xmm0    # f~_{f+1}

    # f_{f-1} = min(f~_{f-2}, f~_{f-1}, f~_f)
    movsd   xmm0, [rbp-96]
    movsd   xmm1, [rbp-104]
    minsd   xmm0, xmm1
    movsd   xmm1, [rbp-112]
    minsd   xmm0, xmm1
    movsd   [rbp-128], xmm0   # f_{f-1}

    # f_f = min(f~_{f-1}, f~_f, f~_{f+1})
    movsd   xmm0, [rbp-104]
    movsd   xmm1, [rbp-112]
    minsd   xmm0, xmm1
    movsd   xmm1, [rbp-120]
    minsd   xmm0, xmm1
    movsd   [rbp-136], xmm0   # f_f

    # Now perform reconstruction for cell A = f-1 (Q+) and cell B = f (Q-)
    # Store Q+_A in [rbp-144..rbp-199] (7 doubles, 56 bytes)
    # Store Q-_B in [rbp-208..rbp-263] (7 doubles, 56 bytes)

    # Reconstruction for cell A = f-1 with f_C = [rbp-128]
    lea     rdi, [rax-1]
    movsd   xmm4, [rbp-128]
    call    .Lreconstruct_plus

    # Reconstruction for cell B = f with f_C = [rbp-136]
    mov     rdi, rax
    movsd   xmm4, [rbp-136]
    call    .Lreconstruct_minus

    # Apply density and pressure floors
    movsd   xmm0, [rbp-144]   # rho_L
    movsd   xmm1, [rbp-56]    # rho_min = smalldens
    maxsd   xmm0, xmm1
    movsd   [rbp-144], xmm0

    movsd   xmm0, [rbp-176]   # p_L
    movsd   xmm1, [rbp-64]    # p_min = smallpres
    maxsd   xmm0, xmm1
    movsd   [rbp-176], xmm0

    movsd   xmm0, [rbp-208]   # rho_R
    movsd   xmm1, [rbp-56]    # rho_min
    maxsd   xmm0, xmm1
    movsd   [rbp-208], xmm0

    movsd   xmm0, [rbp-240]   # p_R
    movsd   xmm1, [rbp-64]    # p_min
    maxsd   xmm0, xmm1
    movsd   [rbp-240], xmm0

    # Check for zero Riemann flux condition
    # (0 < rho_s < tau) or (0 < p_s < tau) for either side
    # If true, F^R = 0

    # Check rho_L
    movsd   xmm0, [rbp-144]
    xorpd   xmm1, xmm1
    ucomisd xmm0, xmm1
    jbe     .Lcheck_p_L
    movsd   xmm1, [rbp-48]    # tiny
    ucomisd xmm0, xmm1
    jae     .Lcheck_p_L
    jmp     .Lzero_flux

.Lcheck_p_L:
    # Check p_L
    movsd   xmm0, [rbp-176]
    ucomisd xmm0, xmm1
    jbe     .Lcheck_rho_R
    movsd   xmm1, [rbp-48]
    ucomisd xmm0, xmm1
    jae     .Lcheck_rho_R
    jmp     .Lzero_flux

.Lcheck_rho_R:
    # Check rho_R
    movsd   xmm0, [rbp-208]
    ucomisd xmm0, xmm1
    jbe     .Lcheck_p_R
    movsd   xmm1, [rbp-48]
    ucomisd xmm0, xmm1
    jae     .Lcheck_p_R
    jmp     .Lzero_flux

.Lcheck_p_R:
    # Check p_R
    movsd   xmm0, [rbp-240]
    ucomisd xmm0, xmm1
    jbe     .Lriemann_solve
    movsd   xmm1, [rbp-48]
    ucomisd xmm0, xmm1
    jae     .Lriemann_solve
    jmp     .Lzero_flux

.Lzero_flux:
    # F^R = 0
    movq    r8, [rbp-80]
    lea     r9, [rax*40]
    xor     r10, r10
    movq    [r8+r9+0*8], r10
    movq    [r8+r9+1*8], r10
    movq    [r8+r9+2*8], r10
    movq    [r8+r9+3*8], r10
    movq    [r8+r9+4*8], r10
    jmp     .Lapply_viscosity

.Lriemann_solve:
    # Compute a_L^2 = gamma_L * p_L / rho_L
    movsd   xmm0, [rbp-144]   # rho_L
    movsd   xmm1, [rbp-176]   # p_L
    movsd   xmm2, [rbp-184]   # gamma_L
    mulsd   xmm2, xmm1
    divsd   xmm2, xmm0
    movsd   [rbp-272], xmm2   # a_L^2

    # a_L = sqrt(a_L^2)
    sqrtsd  xmm2, [rbp-272]
    movsd   [rbp-280], xmm2   # a_L

    # a_R^2 = gamma_R * p_R / rho_R
    movsd   xmm0, [rbp-208]   # rho_R
    movsd   xmm1, [rbp-240]   # p_R
    movsd   xmm2, [rbp-248]   # gamma_R
    mulsd   xmm2, xmm1
    divsd   xmm2, xmm0
    movsd   [rbp-288], xmm2   # a_R^2

    # a_R = sqrt(a_R^2)
    sqrtsd  xmm2, [rbp-288]
    movsd   [rbp-296], xmm2   # a_R

    # S_L = min(u_L - a_L, u_R - a_R)
    movsd   xmm0, [rbp-152]   # u_L
    movsd   xmm1, [rbp-280]   # a_L
    subsd   xmm0, xmm1
    movsd   [rbp-304], xmm0

    movsd   xmm0, [rbp-216]   # u_R
    movsd   xmm1, [rbp-296]   # a_R
    subsd   xmm0, xmm1
    movsd   [rbp-312], xmm0

    movsd   xmm0, [rbp-304]
    movsd   xmm1, [rbp-312]
    minsd   xmm0, xmm1
    movsd   [rbp-320], xmm0   # S_L

    # S_R = max(u_L + a_L, u_R + a_R)
    movsd   xmm0, [rbp-152]   # u_L
    movsd   xmm1, [rbp-280]   # a_L
    addsd   xmm0, xmm1
    movsd   [rbp-328], xmm0

    movsd   xmm0, [rbp-216]   # u_R
    movsd   xmm1, [rbp-296]   # a_R
    addsd   xmm0, xmm1
    movsd   [rbp-336], xmm0

    movsd   xmm0, [rbp-328]
    movsd   xmm1, [rbp-336]
    maxsd   xmm0, xmm1
    movsd   [rbp-344], xmm0   # S_R

    # Check if hybrid != 0 and H (shock)
    cmp     r15, 0
    je      .Lstandard_riemann

    # Check H = (shock_A != 0) or (shock_B != 0)
    # A = f-1, shock_A = shock[f]
    # B = f, shock_B = shock[f+1]
    mov     r8, [rbp-32]      # shock pointer
    lea     r9, [rax*8]
    mov     r10, [r8+r9]
    test    r10, r10
    jnz     .Lhybrid_riemann
    mov     r10, [r8+r9+8]
    test    r10, r10
    jz      .Lstandard_riemann

.Lhybrid_riemann:
    # F^R = F_L if S_L > 0
    movsd   xmm0, [rbp-320]   # S_L
    xorpd   xmm1, xmm1
    ucomisd xmm0, xmm1
    ja      .Lhybrid_FL

    # F^R = F_R if S_L <= 0 and S_R < 0
    movsd   xmm0, [rbp-344]   # S_R
    ucomisd xmm0, xmm1
    jbe     .Lhybrid_FR

    # Otherwise: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    # Compute E_L = 0.5*rho_L*|u_L|^2 + eps_L
    movsd   xmm0, [rbp-152]   # u_L
    mulsd   xmm0, xmm0
    movsd   xmm1, [rbp-160]   # v_L
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1
    movsd   xmm1, [rbp-168]   # w_L
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1
    movsd   xmm1, [rbp-144]   # rho_L
    mulsd   xmm0, xmm1
    movsd   xmm1, [rip+.LC_half]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-192]   # eps_L
    addsd   xmm0, xmm1
    movsd   [rbp-352], xmm0   # E_L

    # F_L components
    movsd   xmm0, [rbp-144]
    movsd   xmm1, [rbp-152]
    mulsd   xmm0, xmm1
    movsd   [rbp-360], xmm0   # F_L[0]

    movsd   xmm0, [rbp-144]
    movsd   xmm1, [rbp-152]
    mulsd   xmm1, xmm1
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-176]
    addsd   xmm0, xmm1
    movsd   [rbp-368], xmm0   # F_L[1]

    movsd   xmm0, [rbp-144]
    movsd   xmm1, [rbp-152]
    mulsd   xmm1, [rbp-160]
    mulsd   xmm0, xmm1
    movsd   [rbp-376], xmm0   # F_L[2]

    movsd   xmm0, [rbp-144]
    movsd   xmm1, [rbp-152]
    mulsd   xmm1, [rbp-168]
    mulsd   xmm0, xmm1
    movsd   [rbp-384], xmm0   # F_L[3]

    movsd   xmm0, [rbp-352]
    movsd   xmm1, [rbp-176]
    addsd   xmm0, xmm1
    movsd   xmm1, [rbp-152]
    mulsd   xmm0, xmm1
    movsd   [rbp-392], xmm0   # F_L[4]

    # U_L = (rho_L, rho_L*u_L, E_L)
    movsd   [rbp-400], [rbp-144]
    movsd   [rbp-408], [rbp-360]
    movsd   [rbp-416], [rbp-352]

    # E_R
    movsd   xmm0, [rbp-216]
    mulsd   xmm0, xmm0
    movsd   xmm1, [rbp-224]
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1
    movsd   xmm1, [rbp-232]
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1
    movsd   xmm1, [rbp-208]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rip+.LC_half]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-256]
    addsd   xmm0, xmm1
    movsd   [rbp-424], xmm0   # E_R

    # F_R components
    movsd   xmm0, [rbp-208]
    movsd   xmm1, [rbp-216]
    mulsd   xmm0, xmm1
    movsd   [rbp-432], xmm0   # F_R[0]

    movsd   xmm0, [rbp-208]
    movsd   xmm1, [rbp-216]
    mulsd   xmm1, xmm1
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-240]
    addsd   xmm0, xmm1
    movsd   [rbp-440], xmm0   # F_R[1]

    movsd   xmm0, [rbp-208]
    movsd   xmm1, [rbp-216]
    mulsd   xmm1, [rbp-224]
    mulsd   xmm0, xmm1
    movsd   [rbp-448], xmm0   # F_R[2]

    movsd   xmm0, [rbp-208]
    movsd   xmm1, [rbp-216]
    mulsd   xmm1, [rbp-232]
    mulsd   xmm0, xmm1
    movsd   [rbp-456], xmm0   # F_R[3]

    movsd   xmm0, [rbp-424]
    movsd   xmm1, [rbp-240]
    addsd   xmm0, xmm1
    movsd   xmm1, [rbp-216]
    mulsd   xmm0, xmm1
    movsd   [rbp-464], xmm0   # F_R[4]

    # U_R
    movsd   [rbp-472], [rbp-208]
    movsd   [rbp-480], [rbp-432]
    movsd   [rbp-488], [rbp-424]

    # S_R - S_L
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-320]
    subsd   xmm0, xmm1
    movsd   [rbp-496], xmm0   # S_R - S_L

    # S_R * S_L
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-320]
    mulsd   xmm0, xmm1
    movsd   [rbp-504], xmm0

    # Compute for each component
    # Component 0
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-360]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-320]
    movsd   xmm2, [rbp-432]
    mulsd   xmm1, xmm2
    subsd   xmm0, xmm1
    movsd   xmm1, [rbp-504]
    movsd   xmm2, [rbp-472]
    movsd   xmm3, [rbp-400]
    subsd   xmm2, xmm3
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    divsd   xmm0, [rbp-496]
    movsd   [rbp-512], xmm0

    # Component 1
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-368]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-320]
    movsd   xmm2, [rbp-440]
    mulsd   xmm1, xmm2
    subsd   xmm0, xmm1
    movsd   xmm1, [rbp-504]
    movsd   xmm2, [rbp-480]
    movsd   xmm3, [rbp-408]
    subsd   xmm2, xmm3
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    divsd   xmm0, [rbp-496]
    movsd   [rbp-520], xmm0

    # Component 2
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-376]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-320]
    movsd   xmm2, [rbp-448]
    mulsd   xmm1, xmm2
    subsd   xmm0, xmm1
    movsd   xmm1, [rbp-504]
    movsd   xmm2, [rbp-224]
    movsd   xmm3, [rbp-160]
    mulsd   xmm2, xmm2
    mulsd   xmm2, [rbp-208]
    movsd   xmm3, [rbp-160]
    mulsd   xmm3, [rbp-144]
    subsd   xmm2, xmm3
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    divsd   xmm0, [rbp-496]
    movsd   [rbp-528], xmm0

    # Component 3
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-384]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-320]
    movsd   xmm2, [rbp-456]
    mulsd   xmm1, xmm2
    subsd   xmm0, xmm1
    movsd   xmm1, [rbp-504]
    movsd   xmm2, [rbp-232]
    mulsd   xmm2, [rbp-208]
    movsd   xmm3, [rbp-168]
    mulsd   xmm3, [rbp-144]
    subsd   xmm2, xmm3
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    divsd   xmm0, [rbp-496]
    movsd   [rbp-536], xmm0

    # Component 4
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-392]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-320]
    movsd   xmm2, [rbp-464]
    mulsd   xmm1, xmm2
    subsd   xmm0, xmm1
    movsd   xmm1, [rbp-504]
    movsd   xmm2, [rbp-488]
    movsd   xmm3, [rbp-416]
    subsd   xmm2, xmm3
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    divsd   xmm0, [rbp-496]
    movsd   [rbp-544], xmm0

    # Store results
    movq    r8, [rbp-80]
    lea     r9, [rax*40]
    movsd   xmm0, [rbp-512]
    movsd   [r8+r9+0*8], xmm0
    movsd   xmm0, [rbp-520]
    movsd   [r8+r9+1*8], xmm0
    movsd   xmm0, [rbp-528]
    movsd   [r8+r9+2*8], xmm0
    movsd   xmm0, [rbp-536]
    movsd   [r8+r9+3*8], xmm0
    movsd   xmm0, [rbp-544]
    movsd   [r8+r9+4*8], xmm0
    jmp     .Lapply_viscosity

.Lhybrid_FL:
    movq    r8, [rbp-80]
    lea     r9, [rax*40]
    movsd   xmm0, [rbp-360]
    movsd   [r8+r9+0*8], xmm0
    movsd   xmm0, [rbp-368]
    movsd   [r8+r9+1*8], xmm0
    movsd   xmm0, [rbp-376]
    movsd   [r8+r9+2*8], xmm0
    movsd   xmm0, [rbp-384]
    movsd   [r8+r9+3*8], xmm0
    movsd   xmm0, [rbp-392]
    movsd   [r8+r9+4*8], xmm0
    jmp     .Lapply_viscosity

.Lhybrid_FR:
    movq    r8, [rbp-80]
    lea     r9, [rax*40]
    movsd   xmm0, [rbp-432]
    movsd   [r8+r9+0*8], xmm0
    movsd   xmm0, [rbp-440]
    movsd   [r8+r9+1*8], xmm0
    movsd   xmm0, [rbp-448]
    movsd   [r8+r9+2*8], xmm0
    movsd   xmm0, [rbp-456]
    movsd   [r8+r9+3*8], xmm0
    movsd   xmm0, [rbp-464]
    movsd   [r8+r9+4*8], xmm0
    jmp     .Lapply_viscosity

.Lstandard_riemann:
    # F^R = F_L if S_L >= 0
    movsd   xmm0, [rbp-320]
    xorpd   xmm1, xmm1
    ucomisd xmm0, xmm1
    jae     .Lstd_FL

    # S_L < 0, compute q*
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L-p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    movsd   xmm0, [rbp-344]
    movsd   xmm1, [rbp-216]
    subsd   xmm0, xmm1
    movsd   [rbp-552], xmm0   # S_R-u_R

    movsd   xmm0, [rbp-320]
    movsd   xmm1, [rbp-152]
    subsd   xmm0, xmm1
    movsd   [rbp-560], xmm0   # S_L-u_L

    movsd   xmm0, [rbp-208]
    movsd   xmm1, [rbp-216]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-552]
    mulsd   xmm0, xmm1
    movsd   [rbp-568], xmm0

    movsd   xmm0, [rbp-144]
    movsd   xmm1, [rbp-152]
    mulsd   xmm0, xmm1
    movsd   xmm1, [rbp-560]
    mulsd   xmm0, xmm1
    movsd   [rbp-576], xmm0

    movsd   xmm0, [rbp-176]
    movsd   xmm1, [rbp-240]
    subsd   xmm0, xmm1
    movsd   [rbp-584], xmm0

    movsd   xmm0, [rbp-568]
    movsd   xmm1, [rbp-576]
    subsd   xmm0, xmm1
    movsd   xmm1, [rbp-584]
    addsd   xmm0, xmm1
    movsd   [rbp-592], xmm0

    movsd   xmm0, [rbp-208]
    movsd   xmm1, [rbp-552]
    mulsd   xmm0, xmm1
    movsd   [rbp-600], xmm0

    movsd   xmm0, [rbp-144]
    movsd   xmm1, [rbp-560]
    mulsd   xmm0, xmm1
    movsd   [rbp-608], xmm0

    movsd   xmm0, [rbp-600]
    movsd   xmm1, [rbp-608]
    subsd   xmm0, xmm1
    movsd   [rbp-616], xmm0

    movsd   xmm0, [rbp-592]
    divsd   xmm0, [rbp-616]
    movsd   [rbp-624], xmm0   # q*

    # Check q* >= 0
    xorpd   xmm1, xmm1
    ucomisd xmm0, xmm1
    jae     .Lstd_qpos

    # q* < 0, check S_R >= 0
    movsd   xmm0, [rbp-344]
    ucomisd xmm0, xmm1
    jae     .Lstd_SRpos
    jmp     .Lstd_FR

.Lstd_SRpos:
    jmp     .Lstd_FR

.Lstd_qpos:
    jmp     .Lstd_FL

.Lstd_FR:
    movq    r8, [rbp-80]
    lea     r9, [rax*40]
    movsd   xmm0, [rbp-432]
    movsd   [r8+r9+0*8], xmm0
    movsd   xmm0, [rbp-440]
    movsd   [r8+r9+1*8], xmm0
    movsd   xmm0, [rbp-448]
    movsd   [r8+r9+2*8], xmm0
    movsd   xmm0, [rbp-456]
    movsd   [r8+r9+3*8], xmm0
    movsd   xmm0, [rbp-464]
    movsd   [r8+r9+4*8], xmm0
    jmp     .Lapply_viscosity

.Lstd_FL:
    movq    r8, [rbp-80]
    lea     r9, [rax*40]
    movsd   xmm0, [rbp-360]
    movsd   [r8+r9+0*8], xmm0
    movsd   xmm0, [rbp-368]
    movsd   [r8+r9+1*8], xmm0
    movsd   xmm0, [rbp-376]
    movsd   [r8+r9+2*8], xmm0
    movsd   xmm0, [rbp-384]
    movsd   [r8+r9+3*8], xmm0
    movsd   xmm0, [rbp-392]
    movsd   [r8+r9+4*8], xmm0
    jmp     .Lapply_viscosity

.Lapply_viscosity:
    # Artificial viscosity
    # nu = C_v * max(u_A - u_B, 0)
    # u_A from cell A = f-1: q[7*(f-1+4)+1] = q[7*f+22]
    # u_B from cell B = f: q[7*(f+4)+1] = q[7*f+29]

    mov     r9, [rbp-24]      # q pointer
    lea     r10, [rax*56]
    add     r10, 22*8
    movsd   xmm0, [r9+r10]    # u_A

    lea     r10, [rax*56]
    add     r10, 29*8
    movsd   xmm1, [r9+r10]    # u_B

    subsd   xmm0, xmm1
    xorpd   xmm1, xmm1
    maxsd   xmm0, xmm1
    movsd   xmm1, [rbp-72]    # cvisc
    mulsd   xmm0, xmm1
    movsd   [rbp-632], xmm0   # nu

    # E^v_A = 0.5*rho_A*|u_A|^2 + eps_A
    mov     r9, [rbp-24]
    lea     r10, [rax*56]
    add     r10, 21*8
    movsd   xmm1, [r9+r10]    # rho_A

    lea     r10, [rax*56]
    add     r10, 22*8
    movsd   xmm2, [r9+r10]    # u_A

    lea     r10, [rax*56]
    add     r10, 23*8
    movsd   xmm3, [r9+r10]    # v_A

    lea     r10, [rax*56]
    add     r10, 24*8
    movsd   xmm5, [r9+r10]    # w_A

    lea     r10, [rax*56]
    add     r10, 27*8
    movsd   xmm6, [r9+r10]    # eps_A

    movsd   xmm7, xmm2
    mulsd   xmm7, xmm7
    movsd   xmm2, xmm3
    mulsd   xmm2, xmm2
    addsd   xmm7, xmm2
    movsd   xmm2, xmm5
    mulsd   xmm2, xmm2
    addsd   xmm7, xmm2

    movsd   xmm2, [rip+.LC_half]
    mulsd   xmm2, xmm1
    mulsd   xmm2, xmm7
    addsd   xmm2, xmm6
    movsd   [rbp-640], xmm2   # E^v_A

    movsd   [rbp-648], xmm1   # W_A[0] = rho_A
    movsd   xmm2, xmm1
    movsd   xmm3, [rbp-648]
    lea     r10, [rax*56]
    add     r10, 22*8
    movsd   xmm3, [r9+r10]
    mulsd   xmm3, xmm2
    movsd   [rbp-656], xmm3   # W_A[1]
    movsd   [rbp-664], [rbp-640]  # W_A[4]

    # E^v_B
    lea     r10, [rax*56]
    add     r10, 28*8
    movsd   xmm1, [r9+r10]    # rho_B

    lea     r10, [rax*56]
    add     r10, 29*8
    movsd   xmm2, [r9+r10]    # u_B

    lea     r10, [rax*56]
    add     r10, 30*8
    movsd   xmm3, [r9+r10]    # v_B

    lea     r10, [rax*56]
    add     r10, 31*8
    movsd   xmm5, [r9+r10]    # w_B

    lea     r10, [rax*56]
    add     r10, 34*8
    movsd   xmm6, [r9+r10]    # eps_B

    movsd   xmm7, xmm2
    mulsd   xmm7, xmm7
    movsd   xmm2, xmm3
    mulsd   xmm2, xmm2
    addsd   xmm7, xmm2
    movsd   xmm2, xmm5
    mulsd   xmm2, xmm2
    addsd   xmm7, xmm2

    movsd   xmm2, [rip+.LC_half]
    mulsd   xmm2, xmm1
    mulsd   xmm2, xmm7
    addsd   xmm2, xmm6
    movsd   [rbp-672], xmm2   # E^v_B

    movsd   [rbp-680], xmm1   # W_B[0] = rho_B
    movsd   xmm2, xmm1
    lea     r10, [rax*56]
    add     r10, 29*8
    movsd   xmm3, [r9+r10]
    mulsd   xmm3, xmm2
    movsd   [rbp-688], xmm3   # W_B[1]
    movsd   [rbp-696], [rbp-672]  # W_B[4]

    # F^v = F^R + nu * (W_A - W_B)
    movq    r8, [rbp-80]
    lea     r9, [rax*40]

    # Component 0
    movsd   xmm0, [r8+r9+0*8]
    movsd   xmm1, [rbp-648]
    movsd   xmm2, [rbp-680]
    subsd   xmm1, xmm2
    movsd   xmm2, [rbp-632]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    movsd   [r8+r9+0*8], xmm0

    # Component 1
    movsd   xmm0, [r8+r9+1*8]
    movsd   xmm1, [rbp-656]
    movsd   xmm2, [rbp-688]
    subsd   xmm1, xmm2
    movsd   xmm2, [rbp-632]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    movsd   [r8+r9+1*8], xmm0

    # Component 2
    movsd   xmm0, [r8+r9+2*8]
    mov     r9, [rbp-24]
    lea     r10, [rax*56]
    add     r10, 23*8
    movsd   xmm1, [r9+r10]
    movsd   xmm2, [rbp-648]
    mulsd   xmm1, xmm2
    lea     r10, [rax*56]
    add     r10, 30*8
    movsd   xmm3, [r9+r10]
    movsd   xmm4, [rbp-680]
    mulsd   xmm3, xmm4
    subsd   xmm1, xmm3
    movsd   xmm3, [rbp-632]
    mulsd   xmm1, xmm3
    addsd   xmm0, xmm1
    movsd   [r8+r9+2*8], xmm0

    # Component 3
    mov     r9, [rbp-80]
    lea     r9, [r9+rax*40]
    movsd   xmm0, [r9+3*8]
    mov     r9, [rbp-24]
    lea     r10, [rax*56]
    add     r10, 24*8
    movsd   xmm1, [r9+r10]
    movsd   xmm2, [rbp-648]
    mulsd   xmm1, xmm2
    lea     r10, [rax*56]
    add     r10, 31*8
    movsd   xmm3, [r9+r10]
    movsd   xmm4, [rbp-680]
    mulsd   xmm3, xmm4
    subsd   xmm1, xmm3
    movsd   xmm3, [rbp-632]
    mulsd   xmm1, xmm3
    addsd   xmm0, xmm1
    mov     r9, [rbp-80]
    lea     r9, [r9+rax*40]
    movsd   [r9+3*8], xmm0

    # Component 4
    mov     r9, [rbp-80]
    lea     r9, [r9+rax*40]
    movsd   xmm0, [r9+4*8]
    movsd   xmm1, [rbp-640]
    movsd   xmm2, [rbp-672]
    subsd   xmm1, xmm2
    movsd   xmm2, [rbp-632]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    movsd   [r9+4*8], xmm0

    # Increment f
    inc     rax
    jmp     .Lface_loop

.Lface_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    mov     rsp, rbp
    pop     rbp
    ret

# Helper: compute f~_j
# Input: rdi = j (cell index)
# Output: xmm0 = f~_j
.Lftilde:
    push    rbp
    mov     rbp, rsp
    sub     rsp, 128
    mov     [rbp-8], rdi
    mov     r15, rdi

    # Compute base offset for cell j: q[7*(j+4)] = 56*(j+4)
    lea     rax, [r15*56]
    add     rax, 224
    mov     [rbp-16], rax

    # Load p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}, gamma_j, u_{j-1}, u_{j+1}
    mov     r14, [rbp-16]
    movsd   xmm0, [r13+r14-80]    # p_{j-2}
    movsd   xmm1, [r13+r14-24]    # p_{j-1}
    movsd   xmm2, [r13+r14+32]    # p_j
    movsd   xmm3, [r13+r14+88]    # p_{j+1}
    movsd   xmm5, [r13+r14+144]   # p_{j+2}
    movsd   xmm6, [r13+r14+40]    # gamma_j
    movsd   xmm7, [r13+r14-48]    # u_{j-1}
    movsd   [rbp-32], xmm7
    movsd   xmm7, [r13+r14+56]    # u_{j+1}
    movsd   [rbp-40], xmm7

    # Delta p_j = |p_{j+1} - p_{j-1}|
    movsd   [rbp-48], xmm3
    movsd   [rbp-56], xmm1
    movsd   xmm0, [rbp-48]
    movsd   xmm1, [rbp-56]
    subsd   xmm0, xmm1
    movsd   [rbp-64], xmm0
    xorpd   xmm0, xmm0
    ucomisd xmm0, [rbp-64]
    jae     .Lft_no_neg1
    negsd   [rbp-64], [rbp-64]
.Lft_no_neg1:
    movsd   xmm0, [rbp-64]

    # |p_{j+2} - p_{j-2}|
    movsd   [rbp-72], xmm5
    movsd   [rbp-80], [r13+r14-80]
    movsd   xmm1, [rbp-72]
    movsd   xmm2, [rbp-80]
    subsd   xmm1, xmm2
    movsd   [rbp-88], xmm1
    xorpd   xmm1, xmm1
    ucomisd xmm1, [rbp-88]
    jae     .Lft_no_neg2
    negsd   [rbp-88], [rbp-88]
.Lft_no_neg2:
    movsd   xmm1, [rbp-88]

    # max(eta, |...|)
    movsd   [rbp-96], [rip+.LC_eta]
    ucomisd xmm1, [rbp-96]
    ja      .Lft_use_abs
    movsd   xmm1, [rbp-96]
.Lft_use_abs:
    # b_j = Delta p_j / max
    divsd   xmm0, xmm1
    movsd   [rbp-104], xmm0    # b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd   xmm1, [rbp-64]
    movsd   xmm2, [r13+r14+32]
    movsd   xmm3, [r13+r14+40]
    mulsd   xmm3, xmm2
    divsd   xmm1, xmm3
    movsd   [rbp-112], xmm1   # Z_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   xmm0, [rip+.LC_0_85]
    movsd   xmm1, [rbp-104]
    subsd   xmm0, xmm1
    movsd   xmm1, [rip+.LC_0_10]
    divsd   xmm0, xmm1
    movsd   [rbp-120], xmm0
    movsd   xmm0, [rip+.LC_one]
    minsd   [rbp-120], xmm0
    xorpd   xmm0, xmm0
    maxsd   [rbp-120], xmm0
    movsd   xmm0, [rbp-120]   # a_j

    # Check u_{j+1} < u_{j-1}
    movsd   xmm1, [rbp-40]
    movsd   xmm2, [rbp-32]
    ucomisd xmm1, xmm2
    jae     .Lft_not_decreasing

    # f~_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd   xmm2, [rip+.LC_0_75]
    movsd   xmm3, [rbp-112]
    subsd   xmm2, xmm3
    movsd   xmm3, [rip+.LC_half]
    divsd   xmm2, xmm3
    movsd   [rbp-128], xmm2
    movsd   xmm2, [rip+.LC_one]
    minsd   [rbp-128], xmm2
    movsd   xmm2, [rbp-120]
    movsd   xmm3, [rbp-128]
    maxsd   xmm2, xmm3
    movsd   xmm0, xmm2
    jmp     .Lft_done

.Lft_not_decreasing:
    # f~_j = 1
    movsd   xmm0, [rip+.LC_one]

.Lft_done:
    mov     rsp, rbp
    pop     rbp
    ret

# Helper: reconstruct cell C for Q+
# Input: rdi = C (cell index), xmm4 = f_C
# Output: Q+ in [rbp-144..rbp-199]
.Lreconstruct_plus:
    push    rbp
    mov     rbp, rsp
    sub     rsp, 64
    mov     [rbp-8], rdi
    mov     [rbp-16], xmm4
    mov     r15, rdi

    lea     rax, [r15*56]
    add     rax, 224
    mov     [rbp-24], rax

    xor     ecx, ecx
.Lrecon_plus_loop:
    cmp     ecx, 7
    jge     .Lrecon_plus_done
    lea     r8, [rax+rcx*8]
    movsd   xmm0, [r13+r8]
    movsd   [rbp-144+rcx*8], xmm0
    inc     ecx
    jmp     .Lrecon_plus_loop
.Lrecon_plus_done:
    mov     rsp, rbp
    pop     rbp
    ret

# Helper: reconstruct cell C for Q-
# Input: rdi = C (cell index), xmm4 = f_C
# Output: Q- in [rbp-208..rbp-263]
.Lreconstruct_minus:
    push    rbp
    mov     rbp, rsp
    sub     rsp, 64
    mov     [rbp-8], rdi
    mov     [rbp-16], xmm4
    mov     r15, rdi

    lea     rax, [r15*56]
    add     rax, 224
    mov     [rbp-24], rax

    xor     ecx, ecx
.Lrecon_minus_loop:
    cmp     ecx, 7
    jge     .Lrecon_minus_done
    lea     r8, [rax+rcx*8]
    movsd   xmm0, [r13+r8]
    movsd   [rbp-208+rcx*8], xmm0
    inc     ecx
    jmp     .Lrecon_minus_loop
.Lrecon_minus_done:
    mov     rsp, rbp
    pop     rbp
    ret

.size spark_faceflux, .-spark_faceflux

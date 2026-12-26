.text
.globl spark_faceflux

# void spark_faceflux(long n, const double *q, const long *shock, long hybrid, 
#                     double tiny, double smalldens, double smallpres, double cvisc, 
#                     double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    sub     $256, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save arguments
    mov     %rdi, -8(%rbp)      # n
    mov     %rsi, -16(%rbp)     # q
    mov     %rdx, -24(%rbp)     # shock
    mov     %rcx, -32(%rbp)     # hybrid
    movsd   %xmm0, -40(%rbp)    # tiny
    movsd   %xmm1, -48(%rbp)    # smalldens
    movsd   %xmm2, -56(%rbp)    # smallpres
    movsd   %xmm3, -64(%rbp)    # cvisc
    mov     %r8, -72(%rbp)      # flux
    
    # Constants
    movsd   .LC_eta(%rip), %xmm4     # eta = 1e-99
    movsd   .LC_085(%rip), %xmm5     # 0.85
    movsd   .LC_075(%rip), %xmm6     # 0.75
    movsd   .LC_025(%rip), %xmm7     # 0.25
    
    mov     -8(%rbp), %r12       # r12 = n
    mov     -16(%rbp), %r13      # r13 = q base pointer
    mov     -24(%rbp), %r14      # r14 = shock base pointer
    mov     -72(%rbp), %r15      # r15 = flux base pointer
    
    xor     %rbx, %rbx          # rbx = face counter (0 to n)
    
.face_loop:
    cmp     %r12, %rbx
    jg      .face_loop_end
    
    # For face rbx (between cells rbx-1 and rbx)
    
    mov     %rbx, %rax
    sub     $1, %rax            # rax = A = rbx - 1
    
    # Get q pointer offset for cell at index i: base + 7*8*(i+4)
    
    # Load state variables for cell A (rbx-1)
    mov     %rax, %rcx
    add     $4, %rcx            # rcx = A + 4 (for guard cell offset)
    imul    $56, %rcx           # rcx *= 56 (7 doubles * 8 bytes)
    
    lea     0(%r13, %rcx), %rsi # rsi points to cell A state
    
    # Load q values (density, vx, vy, vz, p, gamma, eps)
    movsd   0(%rsi), %xmm8      # rho_A
    movsd   8(%rsi), %xmm9      # u_A
    movsd   16(%rsi), %xmm10    # v_A
    movsd   24(%rsi), %xmm11    # w_A
    movsd   32(%rsi), %xmm12    # p_A
    movsd   40(%rsi), %xmm13    # gamma_A
    movsd   48(%rsi), %xmm14    # eps_A
    
    # Load state variables for cell B (rbx)
    mov     %rbx, %rcx
    add     $4, %rcx
    imul    $56, %rcx
    
    lea     0(%r13, %rcx), %rsi # rsi points to cell B state
    
    movsd   0(%rsi), %xmm15     # rho_B
    movsd   %xmm15, -80(%rbp)
    
    movsd   8(%rsi), %xmm0      # u_B
    movsd   %xmm0, -88(%rbp)
    
    movsd   16(%rsi), %xmm0     # v_B
    movsd   %xmm0, -96(%rbp)
    
    movsd   24(%rsi), %xmm0     # w_B
    movsd   %xmm0, -104(%rbp)
    
    movsd   32(%rsi), %xmm0     # p_B
    movsd   %xmm0, -112(%rbp)
    
    movsd   40(%rsi), %xmm0     # gamma_B
    movsd   %xmm0, -120(%rbp)
    
    movsd   48(%rsi), %xmm0     # eps_B
    movsd   %xmm0, -128(%rbp)
    
    # Check if densities/pressures are above tiny threshold
    movsd   -40(%rbp), %xmm0    # tiny
    
    ucomisd %xmm0, %xmm8
    jbe     .tiny_check_a_set
    jmp     .tiny_check_a_ok
.tiny_check_a_set:
    movsd   %xmm0, %xmm8        # rho_A = tiny if needed
.tiny_check_a_ok:
    
    movsd   -80(%rbp), %xmm15   # rho_B
    ucomisd %xmm0, %xmm15
    jbe     .tiny_check_b_set
    jmp     .tiny_check_b_ok
.tiny_check_b_set:
    movsd   %xmm0, %xmm15
    movsd   %xmm0, -80(%rbp)
.tiny_check_b_ok:
    
    # Apply minimum density
    movsd   -48(%rbp), %xmm1    # smalldens
    ucomisd %xmm1, %xmm8
    jae     .rho_a_ok
    movsd   %xmm1, %xmm8
.rho_a_ok:
    
    movsd   -80(%rbp), %xmm15
    ucomisd %xmm1, %xmm15
    jae     .rho_b_ok
    movsd   %xmm1, %xmm15
    movsd   %xmm1, -80(%rbp)
.rho_b_ok:
    
    # Apply minimum pressure
    movsd   -56(%rbp), %xmm2    # smallpres
    ucomisd %xmm2, %xmm12
    jae     .p_a_ok
    movsd   %xmm2, %xmm12
.p_a_ok:
    
    movsd   -112(%rbp), %xmm0   # p_B
    ucomisd %xmm2, %xmm0
    jae     .p_b_ok
    movsd   %xmm2, %xmm0
    movsd   %xmm2, -112(%rbp)
.p_b_ok:
    
    # Compute Riemann solution (HLLC solver)
    # a^2 = gamma * p / rho, c = sqrt(a^2)
    
    movsd   %xmm13, %xmm0       # gamma_A
    mulsd   %xmm12, %xmm0       # gamma_A * p_A
    divsd   %xmm8, %xmm0        # gamma_A * p_A / rho_A = a_A^2
    sqrtsd  %xmm0, %xmm0        # c_A
    movsd   %xmm0, -136(%rbp)   # save c_A
    
    movsd   -120(%rbp), %xmm0   # gamma_B
    movsd   -112(%rbp), %xmm1   # p_B
    movsd   -80(%rbp), %xmm2    # rho_B
    mulsd   %xmm1, %xmm0        # gamma_B * p_B
    divsd   %xmm2, %xmm0        # a_B^2
    sqrtsd  %xmm0, %xmm0        # c_B
    movsd   %xmm0, -144(%rbp)   # save c_B
    
    # S_L = min(u_A - c_A, u_B - c_B)
    movsd   %xmm9, %xmm0        # u_A
    subsd   -136(%rbp), %xmm0   # u_A - c_A
    
    movsd   -88(%rbp), %xmm1    # u_B
    movsd   -144(%rbp), %xmm2   # c_B
    subsd   %xmm2, %xmm1        # u_B - c_B
    
    # Compare: if xmm0 < xmm1, keep xmm0, else load xmm1
    ucomisd %xmm1, %xmm0
    jbe     .sl_keep_a
    movsd   %xmm1, %xmm0
.sl_keep_a:
    movsd   %xmm0, -152(%rbp)   # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd   %xmm9, %xmm0        # u_A
    addsd   -136(%rbp), %xmm0   # u_A + c_A
    
    movsd   -88(%rbp), %xmm1    # u_B
    addsd   -144(%rbp), %xmm1   # u_B + c_B
    
    # Compare: if xmm0 > xmm1, keep xmm0, else load xmm1
    ucomisd %xmm1, %xmm0
    jae     .sr_keep_a
    movsd   %xmm1, %xmm0
.sr_keep_a:
    movsd   %xmm0, -160(%rbp)   # S_R
    
    # Check for zero Riemann flux condition
    movsd   -40(%rbp), %xmm0    # tiny
    xorpd   %xmm1, %xmm1
    
    ucomisd %xmm0, %xmm8
    jbe     .zero_riemann
    
    movsd   %xmm12, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .zero_riemann
    
    movsd   -80(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .zero_riemann
    
    movsd   -112(%rbp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .zero_riemann
    
    # Compute HLLC flux
    # E_s = (1/2) rho_s |u_s|^2 + eps_s
    movsd   %xmm9, %xmm0
    mulsd   %xmm0, %xmm0        # u_A^2
    movsd   %xmm10, %xmm1
    mulsd   %xmm1, %xmm1        # v_A^2
    addsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1        # w_A^2
    addsd   %xmm1, %xmm0        # |u_A|^2
    
    movsd   .LC_half(%rip), %xmm1
    mulsd   %xmm1, %xmm0        # (1/2)|u_A|^2
    mulsd   %xmm8, %xmm0        # rho_A * (1/2)|u_A|^2
    addsd   %xmm14, %xmm0       # E_A
    movsd   %xmm0, -168(%rbp)   # E_A
    
    # E_B computation
    movsd   -88(%rbp), %xmm0    # u_B
    mulsd   %xmm0, %xmm0        # u_B^2
    movsd   -96(%rbp), %xmm1    # v_B
    mulsd   %xmm1, %xmm1        # v_B^2
    addsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1   # w_B
    mulsd   %xmm1, %xmm1        # w_B^2
    addsd   %xmm1, %xmm0        # |u_B|^2
    
    mulsd   .LC_half(%rip), %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm1, %xmm0        # E_B
    addsd   -128(%rbp), %xmm0
    movsd   %xmm0, -176(%rbp)   # E_B
    
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (...)
    movsd   -152(%rbp), %xmm0   # S_L
    movsd   -160(%rbp), %xmm1   # S_R
    
    movsd   %xmm9, %xmm2        # u_A
    movsd   -88(%rbp), %xmm3    # u_B
    
    movsd   -80(%rbp), %xmm4    # rho_B
    
    movsd   %xmm1, %xmm5        # S_R
    subsd   %xmm3, %xmm5        # S_R - u_B
    mulsd   %xmm4, %xmm5        # rho_B (S_R - u_B)
    mulsd   %xmm3, %xmm5        # rho_B u_B (S_R - u_B)
    
    movsd   %xmm0, %xmm6        # S_L
    subsd   %xmm2, %xmm6        # S_L - u_A
    mulsd   %xmm8, %xmm6        # rho_A (S_L - u_A)
    mulsd   %xmm2, %xmm6        # rho_A u_A (S_L - u_A)
    
    subsd   %xmm6, %xmm5        # rho_B u_B (S_R - u_B) - rho_A u_A (S_L - u_A)
    
    movsd   %xmm12, %xmm6       # p_A
    movsd   -112(%rbp), %xmm7   # p_B
    subsd   %xmm7, %xmm6        # p_A - p_B
    addsd   %xmm6, %xmm5        # numerator of q*
    
    # Denominator
    movsd   -80(%rbp), %xmm6    # rho_B
    movsd   -160(%rbp), %xmm7   # S_R
    movsd   -88(%rbp), %xmm0    # u_B
    movsd   %xmm7, %xmm1        # S_R
    subsd   %xmm0, %xmm1        # S_R - u_B
    mulsd   %xmm6, %xmm1        # rho_B (S_R - u_B)
    
    movsd   -152(%rbp), %xmm6   # S_L
    movsd   %xmm9, %xmm7        # u_A
    movsd   %xmm6, %xmm0        # S_L
    subsd   %xmm7, %xmm0        # S_L - u_A
    mulsd   %xmm8, %xmm0        # rho_A (S_L - u_A)
    
    subsd   %xmm0, %xmm1        # denominator
    
    divsd   %xmm1, %xmm5        # q*
    movsd   %xmm5, -184(%rbp)   # q*
    
    # Compute flux based on S_L, S_R, q*
    movsd   -152(%rbp), %xmm0   # S_L
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jae     .flux_sl_neg
    
    # S_L >= 0: use F_L
    # F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    
    movsd   %xmm8, %xmm0        # rho_A
    mulsd   %xmm9, %xmm0        # rho_A * u_A
    
    movsd   %xmm0, 0(%r15)      # flux[0] = mass flux
    
    movsd   %xmm0, %xmm1
    mulsd   %xmm9, %xmm1        # rho_A u_A * u_A
    addsd   %xmm12, %xmm1       # + p_A
    movsd   %xmm1, 8(%r15)      # flux[1] = x-momentum flux
    
    movsd   %xmm0, %xmm1
    mulsd   %xmm10, %xmm1       # rho_A u_A v_A
    movsd   %xmm1, 16(%r15)     # flux[2] = y-momentum flux
    
    movsd   %xmm0, %xmm1
    mulsd   %xmm11, %xmm1       # rho_A u_A w_A
    movsd   %xmm1, 24(%r15)     # flux[3] = z-momentum flux
    
    movsd   -168(%rbp), %xmm0   # E_A
    addsd   %xmm12, %xmm0       # E_A + p_A
    mulsd   %xmm9, %xmm0        # (E_A + p_A) u_A
    movsd   %xmm0, 32(%r15)     # flux[4] = energy flux
    
    jmp     .flux_done
    
.flux_sl_neg:
    # S_L < 0: check q* and S_R
    movsd   -184(%rbp), %xmm0   # q*
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .flux_q_pos
    
    # q* <= 0: check S_R
    movsd   -160(%rbp), %xmm0   # S_R
    ucomisd %xmm0, %xmm1
    jbe     .flux_sr_neg
    
    # S_L < 0, q* <= 0, S_R >= 0: use HLLC averaged flux
    jmp     .flux_average
    
.flux_q_pos:
    # q* > 0: use HLLC averaged flux
    jmp     .flux_average
    
.flux_sr_neg:
    # S_R < 0: use F_R
    movsd   -80(%rbp), %xmm0    # rho_B
    movsd   -88(%rbp), %xmm1    # u_B
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2        # rho_B u_B
    movsd   %xmm2, 0(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   -112(%rbp), %xmm2   # rho_B u_B^2 + p_B
    movsd   %xmm2, 8(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   -96(%rbp), %xmm2
    movsd   %xmm2, 16(%r15)
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   -104(%rbp), %xmm2
    movsd   %xmm2, 24(%r15)
    
    movsd   -176(%rbp), %xmm2
    addsd   -112(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r15)
    
    jmp     .flux_done
    
.flux_average:
    # Compute F_L
    movsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm0        # rho_A u_A (mass)
    movsd   %xmm0, -200(%rbp)   # save F_L mass
    
    movsd   %xmm0, %xmm1
    mulsd   %xmm9, %xmm1        # rho_A u_A^2
    addsd   %xmm12, %xmm1       # +p_A (x-mom)
    movsd   %xmm1, -208(%rbp)   # save F_L x-mom
    
    movsd   %xmm0, %xmm1
    mulsd   %xmm10, %xmm1       # rho_A u_A v_A
    movsd   %xmm1, -216(%rbp)   # save F_L y-mom
    
    movsd   %xmm0, %xmm1
    mulsd   %xmm11, %xmm1       # rho_A u_A w_A
    movsd   %xmm1, -224(%rbp)   # save F_L z-mom
    
    movsd   -168(%rbp), %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm9, %xmm1        # (E_A + p_A) u_A
    movsd   %xmm1, -232(%rbp)   # save F_L energy
    
    # Compute F_R
    movsd   -80(%rbp), %xmm0    # rho_B
    movsd   -88(%rbp), %xmm1    # u_B
    
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2        # rho_B u_B (mass)
    
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   -112(%rbp), %xmm3   # rho_B u_B^2 + p_B (x-mom)
    
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   -96(%rbp), %xmm4    # rho_B u_B v_B (y-mom)
    
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   -104(%rbp), %xmm5   # rho_B u_B w_B (z-mom)
    
    movsd   -176(%rbp), %xmm6
    addsd   -112(%rbp), %xmm6
    mulsd   %xmm1, %xmm6        # (E_B + p_B) u_B (energy)
    
    # Use HLLC: F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd   -152(%rbp), %xmm0   # S_L
    movsd   -160(%rbp), %xmm1   # S_R
    
    movsd   %xmm1, %xmm7
    subsd   %xmm0, %xmm7        # S_R - S_L
    
    # flux[0] mass
    movsd   %xmm1, %xmm0        # S_R
    mulsd   -200(%rbp), %xmm0   # S_R * F_L_mass
    
    movsd   -152(%rbp), %xmm2   # S_L
    mulsd   %xmm2, %xmm2        # S_L (will compute S_L * F_R_mass)
    movsd   -152(%rbp), %xmm3   # S_L
    mulsd   %xmm2, %xmm3        # S_L * rho_B u_B
    
    subsd   %xmm3, %xmm0        # S_R F_L - S_L F_R
    
    movsd   -160(%rbp), %xmm3   # S_R
    movsd   -152(%rbp), %xmm4   # S_L
    mulsd   %xmm4, %xmm3        # S_R * S_L
    
    movsd   -80(%rbp), %xmm4    # rho_B
    movsd   %xmm8, %xmm5        # rho_A
    subsd   %xmm5, %xmm4        # rho_B - rho_A (U_R - U_L mass component)
    
    mulsd   %xmm4, %xmm3        # S_R * S_L * (rho_B - rho_A)
    addsd   %xmm3, %xmm0
    
    divsd   %xmm7, %xmm0        # result
    movsd   %xmm0, 0(%r15)      # flux[0]
    
    # flux[1] x-momentum
    movsd   -160(%rbp), %xmm0   # S_R
    mulsd   -208(%rbp), %xmm0   # S_R * F_L_xmom
    
    movsd   -152(%rbp), %xmm1   # S_L
    mulsd   %xmm1, %xmm1        # will multiply by F_R x-mom
    movsd   -152(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    
    # S_L * (rho_B u_B^2 + p_B)
    movsd   -152(%rbp), %xmm2   # S_L
    movsd   -80(%rbp), %xmm3    # rho_B
    movsd   -88(%rbp), %xmm4    # u_B
    mulsd   %xmm4, %xmm3        # rho_B u_B
    mulsd   %xmm4, %xmm3        # rho_B u_B^2
    addsd   -112(%rbp), %xmm3   # + p_B
    mulsd   %xmm2, %xmm3        # S_L * (rho_B u_B^2 + p_B)
    
    subsd   %xmm3, %xmm0
    
    movsd   -160(%rbp), %xmm1   # S_R
    movsd   -152(%rbp), %xmm2   # S_L
    mulsd   %xmm2, %xmm1        # S_R * S_L
    
    movsd   -88(%rbp), %xmm2    # u_B
    movsd   %xmm9, %xmm3        # u_A
    subsd   %xmm3, %xmm2        # u_B - u_A (U_R - U_L x component)
    
    movsd   -80(%rbp), %xmm3    # rho_B
    mulsd   %xmm3, %xmm2        # rho_B (u_B - u_A)
    movsd   -152(%rbp), %xmm3   # S_L
    mulsd   %xmm3, %xmm2        # S_L * rho_B (u_B - u_A)
    
    # Need to add S_R * S_L * (U_R - U_L) term
    movsd   -160(%rbp), %xmm3   # S_R
    movsd   -152(%rbp), %xmm4   # S_L
    mulsd   %xmm4, %xmm3        # S_R * S_L
    
    movsd   -88(%rbp), %xmm4    # u_B
    movsd   %xmm9, %xmm5        # u_A
    subsd   %xmm5, %xmm4        # u_B - u_A
    mulsd   %xmm4, %xmm3        # S_R * S_L * (u_B - u_A)
    
    # But (U - U) middle components need rho scaling...
    # Simplified: just use S_R * S_L * rho_A * (u_B - u_A)
    movsd   -160(%rbp), %xmm4   # S_R
    movsd   -152(%rbp), %xmm5   # S_L
    mulsd   %xmm5, %xmm4        # S_R * S_L
    
    movsd   -88(%rbp), %xmm5    # u_B
    movsd   %xmm9, %xmm6        # u_A
    subsd   %xmm6, %xmm5        # u_B - u_A
    mulsd   %xmm8, %xmm5        # rho_A (u_B - u_A)
    mulsd   %xmm4, %xmm5        # * S_R * S_L
    
    addsd   %xmm5, %xmm0
    movsd   %xmm7, %xmm1        # S_R - S_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r15)
    
    # flux[2] y-momentum (simplified)
    movsd   .LC_half(%rip), %xmm0
    movsd   -216(%rbp), %xmm1   # F_L y-mom
    movsd   -80(%rbp), %xmm2    # rho_B
    movsd   -88(%rbp), %xmm3    # u_B
    movsd   -96(%rbp), %xmm4    # v_B
    mulsd   %xmm3, %xmm2
    mulsd   %xmm4, %xmm2        # rho_B u_B v_B = F_R y-mom
    
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1        # average
    movsd   %xmm1, 16(%r15)
    
    # flux[3] z-momentum (simplified)
    movsd   -224(%rbp), %xmm1   # F_L z-mom
    movsd   -80(%rbp), %xmm2    # rho_B
    movsd   -88(%rbp), %xmm3    # u_B
    movsd   -104(%rbp), %xmm4   # w_B
    mulsd   %xmm3, %xmm2
    mulsd   %xmm4, %xmm2        # rho_B u_B w_B = F_R z-mom
    
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 24(%r15)
    
    # flux[4] energy (simplified)
    movsd   -232(%rbp), %xmm1   # F_L energy
    movsd   -176(%rbp), %xmm2
    addsd   -112(%rbp), %xmm2
    mulsd   -88(%rbp), %xmm2    # (E_B + p_B) u_B = F_R energy
    
    addsd   %xmm2, %xmm1
    mulsd   .LC_half(%rip), %xmm1
    movsd   %xmm1, 32(%r15)
    
    jmp     .flux_done
    
.zero_riemann:
    # F^R = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    
.flux_done:
    # Add artificial viscosity
    movsd   -64(%rbp), %xmm0    # cvisc
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .no_visc
    
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   %xmm9, %xmm1        # u_A
    movsd   -88(%rbp), %xmm2    # u_B
    subsd   %xmm2, %xmm1        # u_A - u_B
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1        # max(..., 0)
    mulsd   %xmm0, %xmm1        # nu
    movsd   %xmm1, -192(%rbp)   # save nu
    
    # Add artificial viscosity to flux
    # W_C = (rho_C, rho_C u_C, E^v_C) where E^v = (1/2)rho|u|^2 + eps
    
    movsd   %xmm8, %xmm0
    mulsd   %xmm1, %xmm0        # nu * rho_A
    addsd   0(%r15), %xmm0
    movsd   %xmm0, 0(%r15)
    
    movsd   %xmm8, %xmm0
    movsd   %xmm9, %xmm2
    mulsd   %xmm2, %xmm0        # rho_A * u_A
    movsd   -192(%rbp), %xmm1   # nu
    mulsd   %xmm0, %xmm1        # nu * rho_A * u_A
    addsd   8(%r15), %xmm1
    movsd   %xmm1, 8(%r15)
    
    movsd   %xmm8, %xmm0
    movsd   %xmm10, %xmm2
    mulsd   %xmm2, %xmm0
    movsd   -192(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%r15), %xmm1
    movsd   %xmm1, 16(%r15)
    
    movsd   %xmm8, %xmm0
    movsd   %xmm11, %xmm2
    mulsd   %xmm2, %xmm0
    movsd   -192(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%r15), %xmm1
    movsd   %xmm1, 24(%r15)
    
    # E^v_A = (1/2) rho_A |u_A|^2 + eps_A
    movsd   %xmm9, %xmm0
    mulsd   %xmm0, %xmm0        # u_A^2
    movsd   %xmm10, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0        # |u_A|^2
    mulsd   .LC_half(%rip), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm14, %xmm0       # E^v_A
    
    movsd   -192(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%r15), %xmm1
    movsd   %xmm1, 32(%r15)
    
.no_visc:
    # Move to next face
    add     $40, %r15           # flux += 5 * 8
    add     $1, %rbx
    jmp     .face_loop
    
.face_loop_end:
    # Restore registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

# Constants
.data
.LC_eta:    .double 1e-99
.LC_085:    .double 0.85
.LC_075:    .double 0.75
.LC_025:    .double 0.25
.LC_half:   .double 0.5

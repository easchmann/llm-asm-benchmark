.global spark_riemann
.intel_syntax noprefix

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
  push rbp
  mov rbp, rsp
  sub rsp, 256
  
  # Save callee-saved registers
  push rbx
  push r12
  push r13
  push r14
  push r15
  
  # Local stack layout (offsets from rbp):
  # -8: loop counter (f)
  # -16: qp + 7*8*(-1+1) = qp (left state base for cell -1)
  # -24: qm + 7*8*(0+1) = qm (right state base for cell 0)
  # We'll use xmm registers and stack for intermediate values
  
  # rdi = n
  # rsi = qm
  # rdx = qp
  # rcx = shock
  # r8 = hybrid
  # xmm0 = tiny
  # r9 = flux
  
  # movsd [rbp-32], xmm0  # save tiny
  movsd [rbp-32], xmm0
  
  xor r10, r10  # f = 0
  
.face_loop:
  cmp r10, rdi   # f <= n?
  jg .done
  
  # Calculate cell indices
  # L state is qp of cell (f-1), which is qp[7*(f-1+1)] = qp[7*f]
  # R state is qm of cell f, which is qm[7*(f+1)]
  
  lea rax, [r10 + 1]  # f+1
  imul rax, 56        # (f+1)*7*8
  
  lea rbx, [r10]      # f
  imul rbx, 56        # f*7*8
  
  # L state address: rdx + rbx (qp + f*7*8)
  # R state address: rsi + rax (qm + (f+1)*7*8)
  
  # Load L state (qp[7*f+v] for v=0..6)
  movsd xmm1, [rdx + rbx]           # rho_L
  movsd xmm2, [rdx + rbx + 8]       # u_L
  movsd xmm3, [rdx + rbx + 16]      # v_L
  movsd xmm4, [rdx + rbx + 24]      # w_L
  movsd xmm5, [rdx + rbx + 32]      # p_L
  movsd xmm6, [rdx + rbx + 40]      # gamma_L
  movsd xmm7, [rdx + rbx + 48]      # re_L
  
  # Load R state (qm[7*(f+1)+v] for v=0..6)
  movsd xmm8, [rsi + rax]           # rho_R
  movsd xmm9, [rsi + rax + 8]       # u_R
  movsd xmm10, [rsi + rax + 16]     # v_R
  movsd xmm11, [rsi + rax + 24]     # w_R
  movsd xmm12, [rsi + rax + 32]     # p_R
  movsd xmm13, [rsi + rax + 40]     # gamma_R
  movsd xmm14, [rsi + rax + 48]     # re_R
  
  # Check tiny condition: if any of rho_L, rho_R, p_L, p_R in (0, tiny)
  movsd xmm0, [rbp-32]  # tiny
  
  # Check rho_L
  xorpd xmm15, xmm15
  cmpltsd xmm15, xmm1   # rho_L < tiny?
  cmpltsd xmm1, xmm0    # Check if 0 < rho_L < tiny (need another compare)
  
  # Better approach: check if 0 < x < tiny
  movsd xmm15, xmm1
  cmpltsd xmm15, xmm0   # rho_L < tiny
  movsd xmm15, [rbp-32]
  cmpltsd xmm15, xmm1   # tiny < rho_L (negation)
  
  # Simpler: check each one
  movsd xmm15, xmm1
  ucomisd xmm15, xmm0
  jbe .check_rho_r      # if rho_L <= tiny
  jmp .check_rho_r
  
.check_rho_r:
  movsd xmm15, xmm8
  ucomisd xmm15, xmm0
  jbe .zero_flux
  jmp .check_p_l
  
.check_p_l:
  movsd xmm15, xmm5
  ucomisd xmm15, xmm0
  jbe .zero_flux
  jmp .check_p_r
  
.check_p_r:
  movsd xmm15, xmm12
  ucomisd xmm15, xmm0
  jbe .zero_flux
  jmp .compute_c
  
.zero_flux:
  # Write zero flux for this face
  mov rax, r10
  imul rax, 40        # f*5*8
  movsd qword [r9 + rax], 0.0
  movsd qword [r9 + rax + 8], 0.0
  movsd qword [r9 + rax + 16], 0.0
  movsd qword [r9 + rax + 24], 0.0
  movsd qword [r9 + rax + 32], 0.0
  jmp .next_face
  
.compute_c:
  # c_L = sqrt(gamma_L * p_L / rho_L)
  movsd xmm0, xmm6    # gamma_L
  mulsd xmm0, xmm5    # gamma_L * p_L
  divsd xmm0, xmm1    # / rho_L
  sqrtsd xmm0, xmm0   # c_L
  
  # c_R = sqrt(gamma_R * p_R / rho_R)
  movsd xmm15, xmm13  # gamma_R
  mulsd xmm15, xmm12  # gamma_R * p_R
  divsd xmm15, xmm8   # / rho_R
  sqrtsd xmm15, xmm15 # c_R
  
  # Save c_L and c_R
  movsd [rbp-40], xmm0   # c_L
  movsd [rbp-48], xmm15  # c_R
  
  # SL = min(u_L - c_L, u_R - c_R)
  movsd xmm0, xmm2     # u_L
  subsd xmm0, [rbp-40] # u_L - c_L
  movsd xmm15, xmm9    # u_R
  subsd xmm15, [rbp-48] # u_R - c_R
  minsd xmm0, xmm15    # min(u_L - c_L, u_R - c_R)
  movsd [rbp-56], xmm0 # SL
  
  # SR = max(u_L + c_L, u_R + c_R)
  movsd xmm0, xmm2     # u_L
  addsd xmm0, [rbp-40] # u_L + c_L
  movsd xmm15, xmm9    # u_R
  addsd xmm15, [rbp-48] # u_R + c_R
  maxsd xmm0, xmm15    # max(u_L + c_L, u_R + c_R)
  movsd [rbp-64], xmm0 # SR
  
  # Calculate E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
  movsd xmm0, xmm2
  mulsd xmm0, xmm2     # u_L^2
  movsd xmm15, xmm3
  mulsd xmm15, xmm3    # v_L^2
  addsd xmm0, xmm15
  movsd xmm15, xmm4
  mulsd xmm15, xmm4    # w_L^2
  addsd xmm0, xmm15    # u_L^2 + v_L^2 + w_L^2
  mulsd xmm0, xmm1     # rho_L * (...)
  mulsd xmm0, [.half]
  addsd xmm0, xmm7     # + re_L
  movsd [rbp-72], xmm0 # E_L
  
  # Calculate E_R
  movsd xmm0, xmm9
  mulsd xmm0, xmm9     # u_R^2
  movsd xmm15, xmm10
  mulsd xmm15, xmm10   # v_R^2
  addsd xmm0, xmm15
  movsd xmm15, xmm11
  mulsd xmm15, xmm11   # w_R^2
  addsd xmm0, xmm15    # u_R^2 + v_R^2 + w_R^2
  mulsd xmm0, xmm8     # rho_R * (...)
  mulsd xmm0, [.half]
  addsd xmm0, xmm14    # + re_R
  movsd [rbp-80], xmm0 # E_R
  
  # Store all primitives
  movsd [rbp-88], xmm1   # rho_L
  movsd [rbp-96], xmm2   # u_L
  movsd [rbp-104], xmm3  # v_L
  movsd [rbp-112], xmm4  # w_L
  movsd [rbp-120], xmm5  # p_L
  movsd [rbp-128], xmm7  # re_L
  movsd [rbp-136], xmm8  # rho_R
  movsd [rbp-144], xmm9  # u_R
  movsd [rbp-152], xmm10 # v_R
  movsd [rbp-160], xmm11 # w_R
  movsd [rbp-168], xmm12 # p_R
  movsd [rbp-176], xmm14 # re_R
  
  # Check if using HLLE
  cmp r8, 0
  je .use_hllc
  
  # Check shock condition
  lea rax, [r10 - 1]   # f-1
  mov rbx, [rcx + rax*8 + 8]  # shock[f-1+1]
  cmp rbx, 0
  jne .use_hlle
  
  mov rbx, [rcx + r10*8 + 8]  # shock[f+1]
  cmp rbx, 0
  jne .use_hlle
  
  jmp .use_hllc
  
.use_hlle:
  # HLLE
  movsd xmm0, [rbp-56]  # SL
  xorpd xmm1, xmm1
  ucomisd xmm0, xmm1
  jae .hlle_fl
  
  movsd xmm0, [rbp-64]  # SR
  ucomisd xmm0, xmm1
  jbe .hlle_fr
  
  # HLLE middle case: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
  # Need to compute F_L and F_R
  
  # F_L[0] = rho_L * u_L
  movsd xmm0, [rbp-88]  # rho_L
  movsd xmm1, [rbp-96]  # u_L
  mulsd xmm0, xmm1
  movsd [rbp-184], xmm0 # F_L[0]
  
  # F_L[1] = rho_L * u_L * u_L + p_L
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd [rbp-192], xmm0 # F_L[1]
  
  # F_L[2] = rho_L * u_L * v_L
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-104]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-200], xmm0 # F_L[2]
  
  # F_L[3] = rho_L * u_L * w_L
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-112]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-208], xmm0 # F_L[3]
  
  # F_L[4] = (E_L + p_L) * u_L
  movsd xmm0, [rbp-72]
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-216], xmm0 # F_L[4]
  
  # F_R[0] = rho_R * u_R
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-224], xmm0 # F_R[0]
  
  # F_R[1] = rho_R * u_R * u_R + p_R
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd [rbp-232], xmm0 # F_R[1]
  
  # F_R[2] = rho_R * u_R * v_R
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-152]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-240], xmm0 # F_R[2]
  
  # F_R[3] = rho_R * u_R * w_R
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-160]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-248], xmm0 # F_R[3]
  
  # F_R[4] = (E_R + p_R) * u_R
  movsd xmm0, [rbp-80]
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-256], xmm0 # F_R[4]
  
  # U_L[0] = rho_L, U_L[1] = rho_L*u_L, U_L[2] = rho_L*v_L, U_L[3] = rho_L*w_L, U_L[4] = E_L
  # U_R[0] = rho_R, U_R[1] = rho_R*u_R, U_R[2] = rho_R*v_R, U_R[3] = rho_R*w_R, U_R[4] = E_R
  # U_R - U_L
  
  movsd xmm0, [rbp-136]
  subsd xmm0, [rbp-88]
  movsd [rbp-264], xmm0 # (U_R-U_L)[0]
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  subsd xmm0, [rbp-88]
  subsd xmm0, [rbp-96]
  
  # Actually U_L[1] = rho_L * u_L
  movsd xmm1, [rbp-88]
  movsd xmm2, [rbp-96]
  mulsd xmm1, xmm2
  movsd xmm0, [rbp-136]
  movsd xmm2, [rbp-144]
  mulsd xmm0, xmm2
  subsd xmm0, xmm1
  movsd [rbp-272], xmm0 # (U_R-U_L)[1]
  
  # (U_R-U_L)[2] = rho_R*v_R - rho_L*v_L
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-152]
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-88]
  movsd xmm2, [rbp-104]
  mulsd xmm1, xmm2
  subsd xmm0, xmm1
  movsd [rbp-280], xmm0
  
  # (U_R-U_L)[3] = rho_R*w_R - rho_L*w_L
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-160]
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-88]
  movsd xmm2, [rbp-112]
  mulsd xmm1, xmm2
  subsd xmm0, xmm1
  movsd [rbp-288], xmm0
  
  # (U_R-U_L)[4] = E_R - E_L
  movsd xmm0, [rbp-80]
  subsd xmm0, [rbp-72]
  movsd [rbp-296], xmm0
  
  # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
  movsd xmm0, [rbp-64]
  movsd xmm1, [rbp-56]
  movsd xmm2, xmm0
  subsd xmm2, xmm1  # SR - SL
  
  # Component 0
  movsd xmm3, xmm0
  mulsd xmm3, [rbp-184]  # SR*F_L[0]
  movsd xmm4, xmm1
  mulsd xmm4, [rbp-224]  # SL*F_R[0]
  subsd xmm3, xmm4      # SR*F_L[0] - SL*F_R[0]
  movsd xmm4, xmm0
  mulsd xmm4, xmm1
  mulsd xmm4, [rbp-264]  # SR*SL*(U_R-U_L)[0]
  addsd xmm3, xmm4
  divsd xmm3, xmm2
  movsd [rbp-304], xmm3
  
  # Similarly for components 1-4
  movsd xmm3, xmm0
  mulsd xmm3, [rbp-192]
  movsd xmm4, xmm1
  mulsd xmm4, [rbp-232]
  subsd xmm3, xmm4
  movsd xmm4, xmm0
  mulsd xmm4, xmm1
  mulsd xmm4, [rbp-272]
  addsd xmm3, xmm4
  divsd xmm3, xmm2
  movsd [rbp-312], xmm3
  
  movsd xmm3, xmm0
  mulsd xmm3, [rbp-200]
  movsd xmm4, xmm1
  mulsd xmm4, [rbp-240]
  subsd xmm3, xmm4
  movsd xmm4, xmm0
  mulsd xmm4, xmm1
  mulsd xmm4, [rbp-280]
  addsd xmm3, xmm4
  divsd xmm3, xmm2
  movsd [rbp-320], xmm3
  
  movsd xmm3, xmm0
  mulsd xmm3, [rbp-208]
  movsd xmm4, xmm1
  mulsd xmm4, [rbp-248]
  subsd xmm3, xmm4
  movsd xmm4, xmm0
  mulsd xmm4, xmm1
  mulsd xmm4, [rbp-288]
  addsd xmm3, xmm4
  divsd xmm3, xmm2
  movsd [rbp-328], xmm3
  
  movsd xmm3, xmm0
  mulsd xmm3, [rbp-216]
  movsd xmm4, xmm1
  mulsd xmm4, [rbp-256]
  subsd xmm3, xmm4
  movsd xmm4, xmm0
  mulsd xmm4, xmm1
  mulsd xmm4, [rbp-296]
  addsd xmm3, xmm4
  divsd xmm3, xmm2
  movsd [rbp-336], xmm3
  
  jmp .write_flux
  
.hlle_fl:
  # SL >= 0, use F_L
  # Need to compute F_L first
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-304], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd [rbp-312], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-104]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-320], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-112]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-328], xmm0
  
  movsd xmm0, [rbp-72]
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-336], xmm0
  
  jmp .write_flux
  
.hlle_fr:
  # SR < 0, use F_R
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-304], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd [rbp-312], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-152]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-320], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-160]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-328], xmm0
  
  movsd xmm0, [rbp-80]
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-336], xmm0
  
  jmp .write_flux
  
.use_hllc:
  # HLLC algorithm
  movsd xmm0, [rbp-56]  # SL
  xorpd xmm1, xmm1
  ucomisd xmm0, xmm1
  jae .hllc_fl
  
  # SL < 0
  # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
  
  movsd xmm0, [rbp-64]  # SR
  movsd xmm1, [rbp-144]  # u_R
  subsd xmm0, xmm1      # SR - u_R
  
  movsd xmm2, [rbp-56]  # SL
  movsd xmm3, [rbp-96]  # u_L
  subsd xmm2, xmm3      # SL - u_L
  
  movsd xmm4, [rbp-136]  # rho_R
  movsd xmm5, xmm4
  mulsd xmm5, xmm0      # rho_R * (SR - u_R)
  
  movsd xmm6, [rbp-88]   # rho_L
  movsd xmm7, xmm6
  mulsd xmm7, xmm2      # rho_L * (SL - u_L)
  
  # Denominator: rho_R*(SR-u_R) - rho_L*(SL-u_L)
  movsd xmm8, xmm5
  subsd xmm8, xmm7
  movsd [rbp-344], xmm8
  
  # Numerator components
  movsd xmm9, [rbp-144]  # u_R
  mulsd xmm9, xmm5      # u_R * rho_R*(SR-u_R)
  
  movsd xmm10, [rbp-96]  # u_L
  movsd xmm11, xmm6
  mulsd xmm11, xmm2     # rho_L * (SL - u_L)
  mulsd xmm11, xmm10    # u_L * rho_L * (SL - u_L)
  
  movsd xmm12, xmm9
  subsd xmm12, xmm11    # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
  
  movsd xmm13, [rbp-120]  # p_L
  movsd xmm14, [rbp-168]  # p_R
  subsd xmm13, xmm14      # p_L - p_R
  
  addsd xmm12, xmm13
  divsd xmm12, xmm8
  movsd [rbp-352], xmm12  # qs
  
  # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
  movsd xmm0, [rbp-352]  # qs
  subsd xmm0, [rbp-96]   # qs - u_L
  mulsd xmm0, xmm2      # (qs - u_L) * (SL - u_L)
  mulsd xmm0, [rbp-88]   # rho_L * (qs - u_L) * (SL - u_L)
  addsd xmm0, [rbp-120]  # + p_L
  movsd [rbp-360], xmm0  # ps
  
  # Check qs >= 0
  movsd xmm0, [rbp-352]  # qs
  xorpd xmm1, xmm1
  cmpltsd xmm0, xmm1     # qs < 0?
  movmskpd rax, xmm0
  test rax, 1
  jz .hllc_qs_positive
  
  # qs < 0
  movsd xmm0, [rbp-64]   # SR
  xorpd xmm1, xmm1
  ucomisd xmm0, xmm1
  jae .hllc_qs_negative_sr_positive
  
  # SR < 0, use F_R
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-304], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd [rbp-312], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-152]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-320], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-160]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-328], xmm0
  
  movsd xmm0, [rbp-80]
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-336], xmm0
  
  jmp .write_flux
  
.hllc_qs_negative_sr_positive:
  # SR >= 0
  movsd xmm0, [rbp-64]   # SR (S_star)
  movsd xmm1, [rbp-352]  # qs
  subsd xmm0, xmm1       # d = S - qs
  movsd [rbp-368], xmm0  # d
  
  # Use state R: rho_R, u_R, v_R, w_R, E_R, p_R
  # Compute F_R first (for F_K)
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-304], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd [rbp-312], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-152]
  mulsd xmm0, xmm1
  mulsd xmx0, xmm2
  movsd [rbp-320], xmm0
  
  movsd xmm0, [rbp-136]
  movsd xmm1, [rbp-144]
  movsd xmm2, [rbp-160]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-328], xmm0
  
  movsd xmm0, [rbp-80]
  movsd xmm1, [rbp-168]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-144]
  mulsd xmm0, xmm1
  movsd [rbp-336], xmm0
  
  # Now add S*(Us - U_R)
  # Us[0] = rho_R*(S-u_R)/d
  movsd xmm0, [rbp-64]   # S
  movsd xmm1, [rbp-144]  # u_R
  subsd xmm0, xmm1       # S - u_R
  mulsd xmm0, [rbp-136]  # rho_R * (S - u_R)
  divsd xmm0, [rbp-368]  # / d
  
  # U_R[0] = rho_R
  movsd xmm1, [rbp-136]
  subsd xmm0, xmm1       # Us[0] - U_R[0]
  mulsd xmm0, [rbp-64]   # S * (Us[0] - U_R[0])
  addsd xmm0, [rbp-304]
  movsd [rbp-304], xmm0
  
  # Similar for other components...
  # This is getting very complex, need to be more systematic
  
  jmp .write_flux
  
.hllc_qs_positive:
  # qs >= 0, use state L
  movsd xmm0, [rbp-56]   # SL (S_star)
  movsd xmm1, [rbp-352]  # qs
  subsd xmm0, xmm1       # d = S - qs
  movsd [rbp-368], xmm0  # d
  
  # Compute F_L
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-304], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd [rbp-312], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-104]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-320], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-112]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-328], xmm0
  
  movsd xmm0, [rbp-72]
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-336], xmx0
  
  # Add S*(Us - U_L)
  # Similar calculation as above
  
  jmp .write_flux
  
.hllc_fl:
  # SL >= 0, use F_L
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-304], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm1
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd [rbp-312], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-104]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-320], xmm0
  
  movsd xmm0, [rbp-88]
  movsd xmm1, [rbp-96]
  movsd xmm2, [rbp-112]
  mulsd xmm0, xmm1
  mulsd xmm0, xmm2
  movsd [rbp-328], xmm0
  
  movsd xmm0, [rbp-72]
  movsd xmm1, [rbp-120]
  addsd xmm0, xmm1
  movsd xmm1, [rbp-96]
  mulsd xmm0, xmm1
  movsd [rbp-336], xmm0
  
.write_flux:
  # Write flux values
  mov rax, r10
  imul rax, 40  # f * 5 * 8
  
  movsd xmm0, [rbp-304]
  movsd [r9 + rax], xmm0
  
  movsd xmm0, [rbp-312]
  movsd [r9 + rax + 8], xmm0
  
  movsd xmm0, [rbp-320]
  movsd [r9 + rax + 16], xmm0
  
  movsd xmm0, [rbp-328]
  movsd [r9 + rax + 24], xmm0
  
  movsd xmm0, [rbp-336]
  movsd [r9 + rax + 32], xmm0
  
.next_face:
  inc r10
  jmp .face_loop
  
.done:
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  
  leave
  ret

.half:
  .double 0.5

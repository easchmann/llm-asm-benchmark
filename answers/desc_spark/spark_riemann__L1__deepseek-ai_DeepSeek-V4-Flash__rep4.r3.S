    .text
    .globl spark_riemann

# spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#               long hybrid, double tiny, double *flux)
#
# Arguments:
#   rdi = n
#   rsi = qm
#   rdx = qp
#   rcx = shock
#   r8  = hybrid
#   xmm0 = tiny
#   r9  = flux

spark_riemann:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x200, %rsp          # stack space

    # Save arguments
    mov    %rdi, %r15            # n
    mov    %rsi, %r12            # qm
    mov    %rdx, %r13            # qp
    mov    %rcx, %r14            # shock
    mov    %r8,  %r10            # hybrid
    movsd  %xmm0, 0x1F0(%rsp)    # save tiny
    mov    %r9,  %r11            # flux

    xor    %ebx, %ebx            # f = 0

.loop_faces:
    cmp    %r15, %rbx
    jg     .end_loop

    # Compute pointer to left state: qp[f-1+1] = qp[f]
    # Since qp has 7 doubles per cell and cells are -1..n,
    # qp[7*((f-1)+1)] = qp[7*f]
    mov    %r13, %rax
    mov    %rbx, %rcx
    imul   $7, %rcx, %rcx
    lea    (%rax,%rcx,8), %rsi   # ptr to left state (cell f-1)

    # Compute pointer to right state: qm[f+1] = qm[7*(f+1)]
    mov    %r12, %rax
    lea    1(%rbx), %rcx
    imul   $7, %rcx, %rcx
    lea    (%rax,%rcx,8), %rdi   # ptr to right state (cell f)

    # Check tiny condition
    # Check rho_L, rho_R, p_L, p_R
    movsd  (%rsi), %xmm1         # rho_L
    movsd  32(%rsi), %xmm2       # p_L
    movsd  (%rdi), %xmm3         # rho_R
    movsd  32(%rdi), %xmm4       # p_R
    movsd  0x1F0(%rsp), %xmm5    # tiny

    # Check rho_L
    movapd %xmm1, %xmm6
    xorpd  %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    jbe    .check_rho_L_ok
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_rho_L_ok:

    # Check p_L
    movapd %xmm2, %xmm6
    ucomisd %xmm7, %xmm6
    jbe    .check_p_L_ok
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_p_L_ok:

    # Check rho_R
    movapd %xmm3, %xmm6
    ucomisd %xmm7, %xmm6
    jbe    .check_rho_R_ok
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_rho_R_ok:

    # Check p_R
    movapd %xmm4, %xmm6
    ucomisd %xmm7, %xmm6
    jbe    .check_p_R_ok
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_p_R_ok:

    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd  48(%rsi), %xmm5       # gamma_L
    mulsd  %xmm2, %xmm5          # gamma_L * p_L
    divsd  %xmm1, %xmm5          # / rho_L
    sqrtsd %xmm5, %xmm5          # c_L

    # Compute c_R
    movsd  48(%rdi), %xmm6
    mulsd  %xmm4, %xmm6
    divsd  %xmm3, %xmm6
    sqrtsd %xmm6, %xmm6          # c_R

    # Load u_L, u_R
    movsd  8(%rsi), %xmm7        # u_L
    movsd  8(%rdi), %xmm8        # u_R

    # Compute SL = min(u_L - c_L, u_R - c_R)
    movapd %xmm7, %xmm9
    subsd  %xmm5, %xmm9          # u_L - c_L
    movapd %xmm8, %xmm10
    subsd  %xmm6, %xmm10         # u_R - c_R
    minsd  %xmm10, %xmm9         # SL

    # Compute SR = max(u_L + c_L, u_R + c_R)
    movapd %xmm7, %xmm10
    addsd  %xmm5, %xmm10         # u_L + c_L
    movapd %xmm8, %xmm11
    addsd  %xmm6, %xmm11         # u_R + c_R
    maxsd  %xmm11, %xmm10        # SR

    # Compute E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L
    movsd  (%rsi), %xmm11        # rho_L
    movsd  8(%rsi), %xmm12       # u_L
    mulsd  %xmm12, %xmm12        # u^2
    movsd  16(%rsi), %xmm13      # v_L
    mulsd  %xmm13, %xmm13
    addsd  %xmm13, %xmm12
    movsd  24(%rsi), %xmm13      # w_L
    mulsd  %xmm13, %xmm13
    addsd  %xmm13, %xmm12
    mulsd  %xmm11, %xmm12        # rho_L * (u^2+v^2+w^2)
    mulsd  .half(%rip), %xmm12   # * 0.5
    movsd  56(%rsi), %xmm13      # re_L
    addsd  %xmm13, %xmm12        # E_L

    # Compute E_R
    movsd  (%rdi), %xmm11        # rho_R
    movsd  8(%rdi), %xmm14       # u_R
    mulsd  %xmm14, %xmm14
    movsd  16(%rdi), %xmm15
    mulsd  %xmm15, %xmm15
    addsd  %xmm15, %xmm14
    movsd  24(%rdi), %xmm15
    mulsd  %xmm15, %xmm15
    addsd  %xmm15, %xmm14
    mulsd  %xmm11, %xmm14
    mulsd  .half(%rip), %xmm14
    movsd  56(%rdi), %xmm15
    addsd  %xmm15, %xmm14        # E_R

    # Store U_L, U_R, F_L, F_R on stack
    # Layout:
    #   0x000: U_L[0..4]  (5 doubles)
    #   0x028: U_R[0..4]
    #   0x050: F_L[0..4]
    #   0x078: F_R[0..4]
    #   0x0A0: Us[0..4]
    #   0x0C8: scratch
    #   0x0D0: save SL, SR, qs, ps, etc.
    #   0x100+: temp

    # U_L
    movsd  (%rsi), %xmm0         # rho_L
    movsd  %xmm0, 0x000(%rsp)
    movsd  8(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x008(%rsp)
    movsd  16(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x010(%rsp)
    movsd  24(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x018(%rsp)
    movsd  %xmm12, 0x020(%rsp)   # E_L

    # U_R
    movsd  (%rdi), %xmm0         # rho_R
    movsd  %xmm0, 0x028(%rsp)
    movsd  8(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x030(%rsp)
    movsd  16(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x038(%rsp)
    movsd  24(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x040(%rsp)
    movsd  %xmm14, 0x048(%rsp)   # E_R

    # F_L
    # F_L[0] = rho_L * u_L
    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x050(%rsp)

    # F_L[1] = rho_L * u_L^2 + p_L
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  32(%rsi), %xmm2
    movsd  %xmm2, 0x058(%rsp)

    # F_L[2] = rho_L * u_L * v_L
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  16(%rsi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x060(%rsp)

    # F_L[3] = rho_L * u_L * w_L
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  24(%rsi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x068(%rsp)

    # F_L[4] = (E_L + p_L) * u_L
    movapd %xmm12, %xmm2
    addsd  32(%rsi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x070(%rsp)

    # F_R
    movsd  (%rdi), %xmm0         # rho_R
    movsd  8(%rdi), %xmm1         # u_R

    # F_R[0] = rho_R * u_R
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x078(%rsp)

    # F_R[1] = rho_R * u_R^2 + p_R
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  32(%rdi), %xmm2
    movsd  %xmm2, 0x080(%rsp)

    # F_R[2] = rho_R * u_R * v_R
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  16(%rdi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x088(%rsp)

    # F_R[3] = rho_R * u_R * w_R
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  24(%rdi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x090(%rsp)

    # F_R[4] = (E_R + p_R) * u_R
    movapd %xmm14, %xmm2
    addsd  32(%rdi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x098(%rsp)

    # Save SL and SR for later use
    movsd  %xmm9, 0x0D0(%rsp)    # SL
    movsd  %xmm10, 0x0D8(%rsp)   # SR

    # Check hybrid and shock
    mov    %r10, %rax
    test   %rax, %rax
    jz     .use_hllc

    # Check shock[f-1] (index f-1+1 = f)
    mov    %r14, %rax
    mov    %rbx, %rcx
    mov    (%rax,%rcx,8), %rax
    test   %rax, %rax
    jnz    .use_hlle

    # Check shock[f] (index f+1)
    mov    %r14, %rax
    lea    1(%rbx), %rcx
    mov    (%rax,%rcx,8), %rax
    test   %rax, %rax
    jnz    .use_hlle

.use_hllc:
    # HLLC: check if SL >= 0
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm9
    jae    .store_F_L

    # Compute qs
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) /
    #      (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    movsd  (%rdi), %xmm0         # rho_R
    movsd  8(%rdi), %xmm1         # u_R
    movapd %xmm10, %xmm2         # SR
    subsd  %xmm1, %xmm2          # SR-u_R
    mulsd  %xmm0, %xmm2          # rho_R*(SR-u_R)
    mulsd  %xmm1, %xmm2          # *u_R
    movapd %xmm2, %xmm3          # part1

    movsd  (%rsi), %xmm0         # rho_L
    movsd  8(%rsi), %xmm1         # u_L
    movapd %xmm9, %xmm2          # SL
    subsd  %xmm1, %xmm2          # SL-u_L
    mulsd  %xmm0, %xmm2          # rho_L*(SL-u_L)
    mulsd  %xmm1, %xmm2          # *u_L
    subsd  %xmm2, %xmm3          # part1 - part2
    movsd  32(%rsi), %xmm0       # p_L
    addsd  %xmm0, %xmm3          # +p_L
    movsd  32(%rdi), %xmm0       # p_R
    subsd  %xmm0, %xmm3          # numerator

    # denominator
    movsd  (%rdi), %xmm0
    movsd  8(%rdi), %xmm1
    movapd %xmm10, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2          # rho_R*(SR-u_R)

    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm9, %xmm4
    subsd  %xmm1, %xmm4
    mulsd  %xmm0, %xmm4          # rho_L*(SL-u_L)
    subsd  %xmm4, %xmm2          # denominator

    divsd  %xmm2, %xmm3          # qs in xmm3
    movsd  %xmm3, 0x0E0(%rsp)    # save qs

    # Compute ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm9, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2          # rho_L*(SL-u_L)
    movapd %xmm3, %xmm4
    subsd  %xmm1, %xmm4          # qs-u_L
    mulsd  %xmm4, %xmm2
    movsd  32(%rsi), %xmm0
    addsd  %xmm0, %xmm2          # ps in xmm2
    movsd  %xmm2, 0x0E8(%rsp)    # save ps

    # Check qs >= 0
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jb     .check_SR_ge_zero

    # K = L, S = SL
    mov    %rsi, %rax
    movapd %xmm9, %xmm1          # S = SL
    jmp    .compute_Us

.check_SR_ge_zero:
    # Check if SR >= 0
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jb     .store_F_R

    # K = R, S = SR
    mov    %rdi, %rax
    movapd %xmm10, %xmm1         # S = SR
    jmp    .compute_Us

.compute_Us:
    # Need: state K at %rax, S in xmm1
    # qs in xmm3 (well, need to reload from stack)
    # ps in xmm2 (reload)
    movsd  0x0E0(%rsp), %xmm3    # qs
    movsd  0x0E8(%rsp), %xmm2    # ps

    # d = S - qs
    movapd %xmm1, %xmm0
    subsd  %xmm3, %xmm0          # d = S - qs
    movapd %xmm0, %xmm6          # save d

    # rho_K * (S - u_K) / d  for Us[0]
    movsd  8(%rax), %xmm5        # u_K
    movapd %xmm1, %xmm4
    subsd  %xmm5, %xmm4          # S-u_K
    movsd  (%rax), %xmm0         # rho_K
    mulsd  %xmm4, %xmm0          # rho_K*(S-u_K)
    divsd  %xmm6, %xmm0          # /d
    movsd  %xmm0, 0x0A0(%rsp)    # Us[0]

    # Us[1] = rho_K*(S-u_K)/d * qs
    mulsd  %xmm3, %xmm0
    movsd  %xmm0, 0x0A8(%rsp)

    # Us[2] = rho_K * v_K * (S-u_K) / d
    movsd  16(%rax), %xmm0       # v_K
    mulsd  %xmm4, %xmm0          # v_K*(S-u_K)
    mulsd  (%rax), %xmm0         # rho_K*
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0x0B0(%rsp)

    # Us[3] = rho_K * w_K * (S-u_K) / d
    movsd  24(%rax), %xmm0       # w_K
    mulsd  %xmm4, %xmm0
    mulsd  (%rax), %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0x0B8(%rsp)

    # Us[4] = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d
    movsd  56(%rax), %xmm0       # E_K
    mulsd  %xmm4, %xmm0          # E_K*(S-u_K)
    divsd  %xmm6, %xmm0

    movapd %xmm2, %xmm1          # ps
    mulsd  %xmm3, %xmm1          # ps*qs
    movsd  32(%rax), %xmm5       # p_K
    movsd  8(%rax), %xmm7        # u_K
    mulsd  %xmm5, %xmm7          # p_K*u_K
    subsd  %xmm7, %xmm1          # ps*qs - p_K*u_K
    divsd  %xmm6, %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, 0x0C0(%rsp)    # Us[4]

    # Determine which side K is and compute flux
    # If %rax == %rsi -> K=L, use F_L and U_L
    # Else K=R, use F_R and U_R
    lea    0x50(%rsp), %rcx      # F_L
    lea    0x000(%rsp), %rdx     # U_L
    cmp    %rsi, %rax
    je     .use_K_L
    lea    0x078(%rsp), %rcx     # F_R
    lea    0x028(%rsp), %rdx     # U_R
.use_K_L:

    # Compute flux[f] = F_K + S*(Us - U_K)
    # flux pointer = flux + 5*f
    mov    %r11, %rax
    mov    %rbx, %r8
    imul   $5, %r8, %r8
    lea    (%rax,%r8,8), %r9

    # Component 0
    movsd  0x50(%rcx), %xmm0     # F_K[0]
    movsd  0x000(%rdx), %xmm1    # U_K[0]
    movsd  0x0A0(%rsp), %xmm2    # Us[0]
    subsd  %xmm1, %xmm2          # Us[0]-U_K[0]
    mulsd  %xmm1, %xmm2          # S*(...)
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%r9)

    # Component 1
    movsd  0x58(%rcx), %xmm0
    movsd  0x008(%rdx), %xmm1
    movsd  0x0A8(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 8(%r9)

    # Component 2
    movsd  0x60(%rcx), %xmm0
    movsd  0x010(%rdx), %xmm1
    movsd  0x0B0(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 16(%r9)

    # Component 3
    movsd  0x68(%rcx), %xmm0
    movsd  0x018(%rdx), %xmm1
    movsd  0x0B8(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 24(%r9)

    # Component 4
    movsd  0x70(%rcx), %xmm0
    movsd  0x020(%rdx), %xmm1
    movsd  0x0C0(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 32(%r9)

    jmp    .next_face

.use_hlle:
    # HLLE: if SL > 0 => F_L
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm9
    ja     .store_F_L

    # if SR < 0 => F_R
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jb     .store_F_R

    # else F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL)
    mov    %r11, %rax
    mov    %rbx, %r8
    imul   $5, %r8, %r8
    lea    (%rax,%r8,8), %r9

    movapd %xmm10, %xmm0
    subsd  %xmm9, %xmm0          # SR-SL
    movapd %xmm0, %xmm6          # save denom

    xor    %ecx, %ecx
.hlle_loop:
    # load F_L[i]
    movsd  0x50(%rsp,%rcx,8), %xmm0
    movapd %xmm10, %xmm1
    mulsd  %xmm0, %xmm1          # SR*F_L[i]

    movsd  0x78(%rsp,%rcx,8), %xmm0
    movapd %xmm9, %xmm2
    mulsd  %xmm0, %xmm2          # SL*F_R[i]
    subsd  %xmm2, %xmm1

    movsd  0x28(%rsp,%rcx,8), %xmm0  # U_R[i]
    movsd  0x00(%rsp,%rcx,8), %xmm2  # U_L[i]
    subsd  %xmm2, %xmm0          # U_R[i]-U_L[i]
    movapd %xmm10, %xmm2
    mulsd  %xmm9, %xmm2          # SR*SL
    mulsd  %xmm0, %xmm2
    addsd  %xmm2, %xmm1

    divsd  %xmm6, %xmm1
    movsd  %xmm1, (%r9,%rcx,8)

    inc    %ecx
    cmp    $5, %ecx
    jl     .hlle_loop
    jmp    .next_face

.store_F_L:
    mov    %r11, %rax
    mov    %rbx, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %r9
    movsd  0x50(%rsp), %xmm0
    movsd  %xmm0, (%r9)
    movsd  0x58(%rsp), %xmm0
    movsd  %xmm0, 8(%r9)
    movsd  0x60(%rsp), %xmm0
    movsd  %xmm0, 16(%r9)
    movsd  0x68(%rsp), %xmm0
    movsd  %xmm0, 24(%r9)
    movsd  0x70(%rsp), %xmm0
    movsd  %xmm0, 32(%r9)
    jmp    .next_face

.store_F_R:
    mov    %r11, %rax
    mov    %rbx, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %r9
    movsd  0x78(%rsp), %xmm0
    movsd  %xmm0, (%r9)
    movsd  0x80(%rsp), %xmm0
    movsd  %xmm0, 8(%r9)
    movsd  0x88(%rsp), %xmm0
    movsd  %xmm0, 16(%r9)
    movsd  0x90(%rsp), %xmm0
    movsd  %xmm0, 24(%r9)
    movsd  0x98(%rsp), %xmm0
    movsd  %xmm0, 32(%r9)
    jmp    .next_face

.set_zero_flux:
    mov    %r11, %rax
    mov    %rbx, %rcx
    imul   $5, %rcx, %rcx
    lea    (%rax,%rcx,8), %r9
    xorpd  %xmm0, %xmm0
    movups %xmm0, (%r9)
    movups %xmm0, 16(%r9)
    movsd  %xmm0, 32(%r9)

.next_face:
    inc    %rbx
    jmp    .loop_faces

.end_loop:
    add    $0x200, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.half: .double 0.5

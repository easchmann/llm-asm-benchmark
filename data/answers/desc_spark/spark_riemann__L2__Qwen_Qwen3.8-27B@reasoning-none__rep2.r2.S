# spark_riemann - HLLC/HLLE Riemann solver
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux)
#
# System V ABI:
#   %rdi = n
#   %rsi = qm
#   %rdx = qp
#   %rcx = shock
#   %r8  = hybrid
#   %xmm0 = tiny
#   %r9  = flux
#
# Clobbers: %rax, %rbx, %rcx, %rdx, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15
#           %xmm0-%xmm15

.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx
    subq    $560, %rsp          # plenty of stack space

    # Save inputs
    movq    %rdi, %r10         # n
    movq    %rsi, %r11         # qm
    movq    %rdx, %r12         # qp
    movq    %rcx, %r13         # shock
    movq    %r8,  %r14         # hybrid
    movsd   %xmm0, 0(%rsp)    # tiny
    movq    %r9,  %r15         # flux

    # Loop variable
    xorq    %rbx, %rbx         # f = 0

.Lface_loop:
    # f is in %rbx
    # Left state from qp: cell f-1, at qp[7*f + v]
    # Right state from qm: cell f, at qm[7*(f+1) + v]

    # Compute pointers
    leaq    0(,%rbx,8), %rax
    imull   $7, %eax, %eax
    imull   $8, %eax, %eax
    leaq    0(%r12,%rax,1), %rax   # rax = &qp[7*f]

    leaq    1(%rbx), %rcx
    imull   $7, %ecx, %ecx
    imull   $8, %ecx, %ecx
    leaq    0(%r11,%rcx,1), %rcx   # rcx = &qm[7*(f+1)]

    # Load left state
    movsd   0(%rax), %xmm0     # rho_L
    movsd   8(%rax), %xmm1     # u_L
    movsd   16(%rax), %xmm2    # v_L
    movsd   24(%rax), %xmm3    # w_L
    movsd   32(%rax), %xmm4    # p_L
    movsd   40(%rax), %xmm5    # gamma_L
    movsd   48(%rax), %xmm6    # eps_L

    # Load right state
    movsd   0(%rcx), %xmm7     # rho_R
    movsd   8(%rcx), %xmm8     # u_R
    movsd   16(%rcx), %xmm9    # v_R
    movsd   24(%rcx), %xmm10   # w_R
    movsd   32(%rcx), %xmm11   # p_R
    movsd   40(%rcx), %xmm12   # gamma_R
    movsd   48(%rcx), %xmm13   # eps_R

    # Save to stack
    movsd   %xmm0, 8(%rsp)     # rho_L
    movsd   %xmm1, 16(%rsp)    # u_L
    movsd   %xmm2, 24(%rsp)    # v_L
    movsd   %xmm3, 32(%rsp)    # w_L
    movsd   %xmm4, 40(%rsp)    # p_L
    movsd   %xmm5, 48(%rsp)    # gamma_L
    movsd   %xmm6, 56(%rsp)    # eps_L
    movsd   %xmm7, 64(%rsp)    # rho_R
    movsd   %xmm8, 72(%rsp)    # u_R
    movsd   %xmm9, 80(%rsp)    # v_R
    movsd   %xmm10, 88(%rsp)   # w_R
    movsd   %xmm11, 96(%rsp)   # p_R
    movsd   %xmm12, 104(%rsp)  # gamma_R
    movsd   %xmm13, 112(%rsp)  # eps_R

    # Check tiny condition
    movsd   0(%rsp), %xmm14    # tiny

    # Check: (0 < rho_L < tiny) -> zero
    movsd   8(%rsp), %xmm15    # rho_L
    ucomisd %xmm14, %xmm15     # rho_L vs tiny
    ja      .Lcheck_p_L        # if rho_L > tiny, not (rho_L < tiny)
    ucomisd $-1.0, %xmm15      # check if rho_L > 0 (use: if not (rho_L > 0), skip)
    # Actually: we want 0 < rho_L < tiny
    # If rho_L <= 0, skip. If 0 < rho_L < tiny, zero.
    # Let me redo:
    movsd   8(%rsp), %xmm15
    movsd   0(%rsp), %xmm0
    comisd  %xmm0, %xmm15      # rho_L vs tiny
    jbe     .Lcheck_p_L        # if tiny <= rho_L, not less
    comisd  %xmm15, %xmm1      # 0 vs rho_L -> check rho_L > 0
    jb      .Lzero_flux        # if rho_L > 0 and rho_L < tiny, zero
    jmp     .Lcheck_p_L

.Lcheck_p_L:
    # Check: (0 < p_L < tiny)
    movsd   40(%rsp), %xmm15
    movsd   0(%rsp), %xmm0
    comisd  %xmm0, %xmm15      # p_L vs tiny
    jbe     .Lcheck_rho_R
    comisd  %xmm15, %xmm1      # 0 vs p_L
    jb      .Lzero_flux
    jmp     .Lcheck_rho_R

.Lcheck_rho_R:
    movsd   64(%rsp), %xmm15
    movsd   0(%rsp), %xmm0
    comisd  %xmm0, %xmm15
    jbe     .Lcheck_p_R
    comisd  %xmm15, %xmm1
    jb      .Lzero_flux
    jmp     .Lcheck_p_R

.Lcheck_p_R:
    movsd   96(%rsp), %xmm15
    movsd   0(%rsp), %xmm0
    comisd  %xmm0, %xmm15
    jbe     .Lcompute
    comisd  %xmm15, %xmm1
    jb      .Lzero_flux
    jmp     .Lcompute

.Lzero_flux:
    # Write 0 to 5 doubles at flux + 5*f
    leaq    0(,%rbx,8), %rax
    imull   $5, %eax, %eax
    imull   $8, %eax, %eax
    leaq    0(%r15,%rax,1), %rax
    # Zero out 5 doubles
    xorps   %xmm0, %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lcompute:
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   48(%rsp), %xmm0    # gamma_L
    movsd   40(%rsp), %xmm1    # p_L
    mulsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1     # rho_L
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0       # c_L
    movsd   %xmm0, 120(%rsp)   # c_L

    # Compute c_R
    movsd   104(%rsp), %xmm0   # gamma_R
    movsd   96(%rsp), %xmm1    # p_R
    mulsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1    # rho_R
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0       # c_R
    movsd   %xmm0, 128(%rsp)   # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   16(%rsp), %xmm0    # u_L
    movsd   120(%rsp), %xmm1   # c_L
    subsd   %xmm1, %xmm0       # u_L - c_L
    movsd   72(%rsp), %xmm2    # u_R
    movsd   128(%rsp), %xmm3   # c_R
    subsd   %xmm3, %xmm2       # u_R - c_R
    minsd   %xmm2, %xmm0       # S_L
    movsd   %xmm0, 136(%rsp)   # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   16(%rsp), %xmm0    # u_L
    movsd   120(%rsp), %xmm1   # c_L
    addsd   %xmm1, %xmm0       # u_L + c_L
    movsd   72(%rsp), %xmm2    # u_R
    movsd   128(%rsp), %xmm3   # c_R
    addsd   %xmm3, %xmm2       # u_R + c_R
    maxsd   %xmm2, %xmm0       # S_R
    movsd   %xmm0, 144(%rsp)   # S_R

    # N_L = S_L - u_L
    movsd   136(%rsp), %xmm0   # S_L
    movsd   16(%rsp), %xmm1    # u_L
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)   # N_L

    # N_R = S_R - u_R
    movsd   144(%rsp), %xmm0   # S_R
    movsd   72(%rsp), %xmm1    # u_R
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)   # N_R

    # q* = (rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R) / (rho_R*N_R - rho_L*N_L)
    # numerator:
    movsd   64(%rsp), %xmm0    # rho_R
    movsd   72(%rsp), %xmm1    # u_R
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0       # rho_R*u_R*N_R
    movsd   8(%rsp), %xmm2     # rho_L
    movsd   16(%rsp), %xmm3    # u_L
    mulsd   %xmm3, %xmm2
    movsd   152(%rsp), %xmm3   # N_L
    mulsd   %xmm3, %xmm2       # rho_L*u_L*N_L
    subsd   %xmm2, %xmm0       # rho_R*u_R*N_R - rho_L*u_L*N_L
    movsd   40(%rsp), %xmm1    # p_L
    movsd   96(%rsp), %xmm2    # p_R
    subsd   %xmm2, %xmm1       # p_L - p_R
    addsd   %xmm1, %xmm0       # numerator
    movsd   %xmm0, 168(%rsp)   # numerator

    # denominator:
    movsd   64(%rsp), %xmm0    # rho_R
    movsd   160(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm2     # rho_L
    movsd   152(%rsp), %xmm3   # N_L
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm0       # denominator
    movsd   %xmm0, 176(%rsp)   # denominator

    # q* = numerator / denominator
    movsd   168(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 184(%rsp)   # q_star

    # p* = rho_L * N_L * (q* - u_L) + p_L
    movsd   184(%rsp), %xmm0   # q*
    movsd   16(%rsp), %xmm1    # u_L
    subsd   %xmm1, %xmm0       # q* - u_L
    movsd   8(%rsp), %xmm1     # rho_L
    movsd   152(%rsp), %xmm2   # N_L
    mulsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   40(%rsp), %xmm0    # p_L
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 192(%rsp)   # p_star

    # Compute U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L
    movsd   16(%rsp), %xmm0    # u_L
    mulsd   %xmm0, %xmm0
    movsd   24(%rsp), %xmm1    # v_L
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   32(%rsp), %xmm0    # w_L
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1       # |u_L|^2
    movsd   8(%rsp), %xmm0     # rho_L
    mulsd   %xmm1, %xmm0
    # Use 0.5
    movsd   $0x3fe0000000000000, %xmm1   # 0.5
    mulsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1    # eps_L
    addsd   %xmm1, %xmm0       # E_L
    movsd   %xmm0, 200(%rsp)   # E_L

    # U_L storage at 208(%rsp)+: [0]=rho_L, [1]=rho_L*u_L, [2]=rho_L*v_L, [3]=rho_L*w_L, [4]=E_L
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)   # U_L[0]
    movsd   8(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 216(%rsp)   # U_L[1]
    movsd   8(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 224(%rsp)   # U_L[2]
    movsd   8(%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 232(%rsp)   # U_L[3]
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)   # U_L[4]

    # Compute U_R
    movsd   72(%rsp), %xmm0    # u_R
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1    # v_R
    mulsd   %xmm1, %xmm1
    addsd   %xmm0, %xmm1
    movsd   88(%rsp), %xmm0    # w_R
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1       # |u_R|^2
    movsd   64(%rsp), %xmm0    # rho_R
    mulsd   %xmm1, %xmm0
    # Use 0.5
    movsd   $0x3fe0000000000000, %xmm1   # 0.5
    mulsd   %xmm1, %xmm0
    movsd   112(%rsp), %xmm1   # eps_R
    addsd   %xmm1, %xmm0       # E_R
    movsd   %xmm0, 248(%rsp)   # E_R

    # U_R at 256(%rsp)+
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)   # U_R[0]
    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 264(%rsp)   # U_R[1]
    movsd   64(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 272(%rsp)   # U_R[2]
    movsd   64(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 280(%rsp)   # U_R[3]
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)   # U_R[4]

    # Compute F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    # F_L at 296(%rsp)+
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)   # F_L[0] = rho_L*u_L

    movsd   8(%rsp), %xmm0     # rho_L
    movsd   16(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   40(%rsp), %xmm1    # p_L
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 304(%rsp)   # F_L[1]

    movsd   8(%rsp), %xmm0     # rho_L
    movsd   16(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1    # v_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 312(%rsp)   # F_L[2]

    movsd   8(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1    # w_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)   # F_L[3]

    movsd   200(%rsp), %xmm0   # E_L
    movsd   40(%rsp), %xmm1    # p_L
    addsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 328(%rsp)   # F_L[4]

    # Compute F_R at 336(%rsp)+
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)   # F_R[0]

    movsd   64(%rsp), %xmm0    # rho_R
    movsd   72(%rsp), %xmm1    # u_R
    mulsd   %xmm1, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1    # p_R
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 344(%rsp)   # F_R[1]

    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 352(%rsp)   # F_R[2]

    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 360(%rsp)   # F_R[3]

    movsd   248(%rsp), %xmm0   # E_R
    movsd   96(%rsp), %xmm1    # p_R
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1    # u_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)   # F_R[4]

    # Compute U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p* - p_L*u_L)/D_L)
    # D_L = S_L - q*
    movsd   136(%rsp), %xmm0   # S_L
    movsd   184(%rsp), %xmm1   # q*
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)   # D_L

    # U*_L at 384(%rsp)+
    movsd   8(%rsp), %xmm0     # rho_L
    movsd   152(%rsp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0
    movsd   376(%rsp), %xmm1   # D_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 384(%rsp)   # U*_L[0]

    movsd   384(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 392(%rsp)   # U*_L[1]

    movsd   8(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   376(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 400(%rsp)   # U*_L[2]

    movsd   8(%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   376(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 408(%rsp)   # U*_L[3]

    movsd   200(%rsp), %xmm0   # E_L
    movsd   152(%rsp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0       # E_L*N_L
    movsd   192(%rsp), %xmm1   # p*
    addsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1     # rho_L
    movsd   16(%rsp), %xmm2    # u_L
    mulsd   %xmm2, %xmm1
    movsd   40(%rsp), %xmm2    # p_L
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0       # E_L*N_L + p* - p_L*u_L
    movsd   376(%rsp), %xmm1   # D_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 416(%rsp)   # U*_L[4]

    # Compute U*_R
    # D_R = S_R - q*
    movsd   144(%rsp), %xmm0   # S_R
    movsd   184(%rsp), %xmm1   # q*
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 424(%rsp)   # D_R

    # U*_R at 432(%rsp)+
    movsd   64(%rsp), %xmm0    # rho_R
    movsd   160(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0
    movsd   424(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 432(%rsp)   # U*_R[0]

    movsd   432(%rsp), %xmm0
    movsd   184(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)   # U*_R[1]

    movsd   64(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   424(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 448(%rsp)   # U*_R[2]

    movsd   64(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   424(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 456(%rsp)   # U*_R[3]

    movsd   248(%rsp), %xmm0   # E_R
    movsd   160(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0       # E_R*N_R
    movsd   192(%rsp), %xmm1   # p*
    movsd   184(%rsp), %xmm2   # q*
    mulsd   %xmm2, %xmm1       # p* * q*
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1    # rho_R
    movsd   72(%rsp), %xmm2    # u_R
    mulsd   %xmm2, %xmm1
    movsd   96(%rsp), %xmm2    # p_R
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0       # E_R*N_R + p* - p_R*u_R
    movsd   424(%rsp), %xmm1   # D_R
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 464(%rsp)   # U*_R[4]

    # Now compute final flux
    # Check hybrid and shock
    testq   %r14, %r14
    jz      .Luse_hllc
    # Check shock[f-1] and shock[f]
    # shock array: shock[i+1] for cell i. For face f, cells are f-1 and f.
    # shock[f-1+1] = shock[f], shock[f+1] = shock[f+1]
    movq    0(%r13,%rbx,8), %rax      # shock[f] (for cell f-1)
    testq   %rax, %rax
    jnz     .Luse_hlle
    leaq    1(%rbx), %rax
    movq    0(%r13,%rax,8), %rax      # shock[f+1] (for cell f)
    testq   %rax, %rax
    jz      .Luse_hllc

.Luse_hlle:
    # F_HLLE = F_L if S_L > 0; F_R if S_L <= 0 and S_R < 0; (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L) otherwise
    movsd   136(%rsp), %xmm0   # S_L
    comisd  %xmm0, %xmm0       # check S_L > 0
    jbe     .Lhlle_check_SR
    # S_L > 0, use F_L
    leaq    0(,%rbx,8), %rax
    imull   $5, %eax, %eax
    imull   $8, %eax, %eax
    leaq    0(%r15,%rax,1), %rax
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhlle_check_SR:
    movsd   144(%rsp), %xmm1   # S_R
    comisd  %xmm1, %xmm1       # check S_R < 0
    jae     .Lhlle_mixed
    # S_L <= 0 and S_R < 0, use F_R
    leaq    0(,%rbx,8), %rax
    imull   $5, %eax, %eax
    imull   $8, %eax, %eax
    leaq    0(%r15,%rax,1), %rax
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhlle_mixed:
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L)
    leaq    0(,%rbx,8), %rax
    imull   $5, %eax, %eax
    imull   $8, %eax, %eax
    leaq    0(%r15,%rax,1), %rax

    movsd   144(%rsp), %xmm0   # S_R
    movsd   136(%rsp), %xmm1   # S_L
    mulsd   %xmm1, %xmm0       # S_R*S_L
    movsd   %xmm0, 472(%rsp)   # S_R*S_L
    movsd   144(%rsp), %xmm0   # S_R
    movsd   136(%rsp), %xmm1   # S_L
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 480(%rsp)   # S_R-S_L

    # Compute for each component v:
    # v=0
    movsd   144(%rsp), %xmm0   # S_R
    movsd   296(%rsp), %xmm1   # F_L[0]
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1   # S_L
    movsd   336(%rsp), %xmm2   # F_R[0]
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1   # S_R*S_L
    movsd   256(%rsp), %xmm2   # U_R[0]
    movsd   208(%rsp), %xmm3   # U_L[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rax)

    # v=1
    movsd   144(%rsp), %xmm0
    movsd   304(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   344(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1
    movsd   264(%rsp), %xmm2
    movsd   216(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)

    # v=2
    movsd   144(%rsp), %xmm0
    movsd   312(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   352(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1
    movsd   272(%rsp), %xmm2
    movsd   224(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)

    # v=3
    movsd   144(%rsp), %xmm0
    movsd   320(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   360(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1
    movsd   280(%rsp), %xmm2
    movsd   232(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)

    # v=4
    movsd   144(%rsp), %xmm0
    movsd   328(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   368(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1
    movsd   288(%rsp), %xmm2
    movsd   240(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Luse_hllc:
    # F_HLLC: F_L if S_L >= 0; F_L + S_L*(U*_L-U_L) if S_L<0 and q*>=0; F_R + S_R*(U*_R-U_R) if S_L<0, q*<0, S_R>=0; F_R otherwise
    leaq    0(,%rbx,8), %rax
    imull   $5, %eax, %eax
    imull   $8, %eax, %eax
    leaq    0(%r15,%rax,1), %rax

    movsd   136(%rsp), %xmm0   # S_L
    comisd  %xmm0, %xmm0       # check S_L >= 0
    jae     .Lhllc_use_FL

    # S_L < 0
    movsd   184(%rsp), %xmm1   # q*
    comisd  %xmm1, %xmm1       # check q* >= 0
    jae     .Lhllc_use_FL_star

    # S_L < 0, q* < 0
    movsd   144(%rsp), %xmm2   # S_R
    comisd  %xmm2, %xmm2       # check S_R >= 0
    jae     .Lhllc_use_FR_star

    # S_L < 0, q* < 0, S_R < 0: use F_R
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   352(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   360(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   368(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhllc_use_FR_star:
    # F_R + S_R*(U*_R-U_R)
    movsd   144(%rsp), %xmm0   # S_R
    # v=0
    movsd   336(%rsp), %xmm1   # F_R[0]
    movsd   432(%rsp), %xmm2   # U*_R[0]
    movsd   256(%rsp), %xmm3   # U_R[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rax)
    # v=1
    movsd   344(%rsp), %xmm1
    movsd   440(%rsp), %xmm2
    movsd   264(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)
    # v=2
    movsd   352(%rsp), %xmm1
    movsd   448(%rsp), %xmm2
    movsd   272(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)
    # v=3
    movsd   360(%rsp), %xmm1
    movsd   456(%rsp), %xmm2
    movsd   280(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)
    # v=4
    movsd   368(%rsp), %xmm1
    movsd   464(%rsp), %xmm2
    movsd   288(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhllc_use_FL_star:
    # F_L + S_L*(U*_L-U_L)
    movsd   136(%rsp), %xmm0   # S_L
    # v=0
    movsd   296(%rsp), %xmm1
    movsd   384(%rsp), %xmm2
    movsd   208(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 0(%rax)
    # v=1
    movsd   304(%rsp), %xmm1
    movsd   392(%rsp), %xmm2
    movsd   216(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)
    # v=2
    movsd   312(%rsp), %xmm1
    movsd   400(%rsp), %xmm2
    movsd   224(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)
    # v=3
    movsd   320(%rsp), %xmm1
    movsd   408(%rsp), %xmm2
    movsd   232(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)
    # v=4
    movsd   328(%rsp), %xmm1
    movsd   416(%rsp), %xmm2
    movsd   240(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhllc_use_FL:
    # Use F_L
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 0(%rax)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lnext_face:
    addq    $1, %rbx
    cmpq    %r10, %rbx
    jle     .Lface_loop

    addq    $560, %rsp
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann

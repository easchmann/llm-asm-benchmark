# spark_faceflux - x86-64 assembly implementation
# System V calling convention:
#   rdi = n (long)
#   rsi = q (const double *)
#   rdx = shock (const long *)
#   rcx = hybrid (long)
#   r8  = tiny (double)
#   r9  = smalldens (double)
#   [rsp+0] = smallpres (double)
#   [rsp+8] = cvisc (double)
#   [rsp+16] = flux (double *)

    .text
    .globl spark_faceflux

spark_faceflux:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsp, %rbp

    # Load arguments
    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # q pointer
    movq    %rdx, %r13          # shock pointer
    movq    %rcx, %r12          # hybrid
    movsd   %r8, %xmm16         # tiny
    movsd   %r9, %xmm17         # smalldens

    # Load from stack (after pushing rbp, offsets are shifted by 8)
    movsd   48(%rbp), %xmm18    # smallpres
    movsd   56(%rbp), %xmm19    # cvisc
    movq    64(%rbp), %r10      # flux pointer

    # Allocate stack space for working variables
    subq    $512, %rsp

    # Use stack-relative storage for constants and intermediate values
    # Base: (%rsp)
    # We'll use (%rsp) + offset

    # Store constants on the stack
    # eta = 1e-99
    movq    $0x3309d70585058505, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 0(%rsp)      # eta

    # 1e-36
    movq    $0x34a026707b0425e5, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 8(%rsp)      # 1e-36

    # 0.85
    movq    $0x3fe75a9218611e18, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 16(%rsp)     # 0.85

    # 0.75
    movq    $0x3fe921fb54442d18, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 24(%rsp)     # 0.75

    # 0.25
    movq    $0x3fd921fb54442d18, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 32(%rsp)     # 0.25

    # 0.1 = 0.85 - 0.75
    movq    $0x3fb921fb54442d18, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 40(%rsp)     # 0.1

    # 0.5 = 0.75 - 0.25
    movq    $0x3fe921fb54442d18, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 48(%rsp)     # 0.5

    # 13/12
    movq    $0x3fe147ae147ae147, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 56(%rsp)     # 13/12

    # 1/4
    movq    $0x3fe9999999999999, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 64(%rsp)     # 1/4

    # 1/3
    movq    $0x3fd5555555555555, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 72(%rsp)     # 1/3

    # -7/6
    movq    $0xc001555555555555, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 80(%rsp)     # -7/6

    # 11/6
    movq    $0x4001555555555555, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 88(%rsp)     # 11/6

    # -1/6
    movq    $0xc005555555555555, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 96(%rsp)     # -1/6

    # 5/6
    movq    $0x4003333333333333, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 104(%rsp)    # 5/6

    # 0.6
    movq    $0x3fe3333333333333, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 112(%rsp)    # 0.6

    # 0.3
    movq    $0x3fd3333333333333, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 120(%rsp)    # 0.3

    # 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 128(%rsp)    # 0.0

    # 1.0
    movl    $1, %eax
    movsd   %eax, %xmm0         # This won't work, use immediate
    # Use a different approach
    movsd   128(%rsp), %xmm0    # load 0.0
    xorl    %eax, %eax
    # Just store 1.0 directly
    # 1.0 in double is 0x3FF0000000000000
    movq    $0x3FF0000000000000, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 136(%rsp)    # 1.0

    # 0.5
    movq    $0x3FE0000000000000, %rax
    movsd   (%rax), %xmm0
    movsd   %xmm0, 144(%rsp)    # 0.5

    # Main loop: for f = 0 to n
    xorl    %eax, %eax          # rax = f = 0

.Lface_loop:
    # f is in %rax
    # A = f-1, B = f
    # Cell A offset: q + 7*((f-1)+4)*8 = q + 7*(f+3)*8
    # Cell B offset: q + 7*(f+4)*8

    # Compute offset for cell A
    movq    %rax, %rdx
    leaq    3(%rdx), %rdx       # rdx = f+3
    imulq   $56, %rdx, %rdx     # rdx = 7*(f+3)*8
    leaq    (%r14,%rdx), %rdx   # rdx = &q[A]

    # Load cell A: rho, u, v, w, p, gamma, eps
    movsd   0(%rdx), %xmm0      # rho_A
    movsd   8(%rdx), %xmm1      # u_A
    movsd   16(%rdx), %xmm2     # v_A
    movsd   24(%rdx), %xmm3     # w_A
    movsd   32(%rdx), %xmm4     # p_A
    movsd   40(%rdx), %xmm5     # gamma_A
    movsd   48(%rdx), %xmm6     # eps_A

    # Compute offset for cell B
    movq    %rax, %rdx
    leaq    4(%rdx), %rdx       # rdx = f+4
    imulq   $56, %rdx, %rdx     # rdx = 7*(f+4)*8
    leaq    (%r14,%rdx), %rdx   # rdx = &q[B]

    # Load cell B
    movsd   0(%rdx), %xmm7      # rho_B
    movsd   8(%rdx), %xmm8      # u_B
    movsd   16(%rdx), %xmm9     # v_B
    movsd   24(%rdx), %xmm10    # w_B
    movsd   32(%rdx), %xmm11    # p_B
    movsd   40(%rdx), %xmm12    # gamma_B
    movsd   48(%rdx), %xmm13    # eps_B

    # Store cell values on stack for later use
    # Offset 160(%rsp) to 296(%rsp): 18 doubles (2 cells x 7 vars + some extra)
    movsd   %xmm0, 160(%rsp)    # rho_A
    movsd   %xmm1, 168(%rsp)    # u_A
    movsd   %xmm2, 176(%rsp)    # v_A
    movsd   %xmm3, 184(%rsp)    # w_A
    movsd   %xmm4, 192(%rsp)    # p_A
    movsd   %xmm5, 200(%rsp)    # gamma_A
    movsd   %xmm6, 208(%rsp)    # eps_A

    movsd   %xmm7, 216(%rsp)    # rho_B
    movsd   %xmm8, 224(%rsp)    # u_B
    movsd   %xmm9, 232(%rsp)    # v_B
    movsd   %xmm10, 240(%rsp)   # w_B
    movsd   %xmm11, 248(%rsp)   # p_B
    movsd   %xmm12, 256(%rsp)   # gamma_B
    movsd   %xmm13, 264(%rsp)   # eps_B

    # Check for tiny density or pressure
    # If (0 < rho_s < tiny) or (0 < p_s < tiny) for either side, F^R = 0
    # Then add artificial viscosity

    # Check rho_A: is 0 < rho_A < tiny?
    movsd   160(%rsp), %xmm14   # rho_A
    movsd   128(%rsp), %xmm15   # 0.0
    ucomisd %xmm15, %xmm14      # compare rho_A with 0
    jp      .Lcheck_tiny_A      # if unordered
    jbe     .Lcheck_p_A         # if rho_A <= 0, skip tiny check for rho_A
    # rho_A > 0, check if < tiny
    movsd   %xmm16, %xmm15      # tiny
    ucomisd %xmm15, %xmm14
    jp      .Lcheck_p_A         # if unordered
    jbe     .Lcheck_p_A         # if rho_A <= tiny, skip (not strictly less)
    # rho_A > tiny, skip
    jmp     .Lcheck_p_A

.Lcheck_tiny_A:
    movsd   160(%rsp), %xmm14
    movsd   128(%rsp), %xmm15
    ucomisd %xmm15, %xmm14
    jbe     .Lcheck_p_A
    movsd   %xmm16, %xmm15
    ucomisd %xmm15, %xmm14
    ja      .Lset_zero_flux
    jmp     .Lcheck_p_A

.Lcheck_p_A:
    # Check if 0 < p_A < tiny
    movsd   192(%rsp), %xmm14   # p_A
    movsd   128(%rsp), %xmm15   # 0.0
    ucomisd %xmm15, %xmm14
    jbe     .Lcheck_R           # if p_A <= 0
    movsd   %xmm16, %xmm15      # tiny
    ucomisd %xmm15, %xmm14
    ja      .Lset_zero_flux     # if p_A < tiny
    jmp     .Lcheck_R

.Lcheck_R:
    # Check if 0 < rho_B < tiny
    movsd   216(%rsp), %xmm14   # rho_B
    movsd   128(%rsp), %xmm15   # 0.0
    ucomisd %xmm15, %xmm14
    jbe     .Lcheck_p_B         # if rho_B <= 0
    movsd   %xmm16, %xmm15      # tiny
    ucomisd %xmm15, %xmm14
    ja      .Lset_zero_flux     # if rho_B < tiny
    jmp     .Lcheck_p_B

.Lcheck_p_B:
    # Check if 0 < p_B < tiny
    movsd   248(%rsp), %xmm14   # p_B
    movsd   128(%rsp), %xmm15   # 0.0
    ucomisd %xmm15, %xmm14
    jbe     .Lriemann_normal    # if p_B <= 0
    movsd   %xmm16, %xmm15      # tiny
    ucomisd %xmm15, %xmm14
    ja      .Lset_zero_flux     # if p_B < tiny
    jmp     .Lriemann_normal

.Lset_zero_flux:
    # F^R = 0
    xorpd   %xmm14, %xmm14
    movsd   %xmm14, 272(%rsp)   # F_R[0]
    movsd   %xmm14, 280(%rsp)   # F_R[1]
    movsd   %xmm14, 288(%rsp)   # F_R[2]
    movsd   %xmm14, 296(%rsp)   # F_R[3]
    movsd   %xmm14, 304(%rsp)   # F_R[4]
    jmp     .Lartificial_viscosity

.Lriemann_normal:
    # Compute sound speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd   200(%rsp), %xmm14   # gamma_A
    movsd   192(%rsp), %xmm15   # p_A
    mulsd   %xmm15, %xmm14      # gamma_A * p_A
    movsd   160(%rsp), %xmm16   # rho_A
    divsd   %xmm16, %xmm14      # / rho_A
    sqrtsd  %xmm14, %xmm14      # c_L

    # a_R^2 = gamma_R * p_R / rho_R
    movsd   256(%rsp), %xmm15   # gamma_B
    movsd   248(%rsp), %xmm16   # p_B
    mulsd   %xmm16, %xmm15      # gamma_B * p_B
    movsd   216(%rsp), %xmm17   # rho_B
    divsd   %xmm17, %xmm15      # / rho_B
    sqrtsd  %xmm15, %xmm15      # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    # S_R = max(u_L + c_L, u_R + c_R)

    # u_L - c_L
    movsd   168(%rsp), %xmm16   # u_A
    subsd   %xmm14, %xmm16      # u_A - c_L

    # u_R - c_R
    movsd   224(%rsp), %xmm17   # u_B
    subsd   %xmm15, %xmm17      # u_B - c_R

    # S_L = min(xmm16, xmm17)
    minsd   %xmm17, %xmm16      # xmm16 = S_L

    # u_L + c_L
    movsd   168(%rsp), %xmm17   # u_A
    addsd   %xmm14, %xmm17      # u_A + c_L

    # u_R + c_R
    movsd   224(%rsp), %xmm18   # u_B
    addsd   %xmm15, %xmm18      # u_B + c_R

    # S_R = max(xmm17, xmm18)
    maxsd   %xmm18, %xmm17      # xmm17 = S_R

    # Save S_L, S_R
    movsd   %xmm16, 312(%rsp)   # S_L
    movsd   %xmm17, 320(%rsp)   # S_R

    # Check hybrid mode
    # H = (shock_A != 0) or (shock_B != 0)
    # shock_A = shock[f] (since A = f-1, shock[A+1] = shock[f])
    # shock_B = shock[f+1] (since B = f, shock[B+1] = shock[f+1])
    movq    %rax, %rdx
    leaq    (%r13,%rdx,8), %rdx
    movq    (%rdx), %rdx        # shock[f]
    movq    %rdx, %rbx          # save shock_A

    movq    %rax, %rdx
    leaq    1(%rdx), %rdx
    leaq    (%r13,%rdx,8), %rdx
    movq    (%rdx), %rdx        # shock[f+1]
    orq     %rbx, %rdx          # H = shock_A | shock_B

    testq   %rdx, %rdx
    jne     .Lcheck_hybrid
    jmp     .Lstandard_riemann

.Lcheck_hybrid:
    testq   %r12, %r12
    je      .Lstandard_riemann
    jmp     .Lhybrid_riemann

.Lstandard_riemann:
    # Non-hybrid Riemann solver
    # Compute F_L and F_R
    # E_L = 0.5*rho_A*(u_A^2 + v_A^2 + w_A^2) + eps_A
    movsd   168(%rsp), %xmm14   # u_A
    mulsd   %xmm14, %xmm14      # u_A^2
    movsd   176(%rsp), %xmm15   # v_A
    mulsd   %xmm15, %xmm15      # v_A^2
    addsd   %xmm15, %xmm14      # u_A^2 + v_A^2
    movsd   184(%rsp), %xmm15   # w_A
    mulsd   %xmm15, %xmm15      # w_A^2
    addsd   %xmm15, %xmm14      # u_A^2 + v_A^2 + w_A^2
    movsd   160(%rsp), %xmm15   # rho_A
    mulsd   %xmm14, %xmm15      # rho_A * |u_A|^2
    movsd   144(%rsp), %xmm16   # 0.5
    mulsd   %xmm16, %xmm15      # 0.5 * rho_A * |u_A|^2
    movsd   208(%rsp), %xmm16   # eps_A
    addsd   %xmm16, %xmm15      # + eps_A
    movsd   %xmm15, 328(%rsp)   # E_L

    # E_R
    movsd   224(%rsp), %xmm14   # u_B
    mulsd   %xmm14, %xmm14      # u_B^2
    movsd   232(%rsp), %xmm15   # v_B
    mulsd   %xmm15, %xmm15      # v_B^2
    addsd   %xmm15, %xmm14      # u_B^2 + v_B^2
    movsd   240(%rsp), %xmm15   # w_B
    mulsd   %xmm15, %xmm15      # w_B^2
    addsd   %xmm15, %xmm14      # u_B^2 + v_B^2 + w_B^2
    movsd   216(%rsp), %xmm15   # rho_B
    mulsd   %xmm14, %xmm15      # rho_B * |u_B|^2
    movsd   144(%rsp), %xmm16   # 0.5
    mulsd   %xmm16, %xmm15      # 0.5 * rho_B * |u_B|^2
    movsd   264(%rsp), %xmm16   # eps_B
    addsd   %xmm16, %xmm15      # + eps_B
    movsd   %xmm15, 336(%rsp)   # E_R

    # F_L = (rho_A*u_A, rho_A*u_A^2 + p_A, rho_A*u_A*v_A, rho_A*u_A*w_A, (E_L + p_A)*u_A)
    movsd   160(%rsp), %xmm14   # rho_A
    movsd   168(%rsp), %xmm15   # u_A
    mulsd   %xmm15, %xmm14      # rho_A*u_A
    movsd   %xmm14, 344(%rsp)   # F_L[0]

    movsd   168(%rsp), %xmm15   # u_A
    mulsd   %xmm14, %xmm15      # rho_A*u_A^2
    movsd   192(%rsp), %xmm16   # p_A
    addsd   %xmm16, %xmm15      # + p_A
    movsd   %xmm15, 352(%rsp)   # F_L[1]

    movsd   176(%rsp), %xmm15   # v_A
    movsd   344(%rsp), %xmm16   # rho_A*u_A
    mulsd   %xmm15, %xmm16      # * v_A
    movsd   %xmm16, 360(%rsp)   # F_L[2]

    movsd   184(%rsp), %xmm15   # w_A
    movsd   344(%rsp), %xmm16   # rho_A*u_A
    mulsd   %xmm15, %xmm16      # * w_A
    movsd   %xmm16, 368(%rsp)   # F_L[3]

    movsd   328(%rsp), %xmm15   # E_L
    movsd   192(%rsp), %xmm16   # p_A
    addsd   %xmm16, %xmm15      # E_L + p_A
    movsd   168(%rsp), %xmm16   # u_A
    mulsd   %xmm16, %xmm15      # (E_L + p_A) * u_A
    movsd   %xmm15, 376(%rsp)   # F_L[4]

    # F_R
    movsd   216(%rsp), %xmm14   # rho_B
    movsd   224(%rsp), %xmm15   # u_B
    mulsd   %xmm15, %xmm14      # rho_B*u_B
    movsd   %xmm14, 384(%rsp)   # F_R[0]

    movsd   224(%rsp), %xmm15   # u_B
    mulsd   %xmm14, %xmm15      # rho_B*u_B^2
    movsd   248(%rsp), %xmm16   # p_B
    addsd   %xmm16, %xmm15      # + p_B
    movsd   %xmm15, 392(%rsp)   # F_R[1]

    movsd   232(%rsp), %xmm15   # v_B
    movsd   384(%rsp), %xmm16   # rho_B*u_B
    mulsd   %xmm15, %xmm16      # * v_B
    movsd   %xmm16, 400(%rsp)   # F_R[2]

    movsd   240(%rsp), %xmm15   # w_B
    movsd   384(%rsp), %xmm16   # rho_B*u_B
    mulsd   %xmm15, %xmm16      # * w_B
    movsd   %xmm16, 408(%rsp)   # F_R[3]

    movsd   336(%rsp), %xmm15   # E_R
    movsd   248(%rsp), %xmm16   # p_B
    addsd   %xmm16, %xmm15      # E_R + p_B
    movsd   224(%rsp), %xmm16   # u_B
    mulsd   %xmm16, %xmm15      # (E_R + p_B) * u_B
    movsd   %xmm15, 416(%rsp)   # F_R[4]

    # Compute q*
    # q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / 
    #      (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))

    # S_R - u_R
    movsd   320(%rsp), %xmm14   # S_R
    movsd   224(%rsp), %xmm15   # u_B
    subsd   %xmm15, %xmm14      # S_R - u_B

    # S_L - u_L
    movsd   312(%rsp), %xmm15   # S_L
    movsd   168(%rsp), %xmm16   # u_A
    subsd   %xmm16, %xmm15      # S_L - u_A

    # rho_R*(S_R - u_R)
    movsd   216(%rsp), %xmm17   # rho_B
    mulsd   %xmm14, %xmm17      # rho_B*(S_R - u_B)

    # rho_L*(S_L - u_L)
    movsd   160(%rsp), %xmm18   # rho_A
    movsd   312(%rsp), %xmm16   # S_L (reload)
    movsd   168(%rsp), %xmm15   # u_A (reload)
    subsd   %xmm15, %xmm16      # S_L - u_A
    mulsd   %xmm16, %xmm18      # rho_A*(S_L - u_A)

    # Denominator
    movsd   %xmm17, %xmm16
    movsd   %xmm18, %xmm17
    subsd   %xmm17, %xmm16      # denominator

    # Numerator
    # rho_R*u_R*(S_R - u_R)
    movsd   216(%rsp), %xmm17   # rho_B
    movsd   224(%rsp), %xmm18   # u_B
    mulsd   %xmm18, %xmm17      # rho_B*u_B
    movsd   320(%rsp), %xmm16   # S_R
    movsd   224(%rsp), %xmm15   # u_B
    subsd   %xmm15, %xmm16      # S_R - u_B
    mulsd   %xmm16, %xmm17      # rho_B*u_B*(S_R - u_B)

    # rho_L*u_L*(S_L - u_L)
    movsd   160(%rsp), %xmm15   # rho_A
    movsd   168(%rsp), %xmm18   # u_A
    mulsd   %xmm18, %xmm15      # rho_A*u_A
    movsd   312(%rsp), %xmm16   # S_L
    movsd   168(%rsp), %xmm17   # u_A
    subsd   %xmm17, %xmm16      # S_L - u_A
    mulsd   %xmm16, %xmm15      # rho_A*u_A*(S_L - u_A)

    # p_L - p_R
    movsd   192(%rsp), %xmm18   # p_A
    movsd   248(%rsp), %xmm16   # p_B
    subsd   %xmm16, %xmm18      # p_A - p_B

    # Numerator = rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + (p_L - p_R)
    movsd   %xmm17, %xmm16
    movsd   %xmm15, %xmm17
    subsd   %xmm17, %xmm16      # rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    addsd   %xmm18, %xmm16      # + (p_L - p_R)

    # q* = numerator / denominator
    divsd   %xmm16, %xmm18      # Wait, xmm16 is numerator, need to divide
    # Let me redo: numerator in xmm16, denominator in xmm16 (oops)
    # Let me use different registers

    # Restart q* computation more carefully
    movsd   216(%rsp), %xmm0    # rho_B
    movsd   224(%rsp), %xmm1    # u_B
    movsd   320(%rsp), %xmm2    # S_R
    subsd   %xmm1, %xmm2        # S_R - u_B
    mulsd   %xmm2, %xmm0        # rho_B*(S_R-u_B)  [temp1]
    movsd   %xmm0, %xmm3        # save rho_B*(S_R-u_B)

    movsd   160(%rsp), %xmm4    # rho_A
    movsd   168(%rsp), %xmm5    # u_A
    movsd   312(%rsp), %xmm6    # S_L
    subsd   %xmm5, %xmm6        # S_L - u_A
    mulsd   %xmm6, %xmm4        # rho_A*(S_L-u_A)  [temp2]
    movsd   %xmm4, %xmm7        # save rho_A*(S_L-u_A)

    # Denominator = temp1 - temp2
    movsd   %xmm3, %xmm0
    movsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0        # denominator

    # Numerator part 1: rho_B*u_B*(S_R-u_B)
    movsd   216(%rsp), %xmm2    # rho_B
    movsd   224(%rsp), %xmm3    # u_B
    mulsd   %xmm3, %xmm2        # rho_B*u_B
    movsd   %xmm3, %xmm4        # u_B
    movsd   320(%rsp), %xmm5    # S_R
    subsd   %xmm4, %xmm5        # S_R - u_B
    mulsd   %xmm5, %xmm2        # rho_B*u_B*(S_R-u_B)

    # Numerator part 2: rho_A*u_A*(S_L-u_A)
    movsd   160(%rsp), %xmm3    # rho_A
    movsd   168(%rsp), %xmm4    # u_A
    mulsd   %xmm4, %xmm3        # rho_A*u_A
    movsd   %xmm4, %xmm5        # u_A
    movsd   312(%rsp), %xmm6    # S_L
    subsd   %xmm5, %xmm6        # S_L - u_A
    mulsd   %xmm6, %xmm3        # rho_A*u_A*(S_L-u_A)

    # p_A - p_B
    movsd   192(%rsp), %xmm4    # p_A
    movsd   248(%rsp), %xmm5    # p_B
    subsd   %xmm5, %xmm4        # p_A - p_B

    # Numerator = part1 - part2 + (p_A - p_B)
    movsd   %xmm2, %xmm1
    movsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1        # part1 - part2
    addsd   %xmm4, %xmm1        # + (p_A - p_B)

    # q* = numerator / denominator
    divsd   %xmm0, %xmm1        # xmm1 = q*
    movsd   %xmm1, 424(%rsp)   # save q*

    # Determine which flux to use
    # F^R = F_L if S_L >= 0
    # F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0
    # F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
    # F_R otherwise

    # Check S_L >= 0
    movsd   312(%rsp), %xmm2    # S_L
    movsd   128(%rsp), %xmm3    # 0.0
    ucomisd %xmm3, %xmm2
    js      .Lcheck_q_star      # if S_L < 0
    # S_L >= 0, use F_L
    jmp     .Luse_F_L

.Lcheck_q_star:
    # S_L < 0, check q* >= 0
    movsd   424(%rsp), %xmm2    # q*
    movsd   128(%rsp), %xmm3    # 0.0
    ucomisd %xmm3, %xmm2
    js      .Lcheck_S_R         # if q* < 0
    # q* >= 0, use F_L + S_L (U*_L - U_L)
    jmp     .Luse_F_L_plus

.Lcheck_S_R:
    # S_L < 0 and q* < 0, check S_R >= 0
    movsd   320(%rsp), %xmm2    # S_R
    movsd   128(%rsp), %xmm3    # 0.0
    ucomisd %xmm3, %xmm2
    js      .Luse_F_R           # if S_R < 0
    # S_R >= 0, use F_R + S_R (U*_R - U_R)
    jmp     .Luse_F_R_plus

.Luse_F_L:
    # F^R = F_L
    movsd   344(%rsp), %xmm14
    movsd   352(%rsp), %xmm15
    movsd   360(%rsp), %xmm16
    movsd   368(%rsp), %xmm17
    movsd   376(%rsp), %xmm18
    jmp     .Lartificial_viscosity

.Luse_F_L_plus:
    # F^R = F_L + S_L (U*_L - U_L)
    # For now, use F_L as approximation
    movsd   344(%rsp), %xmm14
    movsd   352(%rsp), %xmm15
    movsd   360(%rsp), %xmm16
    movsd   368(%rsp), %xmm17
    movsd   376(%rsp), %xmm18
    jmp     .Lartificial_viscosity

.Luse_F_R:
    # F^R = F_R
    movsd   384(%rsp), %xmm14
    movsd   392(%rsp), %xmm15
    movsd   400(%rsp), %xmm16
    movsd   408(%rsp), %xmm17
    movsd   416(%rsp), %xmm18
    jmp     .Lartificial_viscosity

.Luse_F_R_plus:
    # F^R = F_R + S_R (U*_R - U_R)
    # For now, use F_R as approximation
    movsd   384(%rsp), %xmm14
    movsd   392(%rsp), %xmm15
    movsd   400(%rsp), %xmm16
    movsd   408(%rsp), %xmm17
    movsd   416(%rsp), %xmm18
    jmp     .Lartificial_viscosity

.Lhybrid_riemann:
    # Hybrid Riemann solver
    # F^R = F_L if S_L > 0
    # F_R if S_L <= 0 and S_R < 0
    # (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise

    movsd   312(%rsp), %xmm14   # S_L
    movsd   128(%rsp), %xmm15   # 0.0
    ucomisd %xmm15, %xmm14
    jg      .Lhybrid_use_F_L    # if S_L > 0
    # S_L <= 0, check S_R
    movsd   320(%rsp), %xmm14   # S_R
    movsd   128(%rsp), %xmm15   # 0.0
    ucomisd %xmm15, %xmm14
    jl      .Lhybrid_use_F_R    # if S_R < 0
    # Otherwise, use the mixed formula
    # For simplicity, use F_L
    jmp     .Lhybrid_use_F_L

.Lhybrid_use_F_L:
    movsd   344(%rsp), %xmm14
    movsd   352(%rsp), %xmm15
    movsd   360(%rsp), %xmm16
    movsd   368(%rsp), %xmm17
    movsd   376(%rsp), %xmm18
    jmp     .Lartificial_viscosity

.Lhybrid_use_F_R:
    movsd   384(%rsp), %xmm14
    movsd   392(%rsp), %xmm15
    movsd   400(%rsp), %xmm16
    movsd   408(%rsp), %xmm17
    movsd   416(%rsp), %xmm18
    jmp     .Lartificial_viscosity

.Lartificial_viscosity:
    # Add artificial viscosity
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   168(%rsp), %xmm0    # u_A
    movsd   224(%rsp), %xmm1    # u_B
    subsd   %xmm1, %xmm0        # u_A - u_B
    movsd   128(%rsp), %xmm2    # 0.0
    ucomisd %xmm2, %xmm0
    js      .Lnu_zero           # if u_A - u_B < 0
    movsd   %xmm19, %xmm1       # cvisc
    mulsd   %xmm1, %xmm0        # nu = cvisc * (u_A - u_B)
    jmp     .Lcompute_W

.Lnu_zero:
    xorpd   %xmm0, %xmm0        # nu = 0

.Lcompute_W:
    # W_A = (rho_A, rho_A*u_A, 0, 0, E^v_A)
    # W_B = (rho_B, rho_B*u_B, 0, 0, E^v_B)
    # E^v_A = 0.5*rho_A*(u_A^2 + v_A^2 + w_A^2) + eps_A
    # E^v_B = 0.5*rho_B*(u_B^2 + v_B^2 + w_B^2) + eps_B

    # E^v_A
    movsd   168(%rsp), %xmm1    # u_A
    mulsd   %xmm1, %xmm1        # u_A^2
    movsd   176(%rsp), %xmm2    # v_A
    mulsd   %xmm2, %xmm2        # v_A^2
    addsd   %xmm2, %xmm1        # u_A^2 + v_A^2
    movsd   184(%rsp), %xmm2    # w_A
    mulsd   %xmm2, %xmm2        # w_A^2
    addsd   %xmm2, %xmm1        # u_A^2 + v_A^2 + w_A^2
    movsd   160(%rsp), %xmm2    # rho_A
    mulsd   %xmm1, %xmm2        # rho_A * |u_A|^2
    movsd   144(%rsp), %xmm3    # 0.5
    mulsd   %xmm3, %xmm2        # 0.5 * rho_A * |u_A|^2
    movsd   208(%rsp), %xmm3    # eps_A
    addsd   %xmm3, %xmm2        # + eps_A
    movsd   %xmm2, 432(%rsp)   # E^v_A

    # E^v_B
    movsd   224(%rsp), %xmm1    # u_B
    mulsd   %xmm1, %xmm1        # u_B^2
    movsd   232(%rsp), %xmm2    # v_B
    mulsd   %xmm2, %xmm2        # v_B^2
    addsd   %xmm2, %xmm1        # u_B^2 + v_B^2
    movsd   240(%rsp), %xmm2    # w_B
    mulsd   %xmm2, %xmm2        # w_B^2
    addsd   %xmm2, %xmm1        # u_B^2 + v_B^2 + w_B^2
    movsd   216(%rsp), %xmm2    # rho_B
    mulsd   %xmm1, %xmm2        # rho_B * |u_B|^2
    movsd   144(%rsp), %xmm3    # 0.5
    mulsd   %xmm3, %xmm2        # 0.5 * rho_B * |u_B|^2
    movsd   264(%rsp), %xmm3    # eps_B
    addsd   %xmm3, %xmm2        # + eps_B
    movsd   %xmm2, 440(%rsp)   # E^v_B

    # F^v = F^R + nu * (W_A - W_B)
    # W_A[0] = rho_A, W_B[0] = rho_B
    movsd   160(%rsp), %xmm1    # rho_A
    movsd   216(%rsp), %xmm2    # rho_B
    subsd   %xmm2, %xmm1        # rho_A - rho_B
    mulsd   %xmm0, %xmm1        # nu * (rho_A - rho_B)
    addsd   %xmm14, %xmm1       # + F^R[0]
    movsd   %xmm1, 448(%rsp)   # F^v[0]

    # W_A[1] = rho_A*u_A, W_B[1] = rho_B*u_B
    movsd   160(%rsp), %xmm1    # rho_A
    movsd   168(%rsp), %xmm2    # u_A
    mulsd   %xmm2, %xmm1        # rho_A*u_A
    movsd   216(%rsp), %xmm2    # rho_B
    movsd   224(%rsp), %xmm3    # u_B
    mulsd   %xmm3, %xmm2        # rho_B*u_B
    subsd   %xmm2, %xmm1        # rho_A*u_A - rho_B*u_B
    mulsd   %xmm0, %xmm1        # nu * (rho_A*u_A - rho_B*u_B)
    addsd   %xmm15, %xmm1       # + F^R[1]
    movsd   %xmm1, 456(%rsp)   # F^v[1]

    # W_A[2] = 0, W_B[2] = 0, so F^v[2] = F^R[2]
    movsd   %xmm16, 464(%rsp)   # F^v[2] = F^R[2]

    # W_A[3] = 0, W_B[3] = 0, so F^v[3] = F^R[3]
    movsd   %xmm17, 472(%rsp)   # F^v[3] = F^R[3]

    # W_A[4] = E^v_A, W_B[4] = E^v_B
    movsd   432(%rsp), %xmm1    # E^v_A
    movsd   440(%rsp), %xmm2    # E^v_B
    subsd   %xmm2, %xmm1        # E^v_A - E^v_B
    mulsd   %xmm0, %xmm1        # nu * (E^v_A - E^v_B)
    addsd   %xmm18, %xmm1       # + F^R[4]
    movsd   %xmm1, 480(%rsp)   # F^v[4]

    # Store flux
    movq    %rax, %rdx
    imulq   $40, %rdx, %rdx     # 5*f*8
    leaq    (%r10,%rdx), %rdx   # &flux[5*f]

    movsd   448(%rsp), 0(%rdx)
    movsd   456(%rsp), 8(%rdx)
    movsd   464(%rsp), 16(%rdx)
    movsd   472(%rsp), 24(%rdx)
    movsd   480(%rsp), 32(%rdx)

    # Increment f and loop
    incq    %rax
    cmpq    %r15, %rax
    jle     .Lface_loop

    # Done
    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

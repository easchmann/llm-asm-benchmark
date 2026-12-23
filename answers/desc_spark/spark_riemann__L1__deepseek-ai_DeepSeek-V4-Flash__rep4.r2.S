    .text
    .globl spark_riemann

# spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#               long hybrid, double tiny, double *flux)
#
# Registers:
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
    sub    $0x100, %rsp          # stack space for locals

    # Save arguments
    mov    %rdi, %r15            # n
    mov    %rsi, %r12            # qm
    mov    %rdx, %r13            # qp
    mov    %rcx, %r14            # shock
    mov    %r8,  %r10            # hybrid
    movsd  %xmm0, 0xF0(%rsp)     # save tiny
    mov    %r9,  %r11            # flux

    xor    %ebx, %ebx            # f = 0

.loop_faces:
    cmp    %r15, %rbx
    jg     .end_loop

    # Load left state: qp[f-1]
    mov    %r13, %rax
    lea    -1(%rbx), %rcx        # f-1
    inc    %rcx
    imul   $7, %rcx, %rcx
    lea    (%rax,%rcx,8), %rsi   # ptr to left state

    # Load right state: qm[f]
    mov    %r12, %rax
    mov    %rbx, %rcx
    inc    %rcx
    imul   $7, %rcx, %rcx
    lea    (%rax,%rcx,8), %rdi   # ptr to right state

    # Check tiny condition
    movsd  (%rsi), %xmm1         # rho_L
    movsd  32(%rsi), %xmm2       # p_L
    movsd  (%rdi), %xmm3         # rho_R
    movsd  32(%rdi), %xmm4       # p_R
    movsd  0xF0(%rsp), %xmm5     # tiny

    # Check rho_L
    movapd %xmm1, %xmm6
    xorpd  %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    jbe    .check_rho_L_not_small
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_rho_L_not_small:

    # Check p_L
    movapd %xmm2, %xmm6
    ucomisd %xmm7, %xmm6
    jbe    .check_p_L_not_small
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_p_L_not_small:

    # Check rho_R
    movapd %xmm3, %xmm6
    ucomisd %xmm7, %xmm6
    jbe    .check_rho_R_not_small
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_rho_R_not_small:

    # Check p_R
    movapd %xmm4, %xmm6
    ucomisd %xmm7, %xmm6
    jbe    .check_p_R_not_small
    ucomisd %xmm5, %xmm6
    jb     .set_zero_flux
.check_p_R_not_small:

    # Compute speeds
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd  48(%rsi), %xmm5       # gamma_L
    mulsd  %xmm2, %xmm5          # gamma_L * p_L
    divsd  %xmm1, %xmm5          # / rho_L
    sqrtsd %xmm5, %xmm5          # c_L

    # c_R
    movsd  48(%rdi), %xmm6
    mulsd  %xmm4, %xmm6
    divsd  %xmm3, %xmm6
    sqrtsd %xmm6, %xmm6          # c_R

    # Load u_L, u_R
    movsd  8(%rsi), %xmm7        # u_L
    movsd  8(%rdi), %xmm8        # u_R

    # SL = min(u_L - c_L, u_R - c_R)
    movapd %xmm7, %xmm9
    subsd  %xmm5, %xmm9          # u_L - c_L
    movapd %xmm8, %xmm10
    subsd  %xmm6, %xmm10         # u_R - c_R
    minsd  %xmm10, %xmm9        # SL

    # SR = max(u_L + c_L, u_R + c_R)
    movapd %xmm7, %xmm10
    addsd  %xmm5, %xmm10         # u_L + c_L
    movapd %xmm8, %xmm11
    addsd  %xmm6, %xmm11         # u_R + c_R
    maxsd  %xmm11, %xmm10        # SR

    # Compute E_L, E_R
    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L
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

    # E_R similarly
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
    #   0x00: U_L[0..4]
    #   0x28: U_R[0..4]
    #   0x50: F_L[0..4]
    #   0x78: F_R[0..4]
    #   0xA0: Us[0..4]
    #   0xC8: scratch

    # U_L
    movsd  (%rsi), %xmm0         # rho_L
    movsd  %xmm0, 0x00(%rsp)
    movsd  8(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x08(%rsp)
    movsd  16(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x10(%rsp)
    movsd  24(%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x18(%rsp)
    movsd  %xmm12, 0x20(%rsp)    # E_L

    # U_R
    movsd  (%rdi), %xmm0         # rho_R
    movsd  %xmm0, 0x28(%rsp)
    movsd  8(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x30(%rsp)
    movsd  16(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x38(%rsp)
    movsd  24(%rdi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, 0x40(%rsp)
    movsd  %xmm14, 0x48(%rsp)    # E_R

    # F_L
    movsd  (%rsi), %xmm0         # rho
    movsd  8(%rsi), %xmm1         # u
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2          # rho*u
    movsd  %xmm2, 0x50(%rsp)     # F_L[0]

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2          # rho*u^2
    addsd  32(%rsi), %xmm2       # +p
    movsd  %xmm2, 0x58(%rsp)     # F_L[1]

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  16(%rsi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x60(%rsp)     # F_L[2]

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  24(%rsi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x68(%rsp)     # F_L[3]

    movapd %xmm12, %xmm2         # E_L
    addsd  32(%rsi), %xmm2       # E+p
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x70(%rsp)     # F_L[4]

    # F_R
    movsd  (%rdi), %xmm0         # rho
    movsd  8(%rdi), %xmm1         # u
    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x78(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  32(%rdi), %xmm2
    movsd  %xmm2, 0x80(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  16(%rdi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x88(%rsp)

    movapd %xmm0, %xmm2
    mulsd  %xmm1, %xmm2
    movsd  24(%rdi), %xmm3
    mulsd  %xmm3, %xmm2
    movsd  %xmm2, 0x90(%rsp)

    movapd %xmm14, %xmm2         # E_R
    addsd  32(%rdi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, 0x98(%rsp)

    # Check hybrid and shock cells
    mov    %r10, %rax
    test   %rax, %rax
    jz     .use_hllc

    mov    %r14, %rax
    mov    %rbx, %rcx
    sub    $1, %rcx
    inc    %rcx
    mov    (%rax,%rcx,8), %rax
    test   %rax, %rax
    jnz    .use_hlle

    mov    %r14, %rax
    mov    %rbx, %rcx
    inc    %rcx
    mov    (%rax,%rcx,8), %rax
    test   %rax, %rax
    jnz    .use_hlle

.use_hllc:
    # HLLC
    # Check SL >= 0
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm9
    jae    .store_F_L

    # Compute qs
    movsd  (%rdi), %xmm0         # rho_R
    movsd  8(%rdi), %xmm1         # u_R
    movapd %xmm10, %xmm2         # SR
    subsd  %xmm1, %xmm2          # SR-u_R
    mulsd  %xmm0, %xmm2          # rho_R*(SR-u_R)
    mulsd  %xmm1, %xmm2          # *u_R
    movapd %xmm2, %xmm3          # numerator part

    movsd  (%rsi), %xmm0         # rho_L
    movsd  8(%rsi), %xmm1         # u_L
    movapd %xmm9, %xmm2          # SL
    subsd  %xmm1, %xmm2          # SL-u_L
    mulsd  %xmm0, %xmm2          # rho_L*(SL-u_L)
    mulsd  %xmm1, %xmm2          # *u_L
    subsd  %xmm2, %xmm3          # - part2
    movsd  32(%rsi), %xmm0       # p_L
    addsd  %xmm0, %xmm3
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

    divsd  %xmm2, %xmm3          # qs

    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd  (%rsi), %xmm0
    movsd  8(%rsi), %xmm1
    movapd %xmm9, %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm0, %xmm2          # rho_L*(SL-u_L)
    movapd %xmm3, %xmm4
    subsd  %xmm1, %xmm4          # qs-u_L
    mulsd  %xmm4, %xmm2
    movsd  32(%rsi), %xmm0
    addsd  %xmm0, %xmm2          # ps

    # Check qs >= 0
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jb     .check_SR_ge_zero

    # K = L, S = SL
    mov    %rsi, %rax
    movapd %xmm9, %xmm1
    jmp    .compute_Us

.check_SR_ge_zero:
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jb     .store_F_R

    # K = R, S = SR
    mov    %rdi, %rax
    movapd %xmm10, %xmm1
    jmp    .compute_Us

.compute_Us:
    # Us components using S in xmm1, qs in xmm3, ps in xmm2
    movapd %xmm1, %xmm0
    subsd  %xmm3, %xmm0          # d = S - qs
    movapd %xmm0, %xmm6          # save d

    movsd  8(%rax), %xmm5        # u_K
    movapd %xmm1, %xmm4
    subsd  %xmm5, %xmm4          # S-u_K
    movapd %xmm4, %xmm7

    # Us[0]
    movsd  (%rax), %xmm0         # rho_K
    mulsd  %xmm4, %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0xA0(%rsp)

    # Us[1]
    movapd %xmm0, %xmm8
    mulsd  %xmm3, %xmm8
    movsd  %xmm8, 0xA8(%rsp)

    # Us[2]
    movsd  16(%rax), %xmm0
    mulsd  %xmm4, %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0xB0(%rsp)

    # Us[3]
    movsd  24(%rax), %xmm0
    mulsd  %xmm4, %xmm0
    divsd  %xmm6, %xmm0
    movsd  %xmm0, 0xB8(%rsp)

    # Us[4]
    movsd  56(%rax), %xmm0       # E_K
    mulsd  %xmm4, %xmm0
    divsd  %xmm6, %xmm0
    movapd %xmm2, %xmm1          # ps
    mulsd  %xmm3, %xmm1
    movsd  32(%rax), %xmm4       # p_K
    movsd  8(%rax), %xmm5        # u_K
    mulsd  %xmm4, %xmm5
    subsd  %xmm5, %xmm1
    divsd  %xmm6, %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, 0xC0(%rsp)     # Us[4]

    # Determine K pointers
    lea    0x50(%rsp), %rcx      # F_L
    lea    0x00(%rsp), %rdx      # U_L
    cmp    %rsi, %rax
    je     .use_K_L
    lea    0x78(%rsp), %rcx      # F_R
    lea    0x28(%rsp), %rdx      # U_R
.use_K_L:

    # Compute F = F_K + S*(Us - U_K)
    mov    %r11, %rax
    mov    %rbx, %r8
    imul   $5, %r8, %r8
    lea    (%rax,%r8,8), %r9

    movsd  (%rcx), %xmm0
    movsd  (%rdx), %xmm1
    movsd  0xA0(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%r9)

    movsd  8(%rcx), %xmm0
    movsd  8(%rdx), %xmm1
    movsd  0xA8(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 8(%r9)

    movsd  16(%rcx), %xmm0
    movsd  16(%rdx), %xmm1
    movsd  0xB0(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 16(%r9)

    movsd  24(%rcx), %xmm0
    movsd  24(%rdx), %xmm1
    movsd  0xB8(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 24(%r9)

    movsd  32(%rcx), %xmm0
    movsd  32(%rdx), %xmm1
    movsd  0xC0(%rsp), %xmm2
    subsd  %xmm1, %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    movsd  %xmm0, 32(%r9)

    jmp    .next_face

.use_hlle:
    # HLLE
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm9
    ja     .store_F_L

    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jb     .store_F_R

    # else compute formula
    mov    %r11, %rax
    mov    %rbx, %r8
    imul   $5, %r8, %r8
    lea    (%rax,%r8,8), %r9

    movapd %xmm10, %xmm0
    subsd  %xmm9, %xmm0          # SR-SL
    movapd %xmm0, %xmm6

    xor    %ecx, %ecx
.hlle_loop:
    movsd  0x50(%rsp,%rcx,8), %xmm0
    movapd %xmm10, %xmm1
    mulsd  %xmm0, %xmm1

    movsd  0x78(%rsp,%rcx,8), %xmm0
    movapd %xmm9, %xmm2
    mulsd  %xmm0, %xmm2
    subsd  %xmm2, %xmm1

    movsd  0x28(%rsp,%rcx,8), %xmm0
    movsd  0x00(%rsp,%rcx,8), %xmm2
    subsd  %xmm2, %xmm0
    movapd %xmm10, %xmm2
    mulsd  %xmm9, %xmm2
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
    add    $0x100, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.half: .double 0.5

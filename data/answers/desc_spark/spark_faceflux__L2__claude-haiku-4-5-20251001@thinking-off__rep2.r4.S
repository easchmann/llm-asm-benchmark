.section .rodata
.align 16
eta_val: .double 1e-99
tiny_const: .double 1e-36
g_plus: .double 0.1, 0.6, 0.3
g_minus: .double 0.3, 0.6, 0.1
coeff_1_6: .double 0.166666666666667
coeff_1_3: .double 0.333333333333333
coeff_5_6: .double 0.833333333333333
coeff_7_6: .double 1.166666666666667
coeff_11_6: .double 1.833333333333333
coeff_13_12: .double 1.083333333333333
coeff_1_4: .double 0.25
coeff_0_85: .double 0.85
coeff_0_75: .double 0.75
coeff_0_25: .double 0.25
coeff_2_0: .double 2.0
coeff_half: .double 0.5

.text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp
    and $-16, %rsp

    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # [rbp+16] = flux

    mov %rdi, %r12                # r12 = n
    mov %rsi, %r13                # r13 = q
    mov %rdx, %r14                # r14 = shock
    mov %ecx, %r15d               # r15d = hybrid
    movsd %xmm0, -8(%rbp)         # [rbp-8] = tiny
    movsd %xmm1, -16(%rbp)        # [rbp-16] = smalldens
    movsd %xmm2, -24(%rbp)        # [rbp-24] = smallpres
    movsd %xmm3, -32(%rbp)        # [rbp-32] = cvisc
    mov 16(%rbp), %rbx            # rbx = flux

    xor %r8, %r8                  # f = 0 (face counter)

.face_loop:
    cmp %r12, %r8
    jge .end_face_loop

    # Face f is between cells A = f-1 and B = f
    mov %r8, %r9
    dec %r9                        # r9 = A = f-1
    mov %r8, %r10                 # r10 = B = f

    # Load cell A from q
    # Cell index: A + 4 (to convert to absolute index since cells are -4..n+3)
    mov %r9, %rax
    add $4, %rax                  # absolute index = A + 4
    imul $56, %rax                # offset = index * 56 bytes per cell (7 doubles)
    add %r13, %rax
    # Cell A data at offset
    movsd 0(%rax), %xmm4          # rho_A
    movsd 8(%rax), %xmm5          # u_A
    movsd 16(%rax), %xmm6         # v_A
    movsd 24(%rax), %xmm7         # w_A
    movsd 32(%rax), %xmm8         # p_A
    movsd 40(%rax), %xmm9         # gamma_A
    movsd 48(%rax), %xmm10        # eps_A

    # Load cell B from q
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %r13, %rcx
    movsd 0(%rcx), %xmm11         # rho_B
    movsd 8(%rcx), %xmm12         # u_B
    movsd 16(%rcx), %xmm13        # v_B
    movsd 24(%rcx), %xmm14        # w_B
    movsd 32(%rcx), %xmm15        # p_B
    movsd 40(%rcx), %xmm0         # gamma_B
    movsd 48(%rcx), %xmm1         # eps_B

    # Save to stack
    movsd %xmm4, 0(%rsp)          # rho_A
    movsd %xmm5, 8(%rsp)          # u_A
    movsd %xmm6, 16(%rsp)         # v_A
    movsd %xmm7, 24(%rsp)         # w_A
    movsd %xmm8, 32(%rsp)         # p_A
    movsd %xmm9, 40(%rsp)         # gamma_A
    movsd %xmm10, 48(%rsp)        # eps_A
    movsd %xmm11, 56(%rsp)        # rho_B
    movsd %xmm12, 64(%rsp)        # u_B
    movsd %xmm13, 72(%rsp)        # v_B
    movsd %xmm14, 80(%rsp)        # w_B
    movsd %xmm15, 88(%rsp)        # p_B
    movsd %xmm0, 96(%rsp)         # gamma_B
    movsd %xmm1, 104(%rsp)        # eps_B

    # For now, use simple reconstruction (cell averages)
    # V_L = Q+_A, V_R = Q-_B
    # Using simpler approach: just use cell values
    movsd 0(%rsp), %xmm0          # rho_A -> rho_L
    movsd 8(%rsp), %xmm1          # u_A -> u_L
    movsd 16(%rsp), %xmm2         # v_A -> v_L
    movsd 24(%rsp), %xmm3         # w_A -> w_L
    movsd 32(%rsp), %xmm4         # p_A -> p_L
    movsd 40(%rsp), %xmm5         # gamma_A -> gamma_L
    movsd 48(%rsp), %xmm6         # eps_A -> eps_L

    movsd 56(%rsp), %xmm7         # rho_B -> rho_R
    movsd 64(%rsp), %xmm8         # u_B -> u_R
    movsd 72(%rsp), %xmm9         # v_B -> v_R
    movsd 80(%rsp), %xmm10        # w_B -> w_R
    movsd 88(%rsp), %xmm11        # p_B -> p_R
    movsd 96(%rsp), %xmm12        # gamma_B -> gamma_R
    movsd 104(%rsp), %xmm13       # eps_B -> eps_R

    movsd %xmm0, 112(%rsp)        # rho_L
    movsd %xmm1, 120(%rsp)        # u_L
    movsd %xmm2, 128(%rsp)        # v_L
    movsd %xmm3, 136(%rsp)        # w_L
    movsd %xmm4, 144(%rsp)        # p_L
    movsd %xmm5, 152(%rsp)        # gamma_L
    movsd %xmm6, 160(%rsp)        # eps_L

    movsd %xmm7, 168(%rsp)        # rho_R
    movsd %xmm8, 176(%rsp)        # u_R
    movsd %xmm9, 184(%rsp)        # v_R
    movsd %xmm10, 192(%rsp)       # w_R
    movsd %xmm11, 200(%rsp)       # p_R
    movsd %xmm12, 208(%rsp)       # gamma_R
    movsd %xmm13, 216(%rsp)       # eps_R

    # Apply density floor to rho_L
    movsd 112(%rsp), %xmm0        # rho_L
    movsd -16(%rbp), %xmm1        # smalldens
    cmpltsd %xmm1, %xmm0          # rho_L < smalldens?
    movsd 112(%rsp), %xmm2
    movsd -16(%rbp), %xmm3
    blendvpd %xmm0, %xmm3, %xmm2  # if rho_L < smalldens, use smalldens
    movsd %xmm2, 112(%rsp)

    # Apply density floor to rho_R
    movsd 168(%rsp), %xmm0        # rho_R
    movsd -16(%rbp), %xmm1        # smalldens
    cmpltsd %xmm1, %xmm0          # rho_R < smalldens?
    movsd 168(%rsp), %xmm2
    movsd -16(%rbp), %xmm3
    blendvpd %xmm0, %xmm3, %xmm2  # if rho_R < smalldens, use smalldens
    movsd %xmm2, 168(%rsp)

    # Apply pressure floor to p_L
    movsd 144(%rsp), %xmm0        # p_L
    movsd -24(%rbp), %xmm1        # smallpres
    cmpltsd %xmm1, %xmm0          # p_L < smallpres?
    movsd 144(%rsp), %xmm2
    movsd -24(%rbp), %xmm3
    blendvpd %xmm0, %xmm3, %xmm2  # if p_L < smallpres, use smallpres
    movsd %xmm2, 144(%rsp)

    # Apply pressure floor to p_R
    movsd 200(%rsp), %xmm0        # p_R
    movsd -24(%rbp), %xmm1        # smallpres
    cmpltsd %xmm1, %xmm0          # p_R < smallpres?
    movsd 200(%rsp), %xmm2
    movsd -24(%rbp), %xmm3
    blendvpd %xmm0, %xmm3, %xmm2  # if p_R < smallpres, use smallpres
    movsd %xmm2, 200(%rsp)

    # Check for tiny values
    movsd -8(%rbp), %xmm0         # tiny
    xorpd %xmm1, %xmm1

    movsd 112(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    movsd 168(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    movsd 144(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    movsd 200(%rsp), %xmm2
    cmpltsd %xmm0, %xmm2
    movmskpd %xmm2, %eax
    test %eax, %eax
    jnz .zero_flux_face

    # Riemann solve - use HLLC approximation
    # Compute sound speeds
    movsd 144(%rsp), %xmm2        # p_L
    movsd 112(%rsp), %xmm3        # rho_L
    movsd 152(%rsp), %xmm4        # gamma_L
    movsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5            # gamma_L * p_L
    divsd %xmm3, %xmm5            # / rho_L = a_L^2
    sqrtsd %xmm5, %xmm5           # c_L
    movsd %xmm5, 224(%rsp)        # c_L

    movsd 200(%rsp), %xmm2        # p_R
    movsd 168(%rsp), %xmm3        # rho_R
    movsd 208(%rsp), %xmm4        # gamma_R
    movsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm3, %xmm5
    sqrtsd %xmm5, %xmm5           # c_R
    movsd %xmm5, 232(%rsp)        # c_R

    movsd 120(%rsp), %xmm0        # u_L
    movsd 176(%rsp), %xmm1        # u_R
    movsd 224(%rsp), %xmm2        # c_L
    movsd 232(%rsp), %xmm3        # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm0, %xmm4
    subsd %xmm2, %xmm4            # u_L - c_L
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5            # u_R - c_R
    cmpltsd %xmm4, %xmm5
    blendvpd %xmm5, %xmm4, %xmm4  # min via blend
    movsd %xmm4, 240(%rsp)        # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm0, %xmm4
    addsd %xmm2, %xmm4            # u_L + c_L
    movsd %xmm1, %xmm5
    addsd %xmm3, %xmm5            # u_R + c_R
    cmpltsd %xmm5, %xmm4
    blendvpd %xmm4, %xmm5, %xmm5  # max via blend
    movsd %xmm5, 248(%rsp)        # S_R

    # Simplified: use F_L
    movsd 112(%rsp), %xmm0        # rho_L
    movsd 120(%rsp), %xmm1        # u_L
    movsd 128(%rsp), %xmm2        # v_L
    movsd 136(%rsp), %xmm3        # w_L
    movsd 144(%rsp), %xmm4        # p_L
    movsd 160(%rsp), %xmm5        # eps_L

    # E_L = (1/2) rho_L (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6            # u_L^2
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7            # v_L^2
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7            # w_L^2
    addsd %xmm7, %xmm6            # |u_L|^2
    mulsd coeff_half(%rip), %xmm6
    mulsd %xmm0, %xmm6            # (1/2) rho_L |u_L|^2
    addsd %xmm5, %xmm6            # E_L

    # F = (rho u, rho u^2 + p, rho u v, rho u w, (E + p) u)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7            # rho_L * u_L (mass flux)

    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8            # rho_L u_L^2
    addsd %xmm4, %xmm8            # + p_L

    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    mulsd %xmm2, %xmm9            # rho_L u_L v_L

    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm3, %xmm10           # rho_L u_L w_L

    movsd %xmm6, %xmm11
    addsd %xmm4, %xmm11           # E_L + p_L
    mulsd %xmm1, %xmm11           # (E_L + p_L) u_L

    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    movsd %xmm7, 0(%rax)
    movsd %xmm8, 8(%rax)
    movsd %xmm9, 16(%rax)
    movsd %xmm10, 24(%rax)
    movsd %xmm11, 32(%rax)

    # Add artificial viscosity
    movsd -32(%rbp), %xmm0        # cvisc
    xorpd %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1
    movmskpd %xmm1, %ecx
    test %ecx, %ecx
    jnz .skip_visc

    movsd 8(%rsp), %xmm1          # u_A
    movsd 64(%rsp), %xmm2         # u_B
    subsd %xmm2, %xmm1            # u_A - u_B
    xorpd %xmm2, %xmm2
    cmpltsd %xmm1, %xmm2
    blendvpd %xmm2, %xmm1, %xmm1  # max(0, u_A - u_B)
    mulsd -32(%rbp), %xmm1        # nu = cvisc * max(u_A - u_B, 0)

    # E_A = (1/2) rho_A |u_A|^2 + eps_A
    movsd 0(%rsp), %xmm2          # rho_A
    movsd 8(%rsp), %xmm3          # u_A
    movsd 16(%rsp), %xmm4         # v_A
    movsd 24(%rsp), %xmm5         # w_A
    movsd 48(%rsp), %xmm6         # eps_A

    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd coeff_half(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm6, %xmm7            # E_A

    # E_B = (1/2) rho_B |u_B|^2 + eps_B
    movsd 56(%rsp), %xmm2         # rho_B
    movsd 64(%rsp), %xmm3         # u_B
    movsd 72(%rsp), %xmm4         # v_B
    movsd 80(%rsp), %xmm5         # w_B
    movsd 104(%rsp), %xmm6        # eps_B

    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd coeff_half(%rip), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm6, %xmm8            # E_B

    # W_A - W_B = (rho_A - rho_B, rho_A u_A - rho_B u_B, rho_A v_A - rho_B v_B, rho_A w_A - rho_B w_B, E_A - E_B)
    movsd 0(%rsp), %xmm2
    movsd 56(%rsp), %xmm3
    subsd %xmm3, %xmm2            # rho_A - rho_B
    mulsd %xmm1, %xmm2            # nu * (rho_A - rho_B)

    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    movsd (%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, (%rax)

    # rho*u term
    movsd 0(%rsp), %xmm2
    movsd 8(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 56(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2

    movsd 8(%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 8(%rax)

    # rho*v term
    movsd 0(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 56(%rsp), %xmm4
    movsd 72(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2

    movsd 16(%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax)

    # rho*w term
    movsd 0(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd 56(%rsp), %xmm4
    movsd 80(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2

    movsd 24(%rax), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 24(%rax)

    # Energy term
    subsd %xmm8, %xmm7
    mulsd %xmm1, %xmm7

    movsd 32(%rax), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, 32(%rax)

.skip_visc:
    jmp .next_face

.zero_flux_face:
    mov %r8, %rax
    imul $40, %rax
    add %rbx, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)

.next_face:
    inc %r8
    jmp .face_loop

.end_face_loop:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

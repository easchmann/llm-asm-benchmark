.globl spark_riemann
.type spark_riemann, @function

.section .rodata
.align 8
.Lhalf: .double 0.5

.text

spark_riemann:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x180, %rsp

    test   %rdi, %rdi
    jle    .L_return

    /* broadcast tiny to ymm14 */
    vbroadcastsd %xmm0, %ymm14

    xor    %r10d, %r10d          /* f = 0 */
    mov    %rdi, %r15
    inc    %r15                  /* n+1 faces */

.L_face_loop:
    /* Left cell = f-1, right cell = f */
    /* left state at qp[7*f], right state at qm[7*(f+1)] */
    mov    %r10, %rax
    imul   $7, %rax, %rax        /* 7*f */
    lea    (%rdx,%rax,8), %r13   /* qp + 7*f*8 */
    lea    7(%rax), %rbx
    lea    (%rsi,%rbx,8), %r14   /* qm + 7*(f+1)*8 */

    /* Load left and right states */
    vmovupd (%r13), %ymm0
    vmovupd 32(%r13), %ymm1
    vmovupd (%r14), %ymm2
    vmovupd 32(%r14), %ymm3

    /* Save to stack */
    vmovupd %ymm0, 0x00(%rsp)
    vmovupd %ymm1, 0x20(%rsp)
    vmovupd %ymm2, 0x40(%rsp)
    vmovupd %ymm3, 0x60(%rsp)

    /* Tiny check: rho_L, rho_R, p_L, p_R < tau => zero flux */
    vmovsd  0x00(%rsp), %xmm4    /* rho_L */
    vucomisd %xmm14, %xmm4
    jb    .L_zero_flux

    vmovsd  0x40(%rsp), %xmm4    /* rho_R */
    vucomisd %xmm14, %xmm4
    jb    .L_zero_flux

    vmovsd  0x20(%rsp), %xmm4    /* p_L */
    vucomisd %xmm14, %xmm4
    jb    .L_zero_flux

    vmovsd  0x60(%rsp), %xmm4    /* p_R */
    vucomisd %xmm14, %xmm4
    jb    .L_zero_flux

    /* Compute c_L = sqrt(gamma_L * p_L / rho_L) */
    vmovsd  0x20(%rsp), %xmm0    /* p_L */
    vmulsd  0x28(%rsp), %xmm0, %xmm0   /* gamma_L * p_L */
    vdivsd  0x00(%rsp), %xmm0, %xmm0   /* / rho_L */
    vsqrtsd %xmm0, %xmm0, %xmm6        /* c_L */

    /* Compute c_R = sqrt(gamma_R * p_R / rho_R) */
    vmovsd  0x60(%rsp), %xmm0    /* p_R */
    vmulsd  0x68(%rsp), %xmm0, %xmm0   /* gamma_R * p_R */
    vdivsd  0x40(%rsp), %xmm0, %xmm0   /* / rho_R */
    vsqrtsd %xmm0, %xmm0, %xmm7        /* c_R */

    /* u_L, u_R */
    vmovsd  0x08(%rsp), %xmm8    /* u_L */
    vmovsd  0x48(%rsp), %xmm9    /* u_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    vsubsd  %xmm6, %xmm8, %xmm10
    vsubsd  %xmm7, %xmm9, %xmm11
    vminsd  %xmm11, %xmm10, %xmm12
    vmovsd  %xmm12, 0x90(%rsp)

    /* S_R = max(u_L + c_L, u_R + c_R) */
    vaddsd  %xmm6, %xmm8, %xmm10
    vaddsd  %xmm7, %xmm9, %xmm11
    vmaxsd  %xmm11, %xmm10, %xmm13
    vmovsd  %xmm13, 0x98(%rsp)

    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L */
    vmovsd  0x00(%rsp), %xmm0    /* rho_L */
    vmovsd  0x08(%rsp), %xmm1    /* u_L */
    vmulsd  %xmm1, %xmm1, %xmm1
    vmovsd  0x10(%rsp), %xmm2    /* v_L */
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  0x18(%rsp), %xmm2    /* w_L */
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  .Lhalf(%rip), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  0x30(%rsp), %xmm1, %xmm1   /* + eps_L */
    vmovsd  %xmm1, 0xA0(%rsp)

    /* E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + eps_R */
    vmovsd  0x40(%rsp), %xmm0    /* rho_R */
    vmovsd  0x48(%rsp), %xmm1    /* u_R */
    vmulsd  %xmm1, %xmm1, %xmm1
    vmovsd  0x50(%rsp), %xmm2    /* v_R */
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  0x58(%rsp), %xmm2    /* w_R */
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  .Lhalf(%rip), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  0x70(%rsp), %xmm1, %xmm1   /* + eps_R */
    vmovsd  %xmm1, 0xA8(%rsp)

    /* Compute F_L */
    vmovsd  0x00(%rsp), %xmm0    /* rho_L */
    vmovsd  0x08(%rsp), %xmm1    /* u_L */
    vmovsd  0x10(%rsp), %xmm2    /* v_L */
    vmovsd  0x18(%rsp), %xmm3    /* w_L */
    vmovsd  0x20(%rsp), %xmm4    /* p_L */

    vmovsd  %xmm0, 0xB0(%rsp)    /* save rho_L */
    vmulsd  %xmm1, %xmm0, %xmm5  /* rho_L*u_L */
    vmovsd  %xmm5, 0xB8(%rsp)    /* F_L[0] */

    vmulsd  %xmm1, %xmm5, %xmm5  /* rho_L*u_L^2 */
    vaddsd  %xmm4, %xmm5, %xmm5  /* + p_L */
    vmovsd  %xmm5, 0xC0(%rsp)    /* F_L[1] */

    vmulsd  %xmm2, %xmm0, %xmm5  /* rho_L*v_L */
    vmulsd  %xmm1, %xmm5, %xmm5  /* *u_L */
    vmovsd  %xmm5, 0xC8(%rsp)    /* F_L[2] */

    vmulsd  %xmm3, %xmm0, %xmm5  /* rho_L*w_L */
    vmulsd  %xmm1, %xmm5, %xmm5  /* *u_L */
    vmovsd  %xmm5, 0xD0(%rsp)    /* F_L[3] */

    /* F_L[4] = (E_L + p_L) * u_L */
    vmovsd  0xA0(%rsp), %xmm5    /* E_L */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0xD8(%rsp)    /* F_L[4] */

    /* Compute F_R */
    vmovsd  0x40(%rsp), %xmm0    /* rho_R */
    vmovsd  0x48(%rsp), %xmm1    /* u_R */
    vmovsd  0x50(%rsp), %xmm2    /* v_R */
    vmovsd  0x58(%rsp), %xmm3    /* w_R */
    vmovsd  0x60(%rsp), %xmm4    /* p_R */

    vmovsd  %xmm0, 0xE0(%rsp)    /* save rho_R */
    vmulsd  %xmm1, %xmm0, %xmm5  /* rho_R*u_R */
    vmovsd  %xmm5, 0xE8(%rsp)    /* F_R[0] */

    vmulsd  %xmm1, %xmm5, %xmm5  /* rho_R*u_R^2 */
    vaddsd  %xmm4, %xmm5, %xmm5  /* + p_R */
    vmovsd  %xmm5, 0xF0(%rsp)    /* F_R[1] */

    vmulsd  %xmm2, %xmm0, %xmm5  /* rho_R*v_R */
    vmulsd  %xmm1, %xmm5, %xmm5  /* *u_R */
    vmovsd  %xmm5, 0xF8(%rsp)    /* F_R[2] */

    vmulsd  %xmm3, %xmm0, %xmm5  /* rho_R*w_R */
    vmulsd  %xmm1, %xmm5, %xmm5  /* *u_R */
    vmovsd  %xmm5, 0x100(%rsp)   /* F_R[3] */

    /* F_R[4] = (E_R + p_R) * u_R */
    vmovsd  0xA8(%rsp), %xmm5    /* E_R */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0x108(%rsp)   /* F_R[4] */

    /* Check hybrid flag */
    test   %r8, %r8
    je     .L_use_hllc

    /* hybrid != 0: check shock flags for cells f-1 and f */
    mov    %r10, %rax            /* f */
    mov    (%rcx,%rax,8), %rbx   /* shock[f] = cell f-1 */
    test   %rbx, %rbx
    jne    .L_use_hlle
    lea    1(%rax), %rbx
    mov    (%rcx,%rbx,8), %rbx   /* shock[f+1] = cell f */
    test   %rbx, %rbx
    jne    .L_use_hlle
    jmp    .L_use_hllc

.L_use_hlle:
    /* ---- HLLE flux ---- */
    vmovsd  0x90(%rsp), %xmm12   /* S_L */
    vmovsd  0x98(%rsp), %xmm13   /* S_R */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* if S_L > 0 -> F_L */
    vucomisd %xmm0, %xmm12
    ja     .L_write_FL

    /* if S_R < 0 -> F_R, else formula */
    vucomisd %xmm13, %xmm0
    jb    .L_write_FR
    jmp    .L_solve_hlle

.L_solve_hlle:
    /* F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x98(%rsp), %xmm1   /* S_R */

    vsubsd  %xmm0, %xmm1, %xmm15 /* S_R - S_L */
    vmovsd  %xmm15, 0x140(%rsp)

    /* component 0 */
    vmovsd  0xB8(%rsp), %xmm2   /* F_L[0] */
    vmovsd  0xE8(%rsp), %xmm3   /* F_R[0] */
    vmovsd  0x00(%rsp), %xmm4   /* rho_L */
    vmovsd  0x40(%rsp), %xmm5   /* rho_R */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm15, %xmm7, %xmm7
    vmovsd  %xmm7, 0x110(%rsp)

    /* component 1 */
    vmovsd  0xC0(%rsp), %xmm2   /* F_L[1] */
    vmovsd  0xF0(%rsp), %xmm3   /* F_R[1] */
    vmovsd  0x08(%rsp), %xmm4   /* u_L */
    vmulsd  0x00(%rsp), %xmm4, %xmm4  /* rho_L*u_L */
    vmovsd  0x48(%rsp), %xmm5   /* u_R */
    vmulsd  0x40(%rsp), %xmm5, %xmm5  /* rho_R*u_R */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm15, %xmm7, %xmm7
    vmovsd  %xmm7, 0x118(%rsp)

    /* component 2 */
    vmovsd  0xC8(%rsp), %xmm2   /* F_L[2] */
    vmovsd  0xF8(%rsp), %xmm3   /* F_R[2] */
    vmovsd  0x10(%rsp), %xmm4   /* v_L */
    vmulsd  0x00(%rsp), %xmm4, %xmm4  /* rho_L*v_L */
    vmovsd  0x50(%rsp), %xmm5   /* v_R */
    vmulsd  0x40(%rsp), %xmm5, %xmm5  /* rho_R*v_R */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm15, %xmm7, %xmm7
    vmovsd  %xmm7, 0x120(%rsp)

    /* component 3 */
    vmovsd  0xD0(%rsp), %xmm2   /* F_L[3] */
    vmovsd  0x100(%rsp), %xmm3  /* F_R[3] */
    vmovsd  0x18(%rsp), %xmm4   /* w_L */
    vmulsd  0x00(%rsp), %xmm4, %xmm4  /* rho_L*w_L */
    vmovsd  0x58(%rsp), %xmm5   /* w_R */
    vmulsd  0x40(%rsp), %xmm5, %xmm5  /* rho_R*w_R */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm15, %xmm7, %xmm7
    vmovsd  %xmm7, 0x128(%rsp)

    /* component 4 */
    vmovsd  0xD8(%rsp), %xmm2   /* F_L[4] */
    vmovsd  0x108(%rsp), %xmm3  /* F_R[4] */
    vmovsd  0xA0(%rsp), %xmm4   /* E_L */
    vmovsd  0xA8(%rsp), %xmm5   /* E_R */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm15, %xmm7, %xmm7
    vmovsd  %xmm7, 0x130(%rsp)

    jmp    .L_write_from_temp

.L_use_hllc:
    /* ---- HLLC ---- */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x98(%rsp), %xmm1   /* S_R */
    vmovsd  0x08(%rsp), %xmm2   /* u_L */
    vmovsd  0x48(%rsp), %xmm3   /* u_R */
    vmovsd  0x00(%rsp), %xmm4   /* rho_L */
    vmovsd  0x40(%rsp), %xmm5   /* rho_R */

    /* N_L = S_L - u_L, N_R = S_R - u_R */
    vsubsd  %xmm2, %xmm0, %xmm6  /* N_L */
    vsubsd  %xmm3, %xmm1, %xmm7  /* N_R */

    /* rhoL*N_L, rhoR*N_R */
    vmulsd  %xmm4, %xmm6, %xmm8
    vmulsd  %xmm5, %xmm7, %xmm9

    /* denom = rho_R*N_R - rho_L*N_L */
    vsubsd  %xmm8, %xmm9, %xmm10

    /* numerator = rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R */
    vmulsd  %xmm3, %xmm9, %xmm11    /* rho_R*u_R*N_R */
    vmulsd  %xmm2, %xmm8, %xmm12    /* rho_L*u_L*N_L */
    vsubsd  %xmm12, %xmm11, %xmm11
    vaddsd  0x20(%rsp), %xmm11, %xmm11  /* + p_L */
    vsubsd  0x60(%rsp), %xmm11, %xmm11  /* - p_R */
    vdivsd  %xmm10, %xmm11, %xmm13  /* q* */

    /* p* = rho_L*N_L*(q* - u_L) + p_L */
    vmulsd  %xmm4, %xmm6, %xmm14   /* rho_L*N_L */
    vsubsd  %xmm2, %xmm13, %xmm15  /* q* - u_L */
    vmulsd  %xmm14, %xmm15, %xmm15
    vaddsd  0x20(%rsp), %xmm15, %xmm15 /* p* */
    vmovsd  %xmm15, 0x148(%rsp)    /* save p* */

    /* Check S_L >= 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  0x90(%rsp), %xmm14
    vucomisd %xmm0, %xmm14
    jae    .L_write_FL

    /* S_L < 0: check q* >= 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm13
    jae    .L_write_star_L

    /* q* < 0: check S_R >= 0 */
    vmovsd  0x98(%rsp), %xmm14
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm14
    jae    .L_write_star_R

    /* S_R < 0 -> F_R */
    jmp    .L_write_FR

.L_write_star_L:
    /* F_L + S_L*(U*_L - U_L) */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x08(%rsp), %xmm2   /* u_L */
    vmovsd  0x00(%rsp), %xmm4   /* rho_L */

    /* N_L = S_L - u_L, D_L = S_L - q* */
    vsubsd  %xmm2, %xmm0, %xmm5  /* N_L */
    vsubsd  %xmm13, %xmm0, %xmm6 /* D_L */

    /* rho*_L = rho_L * N_L / D_L */
    vdivsd  %xmm6, %xmm5, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm8  /* rho*_L */

    /* p* */
    vmovsd  0x148(%rsp), %xmm15

    /* component 0 */
    vsubsd  %xmm4, %xmm8, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  0xB8(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x110(%rsp)

    /* component 1 */
    vmulsd  %xmm13, %xmm8, %xmm12
    vmulsd  %xmm2, %xmm4, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  0xC0(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x118(%rsp)

    /* component 2 */
    vmovsd  0x10(%rsp), %xmm3   /* v_L */
    vmulsd  %xmm8, %xmm3, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  0xC8(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x120(%rsp)

    /* component 3 */
    vmovsd  0x18(%rsp), %xmm3   /* w_L */
    vmulsd  %xmm8, %xmm3, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  0xD0(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x128(%rsp)

    /* component 4 */
    vmovsd  0xA0(%rsp), %xmm12  /* E_L */
    vmulsd  %xmm5, %xmm12, %xmm3  /* E_L*N_L */
    vmulsd  %xmm13, %xmm15, %xmm15 /* p**q* */
    vaddsd  %xmm15, %xmm3, %xmm3
    vmovsd  0x20(%rsp), %xmm15  /* p_L */
    vmulsd  %xmm2, %xmm15, %xmm15 /* p_L*u_L */
    vsubsd  %xmm15, %xmm3, %xmm3
    vdivsd  %xmm6, %xmm3, %xmm3  /* / D_L */
    vsubsd  %xmm12, %xmm3, %xmm3 /* - E_L */
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  0xD8(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 0x130(%rsp)

    jmp    .L_write_from_temp

.L_write_star_R:
    /* F_R + S_R*(U*_R - U_R) */
    vmovsd  0x98(%rsp), %xmm1   /* S_R */
    vmovsd  0x48(%rsp), %xmm3   /* u_R */
    vmovsd  0x40(%rsp), %xmm4   /* rho_R */

    /* N_R = S_R - u_R, D_R = S_R - q* */
    vsubsd  %xmm3, %xmm1, %xmm5  /* N_R */
    vsubsd  %xmm13, %xmm1, %xmm6 /* D_R */

    /* rho*_R = rho_R * N_R / D_R */
    vdivsd  %xmm6, %xmm5, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm8  /* rho*_R */

    /* p* */
    vmovsd  0x148(%rsp), %xmm15

    /* component 0 */
    vsubsd  %xmm4, %xmm8, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  0xE8(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x110(%rsp)

    /* component 1 */
    vmulsd  %xmm13, %xmm8, %xmm12
    vmulsd  %xmm3, %xmm4, %xmm2
    vsubsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  0xF0(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x118(%rsp)

    /* component 2 */
    vmovsd  0x50(%rsp), %xmm2   /* v_R */
    vmulsd  %xmm8, %xmm2, %xmm12
    vmulsd  %xmm4, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  0xF8(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x120(%rsp)

    /* component 3 */
    vmovsd  0x58(%rsp), %xmm2   /* w_R */
    vmulsd  %xmm8, %xmm2, %xmm12
    vmulsd  %xmm4, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  0x100(%rsp), %xmm12, %xmm12
    vmovsd  %xmm12, 0x128(%rsp)

    /* component 4 */
    vmovsd  0xA8(%rsp), %xmm12  /* E_R */
    vmulsd  %xmm5, %xmm12, %xmm2  /* E_R*N_R */
    vmulsd  %xmm13, %xmm15, %xmm15 /* p**q* */
    vaddsd  %xmm15, %xmm2, %xmm2
    vmovsd  0x60(%rsp), %xmm15  /* p_R */
    vmulsd  %xmm3, %xmm15, %xmm15 /* p_R*u_R */
    vsubsd  %xmm15, %xmm2, %xmm2
    vdivsd  %xmm6, %xmm2, %xmm2  /* / D_R */
    vsubsd  %xmm12, %xmm2, %xmm2 /* - E_R */
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  0x108(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 0x130(%rsp)

    jmp    .L_write_from_temp

.L_write_FL:
    /* Copy F_L to temp */
    vmovsd  0xB8(%rsp), %xmm0
    vmovsd  %xmm0, 0x110(%rsp)
    vmovsd  0xC0(%rsp), %xmm0
    vmovsd  %xmm0, 0x118(%rsp)
    vmovsd  0xC8(%rsp), %xmm0
    vmovsd  %xmm0, 0x120(%rsp)
    vmovsd  0xD0(%rsp), %xmm0
    vmovsd  %xmm0, 0x128(%rsp)
    vmovsd  0xD8(%rsp), %xmm0
    vmovsd  %xmm0, 0x130(%rsp)
    jmp    .L_write_from_temp

.L_write_FR:
    /* Copy F_R to temp */
    vmovsd  0xE8(%rsp), %xmm0
    vmovsd  %xmm0, 0x110(%rsp)
    vmovsd  0xF0(%rsp), %xmm0
    vmovsd  %xmm0, 0x118(%rsp)
    vmovsd  0xF8(%rsp), %xmm0
    vmovsd  %xmm0, 0x120(%rsp)
    vmovsd  0x100(%rsp), %xmm0
    vmovsd  %xmm0, 0x128(%rsp)
    vmovsd  0x108(%rsp), %xmm0
    vmovsd  %xmm0, 0x130(%rsp)

.L_write_from_temp:
    /* Write 5 doubles to flux[5*f .. 5*f+4] */
    mov    %r10, %rax
    imul   $5, %rax, %rax
    lea    (%r9,%rax,8), %rdi
    vmovsd  0x110(%rsp), %xmm0
    vmovsd  %xmm0, (%rdi)
    vmovsd  0x118(%rsp), %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  0x120(%rsp), %xmm0
    vmovsd  %xmm0, 16(%rdi)
    vmovsd  0x128(%rsp), %xmm0
    vmovsd  %xmm0, 24(%rdi)
    vmovsd  0x130(%rsp), %xmm0
    vmovsd  %xmm0, 32(%rdi)
    jmp    .L_next_face

.L_zero_flux:
    /* Write 5 zeros */
    mov    %r10, %rax
    imul   $5, %rax, %rax
    lea    (%r9,%rax,8), %rdi
    xor    %eax, %eax
    mov    %rax, (%rdi)
    mov    %rax, 8(%rdi)
    mov    %rax, 16(%rdi)
    mov    %rax, 24(%rdi)
    mov    %rax, 32(%rdi)

.L_next_face:
    inc    %r10
    cmp    %r15, %r10
    jl     .L_face_loop

.L_return:
    add    $0x180, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size spark_riemann, .-spark_riemann

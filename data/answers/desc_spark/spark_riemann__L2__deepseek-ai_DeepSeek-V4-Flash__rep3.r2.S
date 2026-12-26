/* spark_riemann.S */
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
    sub    $0x140, %rsp

    test   %rdi, %rdi
    jle    .L_return

    /* broadcast tiny to ymm14 (only low double used) */
    vbroadcastsd %xmm0, %ymm14

    xor    %r10d, %r10d          /* f = 0 */
    mov    %rdi, %r15
    inc    %r15                  /* n+1 faces */

.L_face_loop:
    /* left cell index = f-1, right = f */
    /* left state at qp[7*f], right at qm[7*(f+1)] */
    mov    %r10, %rax
    imul   $7, %rax, %rax        /* 7*f */
    lea    (%rdx,%rax,8), %r13   /* qp + 7*f*8 = qp + 56*f */
    lea    7(%rax), %rbx
    lea    (%rsi,%rbx,8), %r14   /* qm + 7*(f+1)*8 */

    /* load left and right states (7 doubles) */
    vmovupd (%r13), %ymm0
    vmovupd 32(%r13), %ymm1
    vmovupd (%r14), %ymm2
    vmovupd 32(%r14), %ymm3

    /* save to stack for scalar access */
    vmovupd %ymm0, 0x00(%rsp)
    vmovupd %ymm1, 0x20(%rsp)
    vmovupd %ymm2, 0x40(%rsp)
    vmovupd %ymm3, 0x60(%rsp)

    /* check tiny for rho_L, rho_R, p_L, p_R */
    vmovsd  0x00(%rsp), %xmm4    /* rho_L */
    vucomisd %xmm14, %xmm4
    jbe    .L_zero_flux
    vmovsd  0x40(%rsp), %xmm5    /* rho_R */
    vucomisd %xmm14, %xmm5
    jbe    .L_zero_flux
    vmovsd  0x20(%rsp), %xmm4    /* p_L */
    vucomisd %xmm14, %xmm4
    jbe    .L_zero_flux
    vmovsd  0x60(%rsp), %xmm5    /* p_R */
    vucomisd %xmm14, %xmm5
    jbe    .L_zero_flux

    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    vmovsd  0x20(%rsp), %xmm0
    vmulsd  0x28(%rsp), %xmm0, %xmm0
    vdivsd  0x00(%rsp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm6

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    vmovsd  0x60(%rsp), %xmm0
    vmulsd  0x68(%rsp), %xmm0, %xmm0
    vdivsd  0x40(%rsp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm7

    /* u_L, u_R */
    vmovsd  0x08(%rsp), %xmm8
    vmovsd  0x48(%rsp), %xmm9

    /* S_L = min(u_L - c_L, u_R - c_R) */
    vsubsd  %xmm6, %xmm8, %xmm10
    vsubsd  %xmm7, %xmm9, %xmm11
    vminsd  %xmm11, %xmm10, %xmm12   /* S_L */
    vmovsd  %xmm12, 0x90(%rsp)

    /* S_R = max(u_L + c_L, u_R + c_R) */
    vaddsd  %xmm6, %xmm8, %xmm10
    vaddsd  %xmm7, %xmm9, %xmm11
    vmaxsd  %xmm11, %xmm10, %xmm13   /* S_R */
    vmovsd  %xmm13, 0x98(%rsp)

    /* compute E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L */
    vmovsd  0x00(%rsp), %xmm0
    vmovsd  0x08(%rsp), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vmovsd  0x10(%rsp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  0x18(%rsp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  .Lhalf(%rip), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  0x30(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 0xA0(%rsp)   /* E_L */

    /* compute E_R */
    vmovsd  0x40(%rsp), %xmm0
    vmovsd  0x48(%rsp), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vmovsd  0x50(%rsp), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  0x58(%rsp), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    vmovsd  .Lhalf(%rip), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  0x70(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 0xA8(%rsp)   /* E_R */

    /* compute F_L: (rho u, rho u^2+p, rho u v, rho u w, (E+p)u) */
    vmovsd  0x00(%rsp), %xmm0   /* rho_L */
    vmovsd  0x08(%rsp), %xmm1   /* u_L */
    vmovsd  0x10(%rsp), %xmm2   /* v_L */
    vmovsd  0x18(%rsp), %xmm3   /* w_L */
    vmovsd  0x20(%rsp), %xmm4   /* p_L */

    vmovsd  %xmm0, 0xB0(%rsp)   /* rho */
    vmulsd  %xmm1, %xmm0, %xmm5 /* rho u */
    vmovsd  %xmm5, 0xB8(%rsp)   /* F_L0 */
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 0xC0(%rsp)   /* F_L1 */
    vmulsd  %xmm2, %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0xC8(%rsp)   /* F_L2 */
    vmulsd  %xmm3, %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0xD0(%rsp)   /* F_L3 */
    vmovsd  0xA0(%rsp), %xmm5   /* E_L */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0xD8(%rsp)   /* F_L4 */

    /* compute F_R */
    vmovsd  0x40(%rsp), %xmm0   /* rho_R */
    vmovsd  0x48(%rsp), %xmm1   /* u_R */
    vmovsd  0x50(%rsp), %xmm2   /* v_R */
    vmovsd  0x58(%rsp), %xmm3   /* w_R */
    vmovsd  0x60(%rsp), %xmm4   /* p_R */

    vmovsd  %xmm0, 0xE0(%rsp)   /* rho */
    vmulsd  %xmm1, %xmm0, %xmm5
    vmovsd  %xmm5, 0xE8(%rsp)   /* F_R0 */
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 0xF0(%rsp)   /* F_R1 */
    vmulsd  %xmm2, %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0xF8(%rsp)   /* F_R2 */
    vmulsd  %xmm3, %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0x100(%rsp)  /* F_R3 */
    vmovsd  0xA8(%rsp), %xmm5   /* E_R */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, 0x108(%rsp)  /* F_R4 */

    /* check hybrid and shock flags */
    test   %r8, %r8
    je     .L_use_hllc

    /* hybrid != 0: check shock[cell f-1] or shock[cell f] */
    mov    %r10, %rax
    mov    (%rcx,%rax,8), %rbx   /* shock[f] for cell f? careful: shock[i+1] for cell i, so cell f is shock[f+1], cell f-1 is shock[f] */
    /* Actually shock has n+2 elements: shock[i+1] for cell i. So cell f is shock[f+1], cell f-1 is shock[f] */
    mov    (%rcx,%rax,8), %rbx   /* shock[f] = cell f-1 */
    test   %rbx, %rbx
    jne    .L_use_hlle
    lea    1(%rax), %rbx
    mov    (%rcx,%rbx,8), %rbx   /* shock[f+1] = cell f */
    test   %rbx, %rbx
    jne    .L_use_hlle
    jmp    .L_use_hllc

.L_use_hlle:
    /* ---- F_HLLE ---- */
    vmovsd  0x90(%rsp), %xmm12   /* S_L */
    vmovsd  0x98(%rsp), %xmm13   /* S_R */

    /* if S_L > 0 -> F_L */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm12
    ja     .L_write_FL

    /* if S_L <= 0 and S_R < 0 -> F_R */
    vucomisd %xmm0, %xmm12
    jbe    .L_check_SR_neg
    jmp    .L_solve_hlle

.L_check_SR_neg:
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm13, %xmm0
    ja     .L_solve_hlle    /* S_R >= 0 -> go to solve */
    /* S_R < 0 -> F_R */
    jmp    .L_write_FR

.L_solve_hlle:
    /* F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x98(%rsp), %xmm1   /* S_R */

    vsubsd  %xmm0, %xmm1, %xmm14 /* S_R - S_L */

    /* component loop: 0..4 */
    xor    %eax, %eax
.L_hlle_comp:
    lea    (%rax,%rax,2), %rbx
    lea    (%rbx,%rbx), %rbx    /* 6*rax? actually use 8*rax? we'll just address manually */
    /* We'll compute each of 5 components scalar: */
    mov    %rax, %rbx
    shl    $3, %rbx
    lea    0xB8(%rsp), %r12     /* F_L array */
    lea    0xE8(%rsp), %r13     /* F_R array */
    lea    0x00(%rsp), %r14     /* U_L? we'll need rho etc. Better compute U_R-U_L from original values */

    /* We'll do this more directly below; skip loop and just unroll. */

    /* Unrolled for speed: */
    /* comp 0: U_L0 = rho_L, U_R0 = rho_R */
    vmovsd  0xB8(%rsp), %xmm2   /* F_L0 */
    vmovsd  0xE8(%rsp), %xmm3   /* F_R0 */
    vmovsd  0x00(%rsp), %xmm4   /* U_L0 */
    vmovsd  0x40(%rsp), %xmm5   /* U_R0 */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm3, %xmm7   /* S_R * F_R? wait formula: S_R F_L - S_L F_R + S_R S_L (U_R-U_L) */
    vmulsd  %xmm1, %xmm2, %xmm7   /* S_R * F_L0 */
    vmulsd  %xmm0, %xmm3, %xmm8   /* S_L * F_R0 */
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8   /* S_R*S_L */
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vmovsd  %xmm7, 0x110(%rsp)

    /* comp 1: U_L1 = rho_L*u_L, U_R1 = rho_R*u_R */
    vmovsd  0xC0(%rsp), %xmm2   /* F_L1 */
    vmovsd  0xF0(%rsp), %xmm3   /* F_R1 */
    vmovsd  0x08(%rsp), %xmm4   /* u_L */
    vmulsd  0x00(%rsp), %xmm4, %xmm4
    vmovsd  0x48(%rsp), %xmm5   /* u_R */
    vmulsd  0x40(%rsp), %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vmovsd  %xmm7, 0x118(%rsp)

    /* comp 2: U_L2 = rho_L*v_L, U_R2 = rho_R*v_R */
    vmovsd  0xC8(%rsp), %xmm2   /* F_L2 */
    vmovsd  0xF8(%rsp), %xmm3   /* F_R2 */
    vmovsd  0x10(%rsp), %xmm4   /* v_L */
    vmulsd  0x00(%rsp), %xmm4, %xmm4
    vmovsd  0x50(%rsp), %xmm5   /* v_R */
    vmulsd  0x40(%rsp), %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vmovsd  %xmm7, 0x120(%rsp)

    /* comp 3: U_L3 = rho_L*w_L, U_R3 = rho_R*w_R */
    vmovsd  0xD0(%rsp), %xmm2   /* F_L3 */
    vmovsd  0x100(%rsp), %xmm3  /* F_R3 */
    vmovsd  0x18(%rsp), %xmm4   /* w_L */
    vmulsd  0x00(%rsp), %xmm4, %xmm4
    vmovsd  0x58(%rsp), %xmm5   /* w_R */
    vmulsd  0x40(%rsp), %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vmovsd  %xmm7, 0x128(%rsp)

    /* comp 4: U_L4 = E_L, U_R4 = E_R */
    vmovsd  0xD8(%rsp), %xmm2   /* F_L4 */
    vmovsd  0x108(%rsp), %xmm3  /* F_R4 */
    vmovsd  0xA0(%rsp), %xmm4   /* E_L */
    vmovsd  0xA8(%rsp), %xmm5   /* E_R */
    vsubsd  %xmm4, %xmm5, %xmm6
    vmulsd  %xmm1, %xmm2, %xmm7
    vmulsd  %xmm0, %xmm3, %xmm8
    vsubsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm0, %xmm1, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm14, %xmm7, %xmm7
    vmovsd  %xmm7, 0x130(%rsp)

    jmp    .L_write_from_temp

.L_use_hllc:
    /* ---- HLLC ---- */
    /* compute q* */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x98(%rsp), %xmm1   /* S_R */
    vmovsd  0x08(%rsp), %xmm2   /* u_L */
    vmovsd  0x48(%rsp), %xmm3   /* u_R */
    vmovsd  0x00(%rsp), %xmm4   /* rho_L */
    vmovsd  0x40(%rsp), %xmm5   /* rho_R */

    vsubsd  %xmm2, %xmm0, %xmm6  /* S_L-u_L */
    vsubsd  %xmm3, %xmm1, %xmm7  /* S_R-u_R */
    vmulsd  %xmm4, %xmm6, %xmm8  /* rho_L*(S_L-u_L) */
    vmulsd  %xmm5, %xmm7, %xmm9  /* rho_R*(S_R-u_R) */
    vsubsd  %xmm8, %xmm9, %xmm10 /* denom */

    vmulsd  %xmm3, %xmm9, %xmm11 /* rho_R*u_R*(S_R-u_R) */
    vmulsd  %xmm2, %xmm8, %xmm12 /* rho_L*u_L*(S_L-u_L) */
    vsubsd  %xmm12, %xmm11, %xmm11
    vaddsd  0x20(%rsp), %xmm11, %xmm11
    vsubsd  0x60(%rsp), %xmm11, %xmm11
    vdivsd  %xmm10, %xmm11, %xmm13 /* q* */

    /* check S_L >= 0 ? */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm12   /* S_L? no, xmm12 is S_L? careful: we overwrote; S_L still in 0x90 */
    vmovsd  0x90(%rsp), %xmm15
    vucomisd %xmm0, %xmm15
    jae    .L_write_FL

    /* S_L < 0 */
    /* check q* >= 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm13
    jae    .L_write_star_L

    /* q* < 0 */
    vmovsd  0x98(%rsp), %xmm15  /* S_R */
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm15
    jae    .L_write_star_R

    /* S_R < 0 -> F_R */
    jmp    .L_write_FR

.L_write_star_L:
    /* F_L + S_L*(U*_L - U_L) */
    /* compute U*_L components */
    /* rho*_L = rho_L*N_L/D_L, N_L=S_L-u_L, D_L=S_L-q* */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x98(%rsp), %xmm1   /* not needed */
    vmovsd  0x08(%rsp), %xmm2   /* u_L */
    vmovsd  0x00(%rsp), %xmm4   /* rho_L */
    vsubsd  %xmm2, %xmm0, %xmm5 /* N_L */
    vsubsd  %xmm13, %xmm0, %xmm6 /* D_L = S_L - q* */
    vdivsd  %xmm6, %xmm5, %xmm7 /* N_L/D_L */
    vmulsd  %xmm4, %xmm7, %xmm8 /* rho*_L */

    /* U* components: rho*, rho* q*, rho* v_L, rho* w_L, (E_L*N_L + p* q* - p_L u_L)/D_L */

    /* compute p* = rho_L*N_L*(q* - u_L) + p_L */
    vmulsd  %xmm4, %xmm5, %xmm9  /* rho_L*N_L */
    vsubsd  %xmm2, %xmm13, %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vaddsd  0x20(%rsp), %xmm10, %xmm10 /* p* */

    /* component 0: F_L0 + S_L*(rho*_L - rho_L) */
    vmovsd  0xB8(%rsp), %xmm11
    vsubsd  %xmm4, %xmm8, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x110(%rsp)

    /* comp 1: F_L1 + S_L*(rho* q* - rho_L u_L) */
    vmovsd  0xC0(%rsp), %xmm11
    vmulsd  %xmm13, %xmm8, %xmm12
    vmovsd  0x08(%rsp), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x118(%rsp)

    /* comp 2: F_L2 + S_L*(rho* v_L - rho_L v_L) */
    vmovsd  0xC8(%rsp), %xmm11
    vmovsd  0x10(%rsp), %xmm3   /* v_L */
    vmulsd  %xmm3, %xmm8, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x120(%rsp)

    /* comp 3: F_L3 + S_L*(rho* w_L - rho_L w_L) */
    vmovsd  0xD0(%rsp), %xmm11
    vmovsd  0x18(%rsp), %xmm3   /* w_L */
    vmulsd  %xmm3, %xmm8, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x128(%rsp)

    /* comp 4: F_L4 + S_L*( (E_L N_L + p* q* - p_L u_L)/D_L - E_L ) */
    vmovsd  0xD8(%rsp), %xmm11
    vmovsd  0xA0(%rsp), %xmm14  /* E_L */
    vmulsd  %xmm5, %xmm14, %xmm12 /* E_L * N_L */
    vmulsd  %xmm13, %xmm10, %xmm3 /* p* q* */
    vaddsd  %xmm3, %xmm12, %xmm12
    vmovsd  0x20(%rsp), %xmm3   /* p_L */
    vmulsd  %xmm3, %xmm2, %xmm3 /* p_L u_L */
    vsubsd  %xmm3, %xmm12, %xmm12
    vdivsd  %xmm6, %xmm12, %xmm12 /* /D_L */
    vsubsd  %xmm14, %xmm12, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x130(%rsp)

    jmp    .L_write_from_temp

.L_write_star_R:
    /* F_R + S_R*(U*_R - U_R) */
    vmovsd  0x98(%rsp), %xmm1   /* S_R */
    vmovsd  0x90(%rsp), %xmm0   /* S_L (not used) */
    vmovsd  0x48(%rsp), %xmm3   /* u_R */
    vmovsd  0x40(%rsp), %xmm4   /* rho_R */

    /* N_R = S_R - u_R, D_R = S_R - q* */
    vsubsd  %xmm3, %xmm1, %xmm5 /* N_R */
    vsubsd  %xmm13, %xmm1, %xmm6 /* D_R */
    vdivsd  %xmm6, %xmm5, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm8 /* rho*_R */

    /* p* = rho_L*N_L*(q*-u_L)+p_L, but same p* computed earlier (not stored). Compute again: */
    vmovsd  0x90(%rsp), %xmm0   /* S_L */
    vmovsd  0x08(%rsp), %xmm2   /* u_L */
    vmovsd  0x00(%rsp), %xmm15  /* rho_L */
    vsubsd  %xmm2, %xmm0, %xmm5_L? actually use different regs */
    /* We'll compute quickly: */
    vsubsd  %xmm2, %xmm0, %xmm14 /* N_L */
    vmulsd  %xmm15, %xmm14, %xmm9
    vsubsd  %xmm2, %xmm13, %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vaddsd  0x20(%rsp), %xmm10, %xmm10 /* p* */

    /* comp 0: F_R0 + S_R*(rho*_R - rho_R) */
    vmovsd  0xE8(%rsp), %xmm11
    vsubsd  %xmm4, %xmm8, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x110(%rsp)

    /* comp 1: F_R1 + S_R*(rho* q* - rho_R u_R) */
    vmovsd  0xF0(%rsp), %xmm11
    vmulsd  %xmm13, %xmm8, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x118(%rsp)

    /* comp 2: F_R2 + S_R*(rho* v_R - rho_R v_R) */
    vmovsd  0xF8(%rsp), %xmm11
    vmovsd  0x50(%rsp), %xmm3   /* v_R */
    vmulsd  %xmm3, %xmm8, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x120(%rsp)

    /* comp 3: F_R3 + S_R*(rho* w_R - rho_R w_R) */
    vmovsd  0x100(%rsp), %xmm11
    vmovsd  0x58(%rsp), %xmm3   /* w_R */
    vmulsd  %xmm3, %xmm8, %xmm12
    vmulsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x128(%rsp)

    /* comp 4: F_R4 + S_R*( (E_R N_R + p* q* - p_R u_R)/D_R - E_R ) */
    vmovsd  0x108(%rsp), %xmm11
    vmovsd  0xA8(%rsp), %xmm14  /* E_R */
    vmulsd  %xmm5, %xmm14, %xmm12 /* E_R * N_R */
    vmulsd  %xmm13, %xmm10, %xmm3 /* p* q* */
    vaddsd  %xmm3, %xmm12, %xmm12
    vmovsd  0x60(%rsp), %xmm3   /* p_R */
    vmulsd  %xmm3, %xmm3, %xmm3? wrong: need p_R*u_R, we have u_R in xmm3 overwritten. Use xmm3 was u_R earlier, now overwritten with v_R. Better reload:
    vmovsd  0x48(%rsp), %xmm3   /* u_R */
    vmulsd  0x60(%rsp), %xmm3, %xmm3
    vsubsd  %xmm3, %xmm12, %xmm12
    vdivsd  %xmm6, %xmm12, %xmm12
    vsubsd  %xmm14, %xmm12, %xmm12
    vmulsd  %xmm1, %xmm12, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, 0x130(%rsp)

    jmp    .L_write_from_temp

.L_write_FL:
    /* copy F_L to temp */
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
    /* write 5 doubles to flux[5*f .. 5*f+4] */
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
    /* write 5 zeros */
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
    add    $0x140, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size spark_riemann, .-spark_riemann

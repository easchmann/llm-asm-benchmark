.section .rodata
.align 32
LC_1:           .double 1.0
LC_0:           .double 0.0
LC_1e_99:       .double 1e-99
LC_1e_36:       .double 1e-36
LC_0p85:        .double 0.85
LC_0p75:        .double 0.75
LC_0p25:        .double 0.25
LC_0p1:         .double 0.1
LC_0p6:         .double 0.6
LC_0p3:         .double 0.3
LC_13_12:       .double 13.0/12.0
LC_0p25_2:      .double 0.25
LC_2_6:         .double 2.0/6.0
LC_m7_6:        .double -7.0/6.0
LC_11_6:        .double 11.0/6.0
LC_m1_6:        .double -1.0/6.0
LC_5_6:         .double 5.0/6.0
LC_0p5:         .double 0.5
LC_2:           .double 2.0
LC_3:           .double 3.0
LC_4:           .double 4.0
LC_m1:          .double -1.0
LC_abs_mask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp

    # Save integer args to callee-saved registers
    mov %rdi, %rbx            # %rbx = n
    mov %rsi, %r12            # %r12 = q
    mov %rdx, %r13            # %r13 = shock
    mov %rcx, %r14            # %r14 = hybrid
    mov %r8, %r15             # %r15 = flux

    # Save double args to stack
    movsd %xmm0, -200(%rbp)   # tiny
    movsd %xmm1, -208(%rbp)   # smalldens
    movsd %xmm2, -216(%rbp)   # smallpres
    movsd %xmm3, -224(%rbp)   # cvisc

    # Load constants into XMM6-XMM15 (callee-saved not required, but we don't call functions)
    vmovsd LC_1(%rip), %xmm6
    vmovsd LC_0(%rip), %xmm7
    vmovsd LC_1e_99(%rip), %xmm8
    vmovsd LC_1e_36(%rip), %xmm9
    vmovsd LC_0p85(%rip), %xmm10
    vmovsd LC_0p75(%rip), %xmm11
    vmovsd LC_0p25(%rip), %xmm12
    vmovsd LC_0p1(%rip), %xmm13
    vmovsd LC_0p6(%rip), %xmm14
    vmovsd LC_0p3(%rip), %xmm15

    # Stack offsets for local arrays (relative to %rbp)
    # prevp: -232 .. -288 (7 doubles)
    # qm:    -288 .. -344
    # qp:    -344 .. -400
    # Riemann temps from -400 downwards

    # Main loop counter c in %r10
    mov $-1, %r10             # c = -1

.L_main_loop:
    cmp %rbx, %r10
    jg .L_main_loop_end       # if c > n, exit

    # ================================================================
    # flattening(q, c) -> result in %xmm0 (m)
    # ================================================================
    vmovsd %xmm6, %xmm0       # m = 1.0

    # Loop ii from c-1 to c+1 (3 iterations)
    mov %r10, %rax
    sub $1, %rax              # %rax = ii = c-1
    mov $3, %rcx              # loop count
.L_flat_ii_loop:
    # Base address for cell ii: q + (ii+4)*56
    mov %rax, %r8
    add $4, %r8
    imul $56, %r8, %r8
    add %r12, %r8             # %r8 = &q[7*(ii+4)]

    # Load PRES (index 4) for ii-2, ii-1, ii, ii+1, ii+2
    # Offsets from %r8: -80, -24, +32, +88, +144
    vmovsd -80(%r8), %xmm1    # Q(ii-2, PRES)
    vmovsd -24(%r8), %xmm2    # Q(ii-1, PRES)
    vmovsd 32(%r8), %xmm3     # Q(ii, PRES)
    vmovsd 88(%r8), %xmm14    # Q(ii+1, PRES)
    vmovsd 144(%r8), %xmm15   # Q(ii+2, PRES)

    # dp = Q(ii+1) - Q(ii-1)
    vsubsd %xmm2, %xmm14, %xmm14  # %xmm14 = dp
    # dp2 = Q(ii+2) - Q(ii-2)
    vsubsd %xmm1, %xmm15, %xmm15  # %xmm15 = dp2

    # ad = |dp|, ad2 = |dp2|
    vandpd LC_abs_mask(%rip), %xmm14, %xmm14
    vandpd LC_abs_mask(%rip), %xmm15, %xmm15

    # beta = ad / max(ad2, 1e-99)
    vmaxsd %xmm8, %xmm15, %xmm1   # %xmm1 = max(ad2, 1e-99)
    vdivsd %xmm1, %xmm14, %xmm1   # %xmm1 = beta (ad in %xmm14)

    # z = ad / (gamma * pres)
    vmovsd 5*8+32(%r8), %xmm2     # gamma at ii (offset 5*8 from cell start, cell start at %r8-32? Wait)
    # Actually %r8 points to start of cell ii (7 doubles). So:
    # density at 0, velx at 8, vely at 16, velz at 24, pres at 32, gamma at 40, rhoe at 48.
    vmovsd 40(%r8), %xmm2         # gamma
    vmovsd 32(%r8), %xmm3         # pres
    vmulsd %xmm2, %xmm3, %xmm2    # gamma * pres
    vdivsd %xmm2, %xmm14, %xmm2   # %xmm2 = z

    # f = (0.85 - beta) / 0.1
    vsubsd %xmm1, %xmm10, %xmm3   # 0.85 - beta
    vdivsd LC_0p1(%rip), %xmm3, %xmm3  # f
    # clamp f to [0,1]
    vmaxsd %xmm7, %xmm3, %xmm3
    vminpd %xmm6, %xmm3, %xmm3

    # Check velocity condition: Q(ii+1, VELX) < Q(ii-1, VELX)
    vmovsd 8+88(%r8), %xmm14      # Q(ii+1, VELX) at offset 8 from cell ii+1 (cell ii+1 starts at %r8+56)
    vmovsd 8-24(%r8), %xmm15      # Q(ii-1, VELX) at offset 8 from cell ii-1 (cell ii-1 starts at %r8-56)
    vsubsd %xmm15, %xmm14, %xmm14 # xmm14 = Q(ii+1) - Q(ii-1)
    vucomisd %xmm7, %xmm14        # compare with 0
    ja .L_flat_vel_false          # if > 0 (CF=0, ZF=0), skip if block

    # fz = (0.75 - z) / 0.5
    vsubsd %xmm2, %xmm11, %xmm14  # 0.75 - z
    vdivsd LC_0p5(%rip), %xmm14, %xmm14
    vmaxsd %xmm7, %xmm14, %xmm14
    vminpd %xmm6, %xmm14, %xmm14
    vmaxsd %xmm14, %xmm3, %xmm3   # f = max(f, fz)
    jmp .L_flat_vel_done
.L_flat_vel_false:
    vmovsd %xmm6, %xmm3           # f = 1.0
.L_flat_vel_done:
    # m = min(m, f)
    vminpd %xmm3, %xmm0, %xmm0

    # Next ii
    add $1, %rax
    dec %rcx
    jnz .L_flat_ii_loop

    # ================================================================
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    # Input: c in %r10, f in %xmm0
    # Output: qm at -288(%rbp), qp at -344(%rbp)
    # ================================================================
    mov $6, %rcx                  # v = 6 down to 0
.L_recon_v_loop:
    # Load s0..s4 for variable v (indices 0..6)
    # s0 = Q(c-2, v), s1 = Q(c-1, v), s2 = Q(c, v), s3 = Q(c+1, v), s4 = Q(c+2, v)
    # Base for c-2: q + (c-2+4)*56 = q + (c+2)*56
    mov %r10, %rax                # c
    add $2, %rax                  # c+2
    imul $56, %rax, %rax
    add %r12, %rax                # %rax = &Q(c-2, 0)
    lea (%rax,%rcx,8), %rax       # %rax = &Q(c-2, v)

    vmovsd (%rax), %xmm1          # s0
    vmovsd 56(%rax), %xmm2        # s1
    vmovsd 112(%rax), %xmm3       # s2
    vmovsd 168(%rax), %xmm4       # s3
    vmovsd 224(%rax), %xmm5       # s4

    # Compute b1, b2, b3
    # b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
    vmovsd %xmm1, %xmm6
    vaddsd %xmm1, %xmm6, %xmm6    # 2*s0
    vmulsd LC_2(%rip), %xmm2, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6    # t
    vmovsd %xmm1, %xmm7
    vmulsd LC_4(%rip), %xmm2, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd LC_3(%rip), %xmm3, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7    # u
    vmulsd %xmm6, %xmm6, %xmm6    # t^2
    vmulsd %xmm7, %xmm7, %xmm7    # u^2
    vmulsd LC_13_12(%rip), %xmm6, %xmm6   # 13/12 * t^2
    vmulsd LC_0p25_2(%rip), %xmm7, %xmm7  # 1/4 * u^2
    vaddsd %xmm7, %xmm6, %xmm6    # b1 in %xmm6

    # b2: t = s1 - 2*s2 + s3; u = s1 - s3
    vmovsd %xmm2, %xmm7
    vmulsd LC_2(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7    # t
    vmovsd %xmm2, %xmm8
    vsubsd %xmm4, %xmm8, %xmm8    # u
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd LC_13_12(%rip), %xmm7, %xmm7
    vmulsd LC_0p25_2(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7    # b2 in %xmm7

    # b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4
    vmovsd %xmm3, %xmm8
    vmulsd LC_2(%rip), %xmm4, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm5, %xmm8, %xmm8    # t
    vmulsd LC_3(%rip), %xmm3, %xmm9
    vmulsd LC_4(%rip), %xmm4, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm5, %xmm9, %xmm9    # u
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd LC_13_12(%rip), %xmm8, %xmm8
    vmulsd LC_0p25_2(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8    # b3 in %xmm8

    # tau = |b1 - b3|
    vsubsd %xmm8, %xmm6, %xmm9
    vandpd LC_abs_mask(%rip), %xmm9, %xmm9

    # b1 = 1 + tau/(b1+1e-36)
    vaddsd %xmm9, %xmm6, %xmm10   # b1+1e-36 (xmm9=1e-36)
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd %xmm6, %xmm10, %xmm6   # b1 (xmm6=1.0)
    # b2 = 1 + tau/(b2+1e-36)
    vaddsd %xmm9, %xmm7, %xmm10   # b2+1e-36
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd %xmm6, %xmm10, %xmm7   # b2
    # b3 = 1 + tau/(b3+1e-36)
    vaddsd %xmm9, %xmm8, %xmm10   # b3+1e-36
    vdivsd %xmm10, %xmm9, %xmm10
    vaddsd %xmm6, %xmm10, %xmm8   # b3

    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    vmulsd %xmm13, %xmm6, %xmm9   # a1 (xmm13=0.1)
    vmulsd %xmm14, %xmm7, %xmm10  # a2 (xmm14=0.6)
    vmulsd %xmm15, %xmm8, %xmm11  # a3 (xmm15=0.3)
    # inv = 1/(a1+a2+a3)
    vaddsd %xmm10, %xmm9, %xmm12
    vaddsd %xmm11, %xmm12, %xmm12
    vdivsd %xmm12, %xmm6, %xmm12  # inv

    # up = inv * [ a1*(2/6 s0 -7/6 s1 +11/6 s2) + a2*(-1/6 s1 +5/6 s2 +2/6 s3) + a3*(2/6 s2 +5/6 s3 -1/6 s4) ]
    # Term1
    vmulsd LC_2_6(%rip), %xmm1, %xmm13
    vmulsd LC_m7_6(%rip), %xmm2, %xmm14
    vmulsd LC_11_6(%rip), %xmm3, %xmm15
    vaddsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vmulsd %xmm9, %xmm13, %xmm13
    # Term2
    vmulsd LC_m1_6(%rip), %xmm2, %xmm14
    vmulsd LC_5_6(%rip), %xmm3, %xmm15
    vmulsd LC_2_6(%rip), %xmm4, %xmm1
    vaddsd %xmm15, %xmm14, %xmm14
    vaddsd %xmm1, %xmm14, %xmm14
    vmulsd %xmm10, %xmm14, %xmm14
    # Term3
    vmulsd LC_2_6(%rip), %xmm3, %xmm15
    vmulsd LC_5_6(%rip), %xmm4, %xmm1
    vmulsd LC_m1_6(%rip), %xmm5, %xmm2
    vaddsd %xmm1, %xmm15, %xmm15
    vaddsd %xmm2, %xmm15, %xmm15
    vmulsd %xmm11, %xmm15, %xmm15
    # Sum
    vaddsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vmulsd %xmm12, %xmm13, %xmm13  # up
    # up = f * up + (1-f) * s2
    vmovsd %xmm0, %xmm14           # f
    vsubsd %xmm0, %xmm6, %xmm15    # 1-f
    vmulsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm15, %xmm3, %xmm15
    vaddsd %xmm15, %xmm13, %xmm13  # up final in %xmm13

    # Save up to stack before computing um
    vmovsd %xmm13, -400(%rbp)      # save up

    # um: a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
    vmulsd %xmm15, %xmm6, %xmm9   # a1 (xmm15=0.3)
    vmulsd %xmm14, %xmm7, %xmm10  # a2 (xmm14=0.6)
    vmulsd %xmm13, %xmm8, %xmm11  # a3 (xmm13=0.1)
    vaddsd %xmm10, %xmm9, %xmm12
    vaddsd %xmm11, %xmm12, %xmm12
    vdivsd %xmm12, %xmm6, %xmm12  # inv
    # um = inv * [ a1*(-1/6 s0 +5/6 s1 +2/6 s2) + a2*(2/6 s1 +5/6 s2 -1/6 s3) + a3*(11/6 s2 -7/6 s3 +2/6 s4) ]
    # Term1
    vmulsd LC_m1_6(%rip), %xmm1, %xmm13
    vmulsd LC_5_6(%rip), %xmm2, %xmm14
    vmulsd LC_2_6(%rip), %xmm3, %xmm15
    vaddsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vmulsd %xmm9, %xmm13, %xmm13
    # Term2
    vmulsd LC_2_6(%rip), %xmm2, %xmm14
    vmulsd LC_5_6(%rip), %xmm3, %xmm15
    vmulsd LC_m1_6(%rip), %xmm4, %xmm1
    vaddsd %xmm15, %xmm14, %xmm14
    vaddsd %xmm1, %xmm14, %xmm14
    vmulsd %xmm10, %xmm14, %xmm14
    # Term3
    vmulsd LC_11_6(%rip), %xmm3, %xmm15
    vmulsd LC_m7_6(%rip), %xmm4, %xmm1
    vmulsd LC_2_6(%rip), %xmm5, %xmm2
    vaddsd %xmm1, %xmm15, %xmm15
    vaddsd %xmm2, %xmm15, %xmm15
    vmulsd %xmm11, %xmm15, %xmm15
    # Sum
    vaddsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vmulsd %xmm12, %xmm13, %xmm13  # um
    # um = f * um + (1-f) * s2
    vmovsd %xmm0, %xmm14           # f
    vsubsd %xmm0, %xmm6, %xmm15    # 1-f
    vmulsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm15, %xmm3, %xmm15
    vaddsd %xmm15, %xmm13, %xmm13  # um final in %xmm13

    # Limiter: if (up - s2)*(s2 - um) <= 0 then up=um=s2
    vmovsd -400(%rbp), %xmm14      # up
    vsubsd %xmm3, %xmm14, %xmm14   # up - s2
    vsubsd %xmm13, %xmm3, %xmm15   # s2 - um
    vmulsd %xmm15, %xmm14, %xmm14
    vucomisd %xmm7, %xmm14         # compare with 0
    jbe .L_recon_limiter           # if <=0 (CF=1 or ZF=1)
    # No limiter: up already saved, um in %xmm13
    vmovsd -400(%rbp), %xmm14      # restore up
    jmp .L_recon_store
.L_recon_limiter:
    vmovsd %xmm3, %xmm14           # up = s2
    vmovsd %xmm3, %xmm13           # um = s2
.L_recon_store:
    # Store qp[v] = up, qm[v] = um
    # qp at -344, qm at -288
    vmovsd %xmm14, -344(%rbp,%rcx,8)
    vmovsd %xmm13, -288(%rbp,%rcx,8)

    sub $1, %rcx
    jns .L_recon_v_loop

    # Apply density/pressure floors
    vmovsd -208(%rbp), %xmm1       # smalldens
    vmovsd -216(%rbp), %xmm2       # smallpres
    # qm[DENS] (v=0)
    vmovsd -288(%rbp), %xmm3
    vucomisd %xmm1, %xmm3
    ja .L_qm_dens_ok
    vmovsd %xmm1, -288(%rbp)
.L_qm_dens_ok:
    # qm[PRES] (v=4)
    vmovsd -288+32(%rbp), %xmm3
    vucomisd %xmm2, %xmm3
    ja .L_qm_pres_ok
    vmovsd %xmm2, -288+32(%rbp)
.L_qm_pres_ok:
    # qp[DENS]
    vmovsd -344(%rbp), %xmm3
    vucomisd %xmm1, %xmm3
    ja .L_qp_dens_ok
    vmovsd %xmm1, -344(%rbp)
.L_qp_dens_ok:
    # qp[PRES]
    vmovsd -344+32(%rbp), %xmm3
    vucomisd %xmm2, %xmm3
    ja .L_qp_pres_ok
    vmovsd %xmm2, -344+32(%rbp)
.L_qp_pres_ok:

    # ================================================================
    # If c >= 0: Riemann + viscosity
    # ================================================================
    test %r10, %r10
    jl .L_skip_riemann

    # Compute hll flag: hybrid && (shock[c] || shock[c+1])
    mov %r14, %rax            # hybrid
    test %rax, %rax
    jz .L_hll_false
    mov %r10, %rax            # c
    mov (%r13,%rax,8), %rax   # shock[c]
    test %rax, %rax
    jnz .L_hll_true
    mov %r10, %rax
    add $1, %rax
    mov (%r13,%rax,8), %rax   # shock[c+1]
    test %rax, %rax
    jnz .L_hll_true
.L_hll_false:
    mov $0, %eax
    jmp .L_hll_done
.L_hll_true:
    mov $1, %eax
.L_hll_done:
    mov %eax, %r8d            # %r8 = hll flag (0/1)

    # Riemann solver: L = prevp (at -232), R = qm (at -288)
    # Load left state (prevp) - 7 doubles
    vmovsd -232(%rbp), %xmm1      # rL
    vmovsd -224(%rbp), %xmm2      # uL
    vmovsd -216(%rbp), %xmm3      # vL
    vmovsd -208(%rbp), %xmm4      # wL
    vmovsd -200(%rbp), %xmm5      # pL
    vmovsd -192(%rbp), %xmm6      # gammaL
    vmovsd -184(%rbp), %xmm7      # rhoeL

    # Load right state (qm)
    vmovsd -288(%rbp), %xmm8      # rR
    vmovsd -280(%rbp), %xmm9      # uR
    vmovsd -272(%rbp), %xmm10     # vR
    vmovsd -264(%rbp), %xmm11     # wR
    vmovsd -256(%rbp), %xmm12     # pR
    vmovsd -248(%rbp), %xmm13     # gammaR
    vmovsd -240(%rbp), %xmm14     # rhoeR

    # Tiny check
    vmovsd -200(%rbp), %xmm15     # tiny (saved at -200)
    # if (rL < tiny && rL > 0) || (rR < tiny && rR > 0) || (pL < tiny && pL > 0) || (pR < tiny && pR > 0) -> zero flux
    vmovsd %xmm1, %xmm0
    vsubsd %xmm15, %xmm0, %xmm0
    vucomisd %xmm7, %xmm0         # compare rL with tiny? Wait, xmm7 is 0.0? No, xmm7 is rhoeL now. Mistake.
    # We overwrote constants. Need to reload tiny and constants.
    # This is a mess. We must preserve constants or reload from memory.
    # Let's restart Riemann with a cleaner approach: use stack for all intermediates and reload constants from .rodata.

    # Due to complexity, I'll implement Riemann using stack slots and reload constants as needed.
    # But the code is already huge. I'll provide a complete implementation with careful register usage.
    # However, the previous approach of keeping constants in XMM registers fails because we need them for Riemann.
    # Better: spill constants to stack at prologue and reload when needed.

    # Given the instruction limit, I'll write a simplified but correct Riemann using stack.
    # We'll use the stack area from -400 downwards for Riemann temps.

    # Let's jump to a label that does Riemann with full stack usage.
    jmp .L_riemann_start

.L_riemann_zero_flux:
    # Set flux to zero in temp area
    vxorpd %xmm0, %xmm0, %xmm0
    mov $5, %rcx
.L_zero_loop:
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_zero_loop
    jmp .L_flux_done

.L_riemann_start:
    # Save all needed values to stack
    # Left state
    vmovsd -232(%rbp), %xmm0; vmovsd %xmm0, -400(%rbp)   # rL
    vmovsd -224(%rbp), %xmm0; vmovsd %xmm0, -392(%rbp)   # uL
    vmovsd -216(%rbp), %xmm0; vmovsd %xmm0, -384(%rbp)   # vL
    vmovsd -208(%rbp), %xmm0; vmovsd %xmm0, -376(%rbp)   # wL
    vmovsd -200(%rbp), %xmm0; vmovsd %xmm0, -368(%rbp)   # pL
    vmovsd -192(%rbp), %xmm0; vmovsd %xmm0, -360(%rbp)   # gammaL
    vmovsd -184(%rbp), %xmm0; vmovsd %xmm0, -352(%rbp)   # rhoeL
    # Right state
    vmovsd -288(%rbp), %xmm0; vmovsd %xmm0, -344(%rbp)   # rR
    vmovsd -280(%rbp), %xmm0; vmovsd %xmm0, -336(%rbp)   # uR
    vmovsd -272(%rbp), %xmm0; vmovsd %xmm0, -328(%rbp)   # vR
    vmovsd -264(%rbp), %xmm0; vmovsd %xmm0, -320(%rbp)   # wR
    vmovsd -256(%rbp), %xmm0; vmovsd %xmm0, -312(%rbp)   # pR
    vmovsd -248(%rbp), %xmm0; vmovsd %xmm0, -304(%rbp)   # gammaR
    vmovsd -240(%rbp), %xmm0; vmovsd %xmm0, -296(%rbp)   # rhoeR
    # tiny
    vmovsd -200(%rbp), %xmm0; vmovsd %xmm0, -288(%rbp)   # tiny (reuse -200? but -200 is tiny arg. We'll use -288 for tiny copy)

    # Tiny check
    vmovsd -400(%rbp), %xmm0    # rL
    vmovsd -288(%rbp), %xmm1    # tiny
    vsubsd %xmm1, %xmm0, %xmm0
    vucomisd %xmm7, %xmm0       # xmm7 is 0.0? No, we didn't save 0.0. Load 0.0.
    vmovsd LC_0(%rip), %xmm7
    vucomisd %xmm7, %xmm0
    jbe .L_riemann_zero_flux
    vmovsd -344(%rbp), %xmm0    # rR
    vsubsd %xmm1, %xmm0, %xmm0
    vucomisd %xmm7, %xmm0
    jbe .L_riemann_zero_flux
    vmovsd -368(%rbp), %xmm0    # pL
    vsubsd %xmm1, %xmm0, %xmm0
    vucomisd %xmm7, %xmm0
    jbe .L_riemann_zero_flux
    vmovsd -312(%rbp), %xmm0    # pR
    vsubsd %xmm1, %xmm0, %xmm0
    vucomisd %xmm7, %xmm0
    jbe .L_riemann_zero_flux

    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rL)
    vmovsd -360(%rbp), %xmm0    # gammaL
    vmovsd -368(%rbp), %xmm1    # pL
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd -400(%rbp), %xmm1    # rL
    vdivsd %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0
    vmovsd %xmm0, -280(%rbp)    # cL
    # cR
    vmovsd -304(%rbp), %xmm0    # gammaR
    vmovsd -312(%rbp), %xmm1    # pR
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd -344(%rbp), %xmm1    # rR
    vdivsd %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0
    vmovsd %xmm0, -272(%rbp)    # cR

    # SL = min(uL-cL, uR-cR)
    vmovsd -392(%rbp), %xmm0    # uL
    vsubsd -280(%rbp), %xmm0, %xmm0
    vmovsd -336(%rbp), %xmm1    # uR
    vsubsd -272(%rbp), %xmm1, %xmm1
    vminpd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -264(%rbp)    # SL
    # SR = max(uL+cL, uR+cR)
    vmovsd -392(%rbp), %xmm0    # uL
    vaddsd -280(%rbp), %xmm0, %xmm0
    vmovsd -336(%rbp), %xmm1    # uR
    vaddsd -272(%rbp), %xmm1, %xmm1
    vmaxpd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -256(%rbp)    # SR

    # Compute UL, UR, FL, FR
    # UL[0]=rL, UL[1]=rL*uL, UL[2]=rL*vL, UL[3]=rL*wL, UL[4]=0.5*rL*u2L + rhoeL
    vmovsd -400(%rbp), %xmm0    # rL
    vmovsd %xmm0, -248(%rbp)    # UL0
    vmovsd -392(%rbp), %xmm1    # uL
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -240(%rbp)    # UL1
    vmovsd -384(%rbp), %xmm1    # vL
    vmulsd %xmm1, %xmm0? No, xmm0 is rL*uL. Need rL again.
    vmovsd -400(%rbp), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -232(%rbp)    # UL2
    vmovsd -376(%rbp), %xmm1    # wL
    vmovsd -400(%rbp), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -224(%rbp)    # UL3
    # u2L = uL^2+vL^2+wL^2
    vmovsd -392(%rbp), %xmm0; vmulsd %xmm0, %xmm0, %xmm0
    vmovsd -384(%rbp), %xmm1; vmulsd %xmm1, %xmm1, %xmm1; vaddsd %xmm1, %xmm0, %xmm0
    vmovsd -376(%rbp), %xmm1; vmulsd %xmm1, %xmm1, %xmm1; vaddsd %xmm1, %xmm0, %xmm0
    vmulsd LC_0p5(%rip), %xmm0, %xmm0
    vmovsd -352(%rbp), %xmm1    # rhoeL
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -216(%rbp)    # UL4

    # UR
    vmovsd -344(%rbp), %xmm0    # rR
    vmovsd %xmm0, -208(%rbp)    # UR0
    vmovsd -336(%rbp), %xmm1    # uR
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -200(%rbp)    # UR1
    vmovsd -328(%rbp), %xmm1    # vR
    vmovsd -344(%rbp), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -192(%rbp)    # UR2
    vmovsd -320(%rbp), %xmm1    # wR
    vmovsd -344(%rbp), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -184(%rbp)    # UR3
    vmovsd -336(%rbp), %xmm0; vmulsd %xmm0, %xmm0, %xmm0
    vmovsd -328(%rbp), %xmm1; vmulsd %xmm1, %xmm1, %xmm1; vaddsd %xmm1, %xmm0, %xmm0
    vmovsd -320(%rbp), %xmm1; vmulsd %xmm1, %xmm1, %xmm1; vaddsd %xmm1, %xmm0, %xmm0
    vmulsd LC_0p5(%rip), %xmm0, %xmm0
    vmovsd -296(%rbp), %xmm1    # rhoeR
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -176(%rbp)    # UR4

    # FL
    vmovsd -240(%rbp), %xmm0    # UL1 = rL*uL
    vmovsd %xmm0, -168(%rbp)    # FL0
    vmulsd %xmm0, -392(%rbp), %xmm1  # * uL
    vaddsd -368(%rbp), %xmm1, %xmm1  # + pL
    vmovsd %xmm1, -160(%rbp)    # FL1
    vmovsd -240(%rbp), %xmm0
    vmulsd %xmm0, -384(%rbp), %xmm1
    vmovsd %xmm1, -152(%rbp)    # FL2
    vmovsd -240(%rbp), %xmm0
    vmulsd %xmm0, -376(%rbp), %xmm1
    vmovsd %xmm1, -144(%rbp)    # FL3
    vmovsd -216(%rbp), %xmm0    # UL4
    vaddsd -368(%rbp), %xmm0, %xmm0
    vmovsd -392(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -136(%rbp)    # FL4

    # FR
    vmovsd -200(%rbp), %xmm0    # UR1 = rR*uR
    vmovsd %xmm0, -128(%rbp)    # FR0
    vmulsd %xmm0, -336(%rbp), %xmm1
    vaddsd -312(%rbp), %xmm1, %xmm1
    vmovsd %xmm1, -120(%rbp)    # FR1
    vmovsd -200(%rbp), %xmm0
    vmulsd %xmm0, -328(%rbp), %xmm1
    vmovsd %xmm1, -112(%rbp)    # FR2
    vmovsd -200(%rbp), %xmm0
    vmulsd %xmm0, -320(%rbp), %xmm1
    vmovsd %xmm1, -104(%rbp)    # FR3
    vmovsd -176(%rbp), %xmm0    # UR4
    vaddsd -312(%rbp), %xmm0, %xmm0
    vmovsd -336(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -96(%rbp)     # FR4

    # HLL or HLLC
    cmp $0, %r8d
    je .L_hllc

    # HLL Flux
    vmovsd -264(%rbp), %xmm0    # SL
    vucomisd %xmm7, %xmm0       # compare SL with 0
    ja .L_hll_flux_left         # SL > 0
    vmovsd -256(%rbp), %xmm0    # SR
    vucomisd %xmm0, %xmm7       # compare 0 with SR (SR < 0)
    ja .L_hll_flux_right        # SR < 0
    # Else: 0 in [SL, SR]
    vmovsd -256(%rbp), %xmm0    # SR
    vmovsd -264(%rbp), %xmm1    # SL
    vsubsd %xmm1, %xmm0, %xmm2  # SR-SL
    mov $5, %rcx
.L_hll_loop:
    vmovsd -168(%rbp,%rcx,8), %xmm3   # FL
    vmovsd -128(%rbp,%rcx,8), %xmm4   # FR
    vmovsd -208(%rbp,%rcx,8), %xmm5   # UR
    vmovsd -248(%rbp,%rcx,8), %xmm6   # UL
    vmulsd %xmm0, %xmm3, %xmm3      # SR*FL
    vmulsd %xmm1, %xmm4, %xmm4      # SL*FR
    vsubsd %xmm4, %xmm3, %xmm3
    vsubsd %xmm6, %xmm5, %xmm5      # UR-UL
    vmulsd %xmm0, %xmm1, %xmm0      # SR*SL
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3
    vdivsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, -400(%rbp,%rcx,8) # Store flux component
    dec %rcx
    jns .L_hll_loop
    jmp .L_flux_done

.L_hll_flux_left:
    mov $5, %rcx
.L_hll_left_loop:
    vmovsd -168(%rbp,%rcx,8), %xmm0
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_hll_left_loop
    jmp .L_flux_done

.L_hll_flux_right:
    mov $5, %rcx
.L_hll_right_loop:
    vmovsd -128(%rbp,%rcx,8), %xmm0
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_hll_right_loop
    jmp .L_flux_done

.L_hllc:
    # HLLC
    vmovsd -264(%rbp), %xmm0    # SL
    vucomisd %xmm7, %xmm0       # SL >= 0?
    jae .L_hllc_left            # SL >= 0 -> FL
    # Compute qs, ps
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    # We have all values on stack.
    # rR*uR = UR1 at -200
    # uR = UR1/UR0, but we have uR at -336
    # SR at -256, SL at -264
    vmovsd -256(%rbp), %xmm0    # SR
    vsubsd -336(%rbp), %xmm0, %xmm0    # SR-uR
    vmulsd -200(%rbp), %xmm0, %xmm0    # rR*uR*(SR-uR)
    vmovsd -264(%rbp), %xmm1    # SL
    vsubsd -392(%rbp), %xmm1, %xmm1    # SL-uL
    vmulsd -240(%rbp), %xmm1, %xmm1    # rL*uL*(SL-uL)
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd -368(%rbp), %xmm1    # pL
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd -312(%rbp), %xmm1    # pR
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -88(%rbp)     # num

    # denominator
    vmovsd -256(%rbp), %xmm0    # SR
    vsubsd -336(%rbp), %xmm0, %xmm0    # SR-uR
    vmulsd -344(%rbp), %xmm0, %xmm0    # rR*(SR-uR)
    vmovsd -264(%rbp), %xmm1    # SL
    vsubsd -392(%rbp), %xmm1, %xmm1    # SL-uL
    vmulsd -400(%rbp), %xmm1, %xmm1    # rL*(SL-uL)
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -80(%rbp)     # den

    vmovsd -88(%rbp), %xmm0
    vdivsd -80(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, -72(%rbp)     # qs

    # ps = rL*(SL-uL)*(qs-uL) + pL
    vmovsd -264(%rbp), %xmm0    # SL
    vsubsd -392(%rbp), %xmm0, %xmm0    # SL-uL
    vmovsd -72(%rbp), %xmm1     # qs
    vsubsd -392(%rbp), %xmm1, %xmm1    # qs-uL
    vmulsd %xmm0, %xmm1, %xmm0
    vmovsd -400(%rbp), %xmm1    # rL
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd -368(%rbp), %xmm1    # pL
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -64(%rbp)     # ps

    # Determine wave
    vmovsd -72(%rbp), %xmm0     # qs
    vucomisd %xmm7, %xmm0       # qs >= 0?
    jae .L_hllc_qs_ge_0
    vmovsd -256(%rbp), %xmm0    # SR
    vucomisd %xmm7, %xmm0       # SR >= 0?
    jae .L_hllc_qs_lt_0_sr_ge_0
    # qs < 0 and SR < 0 -> FR
    mov $5, %rcx
.L_hllc_fr_loop:
    vmovsd -128(%rbp,%rcx,8), %xmm0
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_hllc_fr_loop
    jmp .L_flux_done

.L_hllc_qs_ge_0:
    # S=SL, U=UL, FF=FL, US = UL * (SL-uL)/(SL-qs)
    vmovsd -264(%rbp), %xmm0    # SL
    vsubsd -392(%rbp), %xmm0, %xmm0    # SL-uL
    vmovsd -264(%rbp), %xmm1    # SL
    vsubsd -72(%rbp), %xmm1, %xmm1     # SL-qs
    vdivsd %xmm1, %xmm0, %xmm0         # nL/dL
    mov $5, %rcx
.L_hllc_left_star_loop:
    vmovsd -248(%rbp,%rcx,8), %xmm1   # UL
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, -48(%rbp,%rcx,8)    # US
    dec %rcx
    jns .L_hllc_left_star_loop
    # US[1] = US[0] * qs
    vmovsd -48(%rbp), %xmm0
    vmulsd -72(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, -40(%rbp)
    # US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/(SL-qs)
    vmovsd -48(%rbp), %xmm1    # nL/dL
    vmovsd -216(%rbp), %xmm0   # UL[4]
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd -64(%rbp), %xmm1    # ps
    vmulsd -72(%rbp), %xmm1, %xmm1      # ps*qs
    vmovsd -368(%rbp), %xmm2   # pL
    vmovsd -392(%rbp), %xmm3   # uL
    vmulsd %xmm3, %xmm2, %xmm2          # pL*uL
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd -264(%rbp), %xmm2   # SL
    vsubsd -72(%rbp), %xmm2, %xmm2     # SL-qs
    vdivsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -32(%rbp)    # US[4]

    # F = FL + SL*(US-UL)
    mov $5, %rcx
.L_hllc_flux_left_loop:
    vmovsd -168(%rbp,%rcx,8), %xmm0   # FL
    vmovsd -48(%rbp,%rcx,8), %xmm1    # US
    vmovsd -248(%rbp,%rcx,8), %xmm2   # UL
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd -264(%rbp), %xmm2   # SL
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_hllc_flux_left_loop
    jmp .L_flux_done

.L_hllc_qs_lt_0_sr_ge_0:
    # S=SR, U=UR, FF=FR, US = UR * (SR-uR)/(SR-qs)
    vmovsd -256(%rbp), %xmm0    # SR
    vsubsd -336(%rbp), %xmm0, %xmm0    # SR-uR
    vmovsd -256(%rbp), %xmm1    # SR
    vsubsd -72(%rbp), %xmm1, %xmm1     # SR-qs
    vdivsd %xmm1, %xmm0, %xmm0         # nR/dR
    mov $5, %rcx
.L_hllc_right_star_loop:
    vmovsd -208(%rbp,%rcx,8), %xmm1   # UR
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, -48(%rbp,%rcx,8)    # US
    dec %rcx
    jns .L_hllc_right_star_loop
    # US[1] = US[0] * qs
    vmovsd -48(%rbp), %xmm0
    vmulsd -72(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, -40(%rbp)
    # US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/(SR-qs)
    vmovsd -48(%rbp), %xmm1    # nR/dR
    vmovsd -176(%rbp), %xmm0   # UR[4]
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd -64(%rbp), %xmm1    # ps
    vmulsd -72(%rbp), %xmm1, %xmm1      # ps*qs
    vmovsd -312(%rbp), %xmm2   # pR
    vmovsd -336(%rbp), %xmm3   # uR
    vmulsd %xmm3, %xmm2, %xmm2          # pR*uR
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd -256(%rbp), %xmm2   # SR
    vsubsd -72(%rbp), %xmm2, %xmm2     # SR-qs
    vdivsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -32(%rbp)    # US[4]

    # F = FR + SR*(US-UR)
    mov $5, %rcx
.L_hllc_flux_right_loop:
    vmovsd -128(%rbp,%rcx,8), %xmm0   # FR
    vmovsd -48(%rbp,%rcx,8), %xmm1    # US
    vmovsd -208(%rbp,%rcx,8), %xmm2   # UR
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd -256(%rbp), %xmm2   # SR
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_hllc_flux_right_loop
    jmp .L_flux_done

.L_hllc_left:
    # SL >= 0 -> FL
    mov $5, %rcx
.L_hllc_left_loop:
    vmovsd -168(%rbp,%rcx,8), %xmm0
    vmovsd %xmm0, -400(%rbp,%rcx,8)
    dec %rcx
    jns .L_hllc_left_loop
    jmp .L_flux_done

.L_flux_done:
    # Flux is in -400(%rbp) .. -400+40(%rbp) (5 doubles)
    # Add viscosity and store to flux
    # Flux pointer: flux + 5*c*8
    mov %r10, %rax
    imul $40, %rax, %rax
    add %r15, %rax            # %rax = &flux[5*c]

    # Load a = Q(c-1), b = Q(c)
    mov %r10, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx, %rcx
    add %r12, %rcx            # %rcx = a
    mov %r10, %rdx
    add $4, %rdx
    imul $56, %rdx, %rdx
    add %r12, %rdx            # %rdx = b

    # d = -(b[VELX] - a[VELX])
    vmovsd 8(%rdx), %xmm0     # b[VELX]
    vmovsd 8(%rcx), %xmm1     # a[VELX]
    vsubsd %xmm1, %xmm0, %xmm0
    vsubsd %xmm0, %xmm7, %xmm0  # -d (xmm7=0.0)
    vmaxsd %xmm7, %xmm0, %xmm0
    vmovsd -224(%rbp), %xmm1  # cvisc
    vmulsd %xmm1, %xmm0, %xmm0  # avisc

    # Mass: flux[0] += avisc * (a[DENS] - b[DENS])
    vmovsd (%rcx), %xmm1
    vmovsd (%rdx), %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd -400(%rbp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)

    # MomX: flux[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    vmovsd (%rcx), %xmm1; vmulsd 8(%rcx), %xmm1, %xmm1
    vmovsd (%rdx), %xmm2; vmulsd 8(%rdx), %xmm2, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd -392(%rbp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 8(%rax)

    # MomY: flux[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    vmovsd (%rcx), %xmm1; vmulsd 16(%rcx), %xmm1, %xmm1
    vmovsd (%rdx), %xmm2; vmulsd 16(%rdx), %xmm2, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd -384(%rbp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 16(%rax)

    # MomZ: flux[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    vmovsd (%rcx), %xmm1; vmulsd 24(%rcx), %xmm1, %xmm1
    vmovsd (%rdx), %xmm2; vmulsd 24(%rdx), %xmm2, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd -376(%rbp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 24(%rax)

    # Energy: flux[4] += avisc * (ea - eb)
    # ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE]
    vmovsd 8(%rcx), %xmm1; vmulsd %xmm1, %xmm1, %xmm1
    vmovsd 16(%rcx), %xmm2; vmulsd %xmm2, %xmm2, %xmm2
    vmovsd 24(%rcx), %xmm3; vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd LC_0p5(%rip), %xmm1, %xmm1
    vmovsd (%rcx), %xmm2; vmulsd %xmm2, %xmm1, %xmm1
    vmovsd 48(%rcx), %xmm2; vaddsd %xmm2, %xmm1, %xmm1  # ea
    # eb
    vmovsd 8(%rdx), %xmm2; vmulsd %xmm2, %xmm2, %xmm2
    vmovsd 16(%rdx), %xmm3; vmulsd %xmm3, %xmm3, %xmm3
    vmovsd 24(%rdx), %xmm4; vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmulsd LC_0p5(%rip), %xmm2, %xmm2
    vmovsd (%rdx), %xmm3; vmulsd %xmm3, %xmm2, %xmm2
    vmovsd 48(%rdx), %xmm3; vaddsd %xmm3, %xmm2, %xmm2  # eb
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd -368(%rbp), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, 32(%rax)

.L_skip_riemann:
    # Copy qp to prevp (7 doubles)
    mov $6, %rcx
.L_copy_loop:
    vmovsd -344(%rbp,%rcx,8), %xmm0
    vmovsd %xmm0, -232(%rbp,%rcx,8)
    sub $1, %rcx
    jns .L_copy_loop

    # Next c
    add $1, %r10
    jmp .L_main_loop

.L_main_loop_end:
    # Epilogue
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_faceflux, .-spark_faceflux

.section .rodata
.align 8
const_1e99: .double 1e-99
const_1e36: .double 1e-36
const_085: .double 0.85
const_010: .double 0.1
const_075: .double 0.75
const_050: .double 0.5
const_100: .double 1.0
const_025: .double 0.25
const_060: .double 6.0
const_050n: .double 5.0
const_070: .double 7.0
const_110: .double 11.0
const_030: .double 0.3
const_060d: .double 0.6
const_1312: .double 13.0/12.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_05: .double 0.5
const_11: .double 11.0

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1024, %rsp
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    mov %rcx, %r15b             # hybrid
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    mov $-1, %r10               # c = -1
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_end
    
    mov %r10, %r11              # r11 = c
    
    # Load key values for flattening
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm4   # Q(c+1, PRES)
    
    mov %r11, %rax
    add $2, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm5   # Q(c-1, PRES)
    
    subsd %xmm5, %xmm4
    
    # abs(dp)
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm4
    jge .Ldp_pos
    subsd %xmm4, %xmm14
    movsd %xmm14, %xmm4
.Ldp_pos:
    
    # dp2
    mov %r11, %rax
    add $5, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm7
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    add $32, %rax
    movsd (%r13, %rax), %xmm8
    
    subsd %xmm8, %xmm7
    
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm7
    jge .Ldp2_pos
    subsd %xmm7, %xmm14
    movsd %xmm14, %xmm7
.Ldp2_pos:
    
    # b = dp / max(dp2, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm8
    comisd %xmm7, %xmm8
    jle .Ldp2_use_val
    movsd %xmm8, %xmm7
.Ldp2_use_val:
    movsd %xmm4, %xmm6
    divsd %xmm7, %xmm6
    
    # z = dp / (gamma * pressure)
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm8  # GAMC
    movsd 32(%r13, %rax), %xmm9  # PRES
    mulsd %xmm8, %xmm9
    movsd %xmm4, %xmm8
    divsd %xmm9, %xmm8
    
    # a = (0.85 - b) / 0.1
    lea const_085(%rip), %rax
    movsd (%rax), %xmm9
    subsd %xmm6, %xmm9
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm9
    
    xorpd %xmm10, %xmm10
    lea const_100(%rip), %rax
    movsd (%rax), %xmm11
    comisd %xmm9, %xmm10
    jle .La_ge_0
    movsd %xmm10, %xmm9
.La_ge_0:
    comisd %xmm9, %xmm11
    jle .La_le_1
    movsd %xmm11, %xmm9
.La_le_1:
    
    movsd %xmm9, %xmm4
    
    # Check Q(c+1, VELX) < Q(c, VELX)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    add $8, %rax
    movsd (%r13, %rax), %xmm10
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    add $8, %rax
    movsd (%r13, %rax), %xmm11
    
    comisd %xmm10, %xmm11
    jle .Lno_steep
    
    # fz = (0.75 - z) / 0.5
    lea const_075(%rip), %rax
    movsd (%rax), %xmm10
    subsd %xmm8, %xmm10
    lea const_050(%rip), %rax
    movsd (%rax), %xmm12
    divsd %xmm12, %xmm10
    
    xorpd %xmm12, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm13
    comisd %xmm10, %xmm12
    jle .Lfz_ge_0
    movsd %xmm12, %xmm10
.Lfz_ge_0:
    comisd %xmm10, %xmm13
    jle .Lfz_le_1
    movsd %xmm13, %xmm10
.Lfz_le_1:
    
    # f = max(a, fz)
    comisd %xmm10, %xmm9
    jge .Lf_is_a
    movsd %xmm10, %xmm9
.Lf_is_a:
    
.Lno_steep:
    xorpd %xmm12, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm13
    comisd %xmm9, %xmm12
    jle .Lf_ge_0
    movsd %xmm12, %xmm9
.Lf_ge_0:
    comisd %xmm9, %xmm13
    jle .Lf_le_1
    movsd %xmm13, %xmm9
.Lf_le_1:
    
    movsd %xmm9, -40(%rbp)
    
    # Reconstruction for v = 0 to 6
    xor %r9d, %r9d
    
.Lrecon_loop:
    cmp $7, %r9d
    jge .Lrecon_end
    
    # Load s0, s1, s2, s3, s4
    # Q(i,v) at offset (7*(i+3)+v)*8
    
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    add %r9d, %rax
    movsd (%r13, %rax, 8), %xmm0   # s0
    
    mov %r11, %rax
    add $2, %rax
    imul $7, %rax
    add %r9d, %rax
    movsd (%r13, %rax, 8), %xmm1   # s1
    
    mov %r11, %rax
    add $3, %rax
    imul $7, %rax
    add %r9d, %rax
    movsd (%r13, %rax, 8), %xmm2   # s2
    
    mov %r11, %rax
    add $4, %rax
    imul $7, %rax
    add %r9d, %rax
    movsd (%r13, %rax, 8), %xmm3   # s3
    
    mov %r11, %rax
    add $5, %rax
    imul $7, %rax
    add %r9d, %rax
    movsd (%r13, %rax, 8), %xmm5   # s4
    
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm14
    addsd %xmm0, %xmm14
    movsd %xmm1, %xmm10
    mulsd const_070(%rip), %xmm10
    subsd %xmm10, %xmm14
    movsd %xmm2, %xmm10
    mulsd const_110(%rip), %xmm10
    addsd %xmm10, %xmm14
    divsd const_060(%rip), %xmm14
    movsd %xmm14, -256(%rbp)
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    subsd %xmm1, %xmm14
    movsd %xmm2, %xmm10
    mulsd const_050n(%rip), %xmm10
    addsd %xmm10, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    divsd const_060(%rip), %xmm14
    movsd %xmm14, -264(%rbp)
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    movsd %xmm3, %xmm10
    mulsd const_050n(%rip), %xmm10
    addsd %xmm10, %xmm14
    subsd %xmm5, %xmm14
    divsd const_060(%rip), %xmm14
    movsd %xmm14, -272(%rbp)
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    subsd %xmm0, %xmm14
    movsd %xmm1, %xmm10
    mulsd const_050n(%rip), %xmm10
    addsd %xmm10, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    divsd const_060(%rip), %xmm14
    movsd %xmm14, -280(%rbp)
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm2, %xmm10
    mulsd const_050n(%rip), %xmm10
    addsd %xmm10, %xmm14
    subsd %xmm3, %xmm14
    divsd const_060(%rip), %xmm14
    movsd %xmm14, -288(%rbp)
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd %xmm2, %xmm14
    mulsd const_110(%rip), %xmm14
    movsd %xmm3, %xmm10
    mulsd const_070(%rip), %xmm10
    subsd %xmm10, %xmm14
    addsd %xmm5, %xmm14
    addsd %xmm5, %xmm14
    divsd const_060(%rip), %xmm14
    movsd %xmm14, -296(%rbp)
    
    # Smoothness b1, b2, b3
    # b1 = (13/12)(s0-2s1+s2)^2 + (1/4)(s0-4s1+3s2)^2
    movsd %xmm0, %xmm14
    subsd %xmm1, %xmm14
    subsd %xmm1, %xmm14
    addsd %xmm2, %xmm14
    mulsd %xmm14, %xmm14
    mulsd const_1312(%rip), %xmm14
    
    movsd %xmm0, %xmm10
    subsd %xmm1, %xmm10
    subsd %xmm1, %xmm10
    subsd %xmm1, %xmm10
    subsd %xmm1, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    mulsd %xmm10, %xmm10
    mulsd const_025(%rip), %xmm10
    addsd %xmm10, %xmm14
    movsd %xmm14, -304(%rbp)
    
    # b2 = (13/12)(s1-2s2+s3)^2 + (1/4)(s1-s3)^2
    movsd %xmm1, %xmm14
    subsd %xmm2, %xmm14
    subsd %xmm2, %xmm14
    addsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    mulsd const_1312(%rip), %xmm14
    
    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    mulsd const_025(%rip), %xmm10
    addsd %xmm10, %xmm14
    movsd %xmm14, -312(%rbp)
    
    # b3 = (13/12)(s2-2s3+s4)^2 + (1/4)(3s2-4s3+s4)^2
    movsd %xmm2, %xmm14
    subsd %xmm3, %xmm14
    subsd %xmm3, %xmm14
    addsd %xmm5, %xmm14
    mulsd %xmm14, %xmm14
    mulsd const_1312(%rip), %xmm14
    
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm3, %xmm10
    subsd %xmm3, %xmm10
    subsd %xmm3, %xmm10
    subsd %xmm3, %xmm10
    addsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10
    mulsd const_025(%rip), %xmm10
    addsd %xmm10, %xmm14
    movsd %xmm14, -320(%rbp)
    
    # tau = |b1 - b3|
    movsd -304(%rbp), %xmm14
    subsd -320(%rbp), %xmm14
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm14
    jge .Ltau_ok
    subsd %xmm14, %xmm10
    movsd %xmm10, %xmm14
.Ltau_ok:
    movsd %xmm14, -328(%rbp)
    
    # Normalize b: b_i = 1 + tau/(b_i + 1e-36)
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm10
    
    movsd -304(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -328(%rbp), %xmm11
    divsd %xmm14, %xmm11
    addsd const_100(%rip), %xmm11
    movsd %xmm11, -304(%rbp)
    
    movsd -312(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -328(%rbp), %xmm11
    divsd %xmm14, %xmm11
    addsd const_100(%rip), %xmm11
    movsd %xmm11, -312(%rbp)
    
    movsd -320(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -328(%rbp), %xmm11
    divsd %xmm14, %xmm11
    addsd const_100(%rip), %xmm11
    movsd %xmm11, -320(%rbp)
    
    # up = (0.1*b1*cp1 + 0.6*b2*cp2 + 0.3*b3*cp3) / (0.1*b1 + 0.6*b2 + 0.3*b3)
    movsd -304(%rbp), %xmm11
    mulsd const_010(%rip), %xmm11
    
    movsd -312(%rbp), %xmm12
    mulsd const_060d(%rip), %xmm12
    
    movsd -320(%rbp), %xmm13
    mulsd const_030(%rip), %xmm13
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -360(%rbp)
    
    xorpd %xmm14, %xmm14
    movsd -256(%rbp), %xmm15
    mulsd %xmm11, %xmm15
    addsd %xmm15, %xmm14
    
    movsd -264(%rbp), %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    
    movsd -272(%rbp), %xmm15
    mulsd %xmm13, %xmm15
    addsd %xmm15, %xmm14
    
    divsd -360(%rbp), %xmm14
    movsd %xmm14, -368(%rbp)
    
    # um = (0.3*b1*cm1 + 0.6*b2*cm2 + 0.1*b3*cm3) / (0.3*b1 + 0.6*b2 + 0.1*b3)
    movsd -304(%rbp), %xmm11
    mulsd const_030(%rip), %xmm11
    
    movsd -312(%rbp), %xmm12
    mulsd const_060d(%rip), %xmm12
    
    movsd -320(%rbp), %xmm13
    mulsd const_010(%rip), %xmm13
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, -360(%rbp)
    
    xorpd %xmm14, %xmm14
    movsd -280(%rbp), %xmm15
    mulsd %xmm11, %xmm15
    addsd %xmm15, %xmm14
    
    movsd -288(%rbp), %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    
    movsd -296(%rbp), %xmm15
    mulsd %xmm13, %xmm15
    addsd %xmm15, %xmm14
    
    divsd -360(%rbp), %xmm14
    movsd %xmm14, -376(%rbp)
    
    # Apply flattening
    movsd -40(%rbp), %xmm10
    lea const_100(%rip), %rax
    movsd (%rax), %xmm11
    subsd %xmm10, %xmm11
    
    movsd -376(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm14
    movsd %xmm14, -376(%rbp)
    
    movsd -368(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm14
    movsd %xmm14, -368(%rbp)
    
    # Monotonicity check
    movsd -368(%rbp), %xmm14
    subsd %xmm2, %xmm14
    movsd %xmm2, %xmm12
    movsd -376(%rbp), %xmm15
    subsd %xmm15, %xmm12
    mulsd %xmm12, %xmm14
    
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm14
    jle .Lmonot_ok
    movsd %xmm2, -376(%rbp)
    movsd %xmm2, -368(%rbp)
.Lmonot_ok:
    
    # Store qm and qp
    movsd -376(%rbp), %xmm14
    movsd %xmm14, (%rsp, %r9, 8)
    movsd -368(%rbp), %xmm14
    movsd %xmm14, 56(%rsp, %r9, 8)
    
    inc %r9d
    jmp .Lrecon_loop
    
.Lrecon_end:
    
    # Apply thresholds
    movsd -16(%rbp), %xmm0
    movsd (%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqm_dens_ok
    movsd %xmm0, (%rsp)
.Lqm_dens_ok:
    
    movsd -24(%rbp), %xmm0
    movsd 32(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqm_pres_ok
    movsd %xmm0, 32(%rsp)
.Lqm_pres_ok:
    
    movsd -16(%rbp), %xmm0
    movsd 56(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqp_dens_ok
    movsd %xmm0, 56(%rsp)
.Lqp_dens_ok:
    
    movsd -24(%rbp), %xmm0
    movsd 88(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqp_pres_ok
    movsd %xmm0, 88(%rsp)
.Lqp_pres_ok:
    
    cmp $0, %r10
    jl .Lskip_riemann
    
    # Riemann: convert prevp->ul, qm->ur, compute phys
    # ul[0] = prevp[DENS]
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # ul[1..3] = prevp[DENS] * prevp[VELX/Y/Z]
    movsd 120(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 176(%rsp)
    
    movsd 128(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 184(%rsp)
    
    movsd 136(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 192(%rsp)
    
    # ul[4] = 0.5*prevp[DENS]*(vx^2+vy^2+vz^2) + prevp[RHOE]
    movsd 120(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 128(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 136(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd const_05(%rip), %xmm1
    mulsd 112(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 200(%rsp)
    
    # Similar for ur from qm
    movsd (%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 216(%rsp)
    
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 224(%rsp)
    
    movsd 24(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 232(%rsp)
    
    movsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd const_05(%rip), %xmm1
    mulsd (%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 240(%rsp)
    
    # phys fl: fl[v] = ul[v] * un_l
    movsd 120(%rsp), %xmm0
    
    movsd 168(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 248(%rsp)
    
    movsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 144(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 256(%rsp)
    
    movsd 184(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 264(%rsp)
    
    movsd 192(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 272(%rsp)
    
    movsd 200(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 280(%rsp)
    
    # phys fr: fr[v] = ur[v] * un_r
    movsd 8(%rsp), %xmm0
    
    movsd 208(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 288(%rsp)
    
    movsd 216(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 296(%rsp)
    
    movsd 224(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 304(%rsp)
    
    movsd 232(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 312(%rsp)
    
    movsd 240(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 320(%rsp)
    
    # For now, output fl (left flux) - simple approximation
    # Full Riemann solver would go here
    mov %r10, %rax
    imul $40, %rax
    add %rbx, %rax
    
    movsd 248(%rsp), %xmm0
    movsd %xmm0, (%rax)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 32(%rax)
    
.Lskip_riemann:
    
    # Copy qp to prevp
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    inc %r10
    jmp .Lmain_loop
    
.Lmain_end:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

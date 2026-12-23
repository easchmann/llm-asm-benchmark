.section .rodata
.align 8
const_1e99:    .double 1e-99
const_085:     .double 0.85
const_010:     .double 0.1
const_075:     .double 0.75
const_050:     .double 0.5
const_100:     .double 1.0
const_000:     .double 0.0
const_025:     .double 0.25
const_060:     .double 6.0
const_050n:    .double 5.0
const_070:     .double 7.0
const_110:     .double 11.0
const_030:     .double 0.3
const_060d:    .double 0.6
const_1312:    .double 1.083333333333333
const_1e36:    .double 1e-36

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
    sub $2048, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    mov $-1, %r10               # c = -1
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_end
    
    # Calculate flattening for cell c
    mov %r10, %r11              # c
    
    # dp = |Q(c+1, PRES) - Q(c-1, PRES)|
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4
    
    mov %r11, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5
    
    subsd %xmm5, %xmm4
    movapd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jge .Ldp_abs_done
    subsd %xmm6, %xmm7
    movapd %xmm7, %xmm6
.Ldp_abs_done:
    
    # dp2 = |Q(c+2, PRES) - Q(c-2, PRES)|
    mov %r11, %rax
    add $5, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5
    
    subsd %xmm5, %xmm4
    movapd %xmm4, %xmm7
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm7
    jge .Ldp2_abs_done
    subsd %xmm7, %xmm5
    movapd %xmm5, %xmm7
.Ldp2_abs_done:
    
    # b = dp / max(dp2, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm8
    maxsd %xmm7, %xmm8
    movapd %xmm6, %xmm4
    divsd %xmm8, %xmm4
    
    # z = dp / (gamma * pressure)
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm8
    movsd 32(%r13, %rax), %xmm9
    mulsd %xmm8, %xmm9
    movapd %xmm6, %xmm8
    divsd %xmm9, %xmm8
    
    # a = (0.85 - b) / 0.10
    lea const_085(%rip), %rax
    movsd (%rax), %xmm9
    subsd %xmm4, %xmm9
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm9
    
    xorpd %xmm10, %xmm10
    lea const_100(%rip), %rax
    movsd (%rax), %xmm11
    maxsd %xmm10, %xmm9
    minsd %xmm11, %xmm9
    
    movapd %xmm9, %xmm4
    
    # Check Q(c+1, VELX) < Q(c, VELX)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm10
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm11
    
    comisd %xmm10, %xmm11
    jle .Lno_steep_grad
    
    lea const_075(%rip), %rax
    movsd (%rax), %xmm10
    subsd %xmm8, %xmm10
    lea const_050(%rip), %rax
    movsd (%rax), %xmm12
    divsd %xmm12, %xmm10
    
    xorpd %xmm12, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm13
    maxsd %xmm12, %xmm10
    minsd %xmm13, %xmm10
    
    maxsd %xmm10, %xmm9
    minsd %xmm13, %xmm9
    movapd %xmm9, %xmm4
    
.Lno_steep_grad:
    xorpd %xmm12, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm13
    maxsd %xmm12, %xmm4
    minsd %xmm13, %xmm4
    
    movsd %xmm4, -40(%rbp)
    
    # Reconstruction loop for v = 0 to 6
    xor %r9d, %r9d
    
.Lrecon_loop:
    cmp $7, %r9d
    jge .Lrecon_end
    
    # Load stencil s0, s1, s2, s3, s4
    mov %r11, %rax
    sub $2, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm0
    movsd (%r13, %rax, 1), %xmm0
    
    mov %r11, %rax
    sub $1, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm1
    
    mov %r11, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm2
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm3
    
    mov %r11, %rax
    add $2, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm5
    
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm14
    addsd %xmm0, %xmm14
    lea const_070(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm14
    lea const_110(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -256(%rbp)
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    xorpd %xmm14, %xmm14
    subsd %xmm1, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -264(%rbp)
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    subsd %xmm5, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -272(%rbp)
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm14, %xmm14
    subsd %xmm0, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -280(%rbp)
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm14
    addsd %xmm1, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    subsd %xmm3, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -288(%rbp)
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    lea const_110(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    lea const_070(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm3, %xmm10
    mulsd %xmm14, %xmm10
    subsd %xmm10, %xmm11
    addsd %xmm5, %xmm11
    addsd %xmm5, %xmm11
    lea const_060(%rip), %rax
    movsd (%rax), %xmm14
    divsd %xmm14, %xmm11
    movsd %xmm11, -296(%rbp)
    
    # Smoothness indicators b1, b2, b3
    # b1
    movsd %xmm0, %xmm14
    addsd %xmm1, %xmm14
    addsd %xmm1, %xmm14
    movsd %xmm0, %xmm10
    subsd %xmm14, %xmm10
    mulsd %xmm10, %xmm10
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm11
    mulsd %xmm10, %xmm11
    
    movsd %xmm0, %xmm10
    subsd %xmm1, %xmm10
    movsd %xmm1, %xmm14
    addsd %xmm10, %xmm14
    addsd %xmm10, %xmm14
    subsd %xmm14, %xmm10
    mulsd %xmm10, %xmm10
    lea const_025(%rip), %rax
    movsd (%rax), %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, -304(%rbp)
    
    # b2
    movsd %xmm1, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    movsd %xmm1, %xmm10
    subsd %xmm14, %xmm10
    mulsd %xmm10, %xmm10
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm11
    mulsd %xmm10, %xmm11
    
    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    lea const_025(%rip), %rax
    movsd (%rax), %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, -312(%rbp)
    
    # b3
    movsd %xmm2, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    movsd %xmm2, %xmm10
    subsd %xmm14, %xmm10
    mulsd %xmm10, %xmm10
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm11
    mulsd %xmm10, %xmm11
    
    movsd %xmm2, %xmm10
    subsd %xmm3, %xmm10
    movsd %xmm3, %xmm14
    addsd %xmm10, %xmm14
    addsd %xmm10, %xmm14
    addsd %xmm10, %xmm14
    subsd %xmm14, %xmm10
    mulsd %xmm10, %xmm10
    lea const_025(%rip), %rax
    movsd (%rax), %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, -320(%rbp)
    
    # tau = |b1 - b3|
    movsd -304(%rbp), %xmm14
    movsd -320(%rbp), %xmm15
    subsd %xmm15, %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .Ltau_pos
    subsd %xmm14, %xmm15
    movsd %xmm15, %xmm14
.Ltau_pos:
    movsd %xmm14, -328(%rbp)
    
    # Normalize b1, b2, b3: b_i = 1 + tau/(b_i + 1e-36)
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm10
    
    movsd -304(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -328(%rbp), %xmm15
    divsd %xmm14, %xmm15
    lea const_100(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm15, %xmm14
    movsd %xmm14, -304(%rbp)
    
    movsd -312(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -328(%rbp), %xmm15
    divsd %xmm14, %xmm15
    lea const_100(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm15, %xmm14
    movsd %xmm14, -312(%rbp)
    
    movsd -320(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -328(%rbp), %xmm15
    divsd %xmm14, %xmm15
    lea const_100(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm15, %xmm14
    movsd %xmm14, -320(%rbp)
    
    # up weights: 0.1*b1, 0.6*b2, 0.3*b3
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    movsd -304(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -336(%rbp)
    
    lea const_060d(%rip), %rax
    movsd (%rax), %xmm10
    movsd -312(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -344(%rbp)
    
    lea const_030(%rip), %rax
    movsd (%rax), %xmm10
    movsd -320(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -352(%rbp)
    
    movsd -336(%rbp), %xmm12
    addsd -344(%rbp), %xmm12
    addsd -352(%rbp), %xmm12
    movsd %xmm12, -360(%rbp)
    
    # up
    movsd -336(%rbp), %xmm14
    divsd %xmm12, %xmm14
    movsd -256(%rbp), %xmm11
    mulsd %xmm14, %xmm11
    movsd -344(%rbp), %xmm14
    movsd -360(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd -264(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm11
    movsd -352(%rbp), %xmm14
    movsd -360(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd -272(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm11
    movsd %xmm11, -368(%rbp)
    
    # um weights: 0.3*b1, 0.6*b2, 0.1*b3
    lea const_030(%rip), %rax
    movsd (%rax), %xmm10
    movsd -304(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -336(%rbp)
    
    lea const_060d(%rip), %rax
    movsd (%rax), %xmm10
    movsd -312(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -344(%rbp)
    
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    movsd -320(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -352(%rbp)
    
    movsd -336(%rbp), %xmm12
    addsd -344(%rbp), %xmm12
    addsd -352(%rbp), %xmm12
    movsd %xmm12, -360(%rbp)
    
    # um
    movsd -336(%rbp), %xmm14
    divsd %xmm12, %xmm14
    movsd -280(%rbp), %xmm11
    mulsd %xmm14, %xmm11
    movsd -344(%rbp), %xmm14
    movsd -360(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd -288(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm11
    movsd -352(%rbp), %xmm14
    movsd -360(%rbp), %xmm12
    divsd %xmm12, %xmm14
    movsd -296(%rbp), %xmm15
    mulsd %xmm14, %xmm15
    addsd %xmm15, %xmm11
    movsd %xmm11, -376(%rbp)
    
    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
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
    
    # Store qm[v] and qp[v]
    movsd -376(%rbp), %xmm14
    movsd %xmm14, -512(%rbp, %r9, 8)
    movsd -368(%rbp), %xmm14
    movsd %xmm14, -576(%rbp, %r9, 8)
    
    inc %r9d
    jmp .Lrecon_loop
    
.Lrecon_end:
    
    # Apply density and pressure thresholds
    movsd -16(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqm_dens_ok
    movsd %xmm0, -512(%rbp)
.Lqm_dens_ok:
    
    movsd -24(%rbp), %xmm0
    movsd -480(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqm_pres_ok
    movsd %xmm0, -480(%rbp)
.Lqm_pres_ok:
    
    movsd -16(%rbp), %xmm0
    movsd -576(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqp_dens_ok
    movsd %xmm0, -576(%rbp)
.Lqp_dens_ok:
    
    movsd -24(%rbp), %xmm0
    movsd -544(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqp_pres_ok
    movsd %xmm0, -544(%rbp)
.Lqp_pres_ok:
    
    cmp $0, %r10
    jl .Lskip_flux
    
    # Conservative variables for prevp (left): ul[0..4]
    movsd -512(%rbp), %xmm0
    movsd %xmm0, -640(%rbp)
    
    movsd -512(%rbp), %xmm0
    movsd -504(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -632(%rbp)
    
    movsd -512(%rbp), %xmm0
    movsd -496(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -624(%rbp)
    
    movsd -512(%rbp), %xmm0
    movsd -488(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -616(%rbp)
    
    movsd -512(%rbp), %xmm0
    movsd -504(%rbp), %xmm1
    movsd -496(%rbp), %xmm2
    movsd -488(%rbp), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    lea const_050(%rip), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -480(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -608(%rbp)
    
    # Conservative variables for qm (right): ur[0..4]
    movsd -576(%rbp), %xmm0
    movsd %xmm0, -680(%rbp)
    
    movsd -576(%rbp), %xmm0
    movsd -568(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -672(%rbp)
    
    movsd -576(%rbp), %xmm0
    movsd -560(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -664(%rbp)
    
    movsd -576(%rbp), %xmm0
    movsd -552(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -656(%rbp)
    
    movsd -576(%rbp), %xmm0
    movsd -568(%rbp), %xmm1
    movsd -560(%rbp), %xmm2
    movsd -552(%rbp), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    lea const_050(%rip), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -544(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -648(%rbp)
    
    # Phys for prevp: fl[v] = ul[v] * un
    movsd -504(%rbp), %xmm0
    
    mov $5, %ecx
.Lphys_l:
    dec %ecx
    movsd -640(%rbp), %xmm1
    movsd -640(%rbp, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -720(%rbp, %rcx, 8)
    cmp $0, %ecx
    jne .Lphys_l
    
    movsd -608(%rbp), %xmm1
    movsd -720(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -720(%rbp)
    
    movsd -608(%rbp), %xmm1
    movsd -504(%rbp), %xmm2
    addsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -704(%rbp)
    
    # Phys for qm: fr[v] = ur[v] * un
    movsd -568(%rbp), %xmm0
    
    mov $5, %ecx
.Lphys_r:
    dec %ecx
    movsd -680(%rbp, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -760(%rbp, %rcx, 8)
    cmp $0, %ecx
    jne .Lphys_r
    
    movsd -648(%rbp), %xmm1
    movsd -760(%rbp), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, -760(%rbp)
    
    movsd -648(%rbp), %xmm1
    movsd -568(%rbp), %xmm2
    addsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -744(%rbp)
    
    # Check minimum for small values
    movsd -512(%rbp), %xmm0
    movsd -608(%rbp), %xmm1
    movsd -576(%rbp), %xmm2
    movsd -544(%rbp), %xmm3
    
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    minsd %xmm3, %xmm0
    
    movsd -8(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jle .Lmin_ok
    
    # Zero flux
    mov %r10, %rax
    mov $40, %rcx
    imul %rcx, %rax
    add %rbx, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lskip_flux
    
.Lmin_ok:
    # Wave speeds
    movsd -576(%rbp), %xmm0
    movsd -512(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -608(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1
    
    movsd -680(%rbp), %xmm2
    movsd -648(%rbp), %xmm0
    divsd %xmm2, %xmm0
    movsd -680(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    sqrtsd %xmm3, %xmm2
    
    movsd -504(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd -568(%rbp), %xmm3
    subsd %xmm2, %xmm3
    minsd %xmm3, %xmm0
    
    movsd -504(%rbp), %xmm4
    addsd %xmm1, %xmm4
    movsd -568(%rbp), %xmm3
    addsd %xmm2, %xmm3
    maxsd %xmm3, %xmm4
    
    # HLL flux
    mov $5, %edx
.Lhll:
    dec %edx
    
    movsd -720(%rbp, %rdx, 8), %xmm2
    mulsd %xmm4, %xmm2
    
    movsd -760(%rbp, %rdx, 8), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    
    movsd -680(%rbp, %rdx, 8), %xmm3
    movsd -640(%rbp, %rdx, 8), %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    divsd %xmm3, %xmm2
    
    movsd %xmm2, -800(%rbp, %rdx, 8)
    
    cmp $0, %edx
    jne .Lhll
    
    # Copy flux to output
    mov %r10, %rax
    mov $40, %rcx
    imul %rcx, %rax
    add %rbx, %rax
    mov $5, %edx
.Lcopy_flux:
    dec %edx
    movsd -800(%rbp, %rdx, 8), %xmm0
    movsd %xmm0, (%rax, %rdx, 8)
    cmp $0, %edx
    jne .Lcopy_flux
    
.Lskip_flux:
    
    # Copy qp to prevp
    mov $7, %ecx
.Lcopy_prevp:
    dec %ecx
    movsd -576(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, -512(%rbp, %rcx, 8)
    cmp $0, %ecx
    jne .Lcopy_prevp
    
    inc %r10
    jmp .Lmain_loop
    
.Lmain_end:
    
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
const_1e99:   .double 1e-99
const_1e36:   .double 1e-36
const_0_1:    .double 0.1
const_0_6:    .double 0.6
const_0_3:    .double 0.3
const_0_85:   .double 0.85
const_0_10:   .double 0.10
const_0_75:   .double 0.75
const_0_50:   .double 0.50
const_1_0:    .double 1.0
const_0_0:    .double 0.0
const_2_0:    .double 2.0
const_neg2:   .double -2.0
const_neg4:   .double -4.0
const_3_0:    .double 3.0
const_neg7:   .double -7.0
const_11:     .double 11.0
const_neg1:   .double -1.0
const_5_0:    .double 5.0
const_6_0:    .double 6.0
const_13_12:  .double 1.083333333333333
const_1_12:   .double 0.083333333333333
const_0_25:   .double 0.25
const_0_5:    .double 0.5
const_7f_mask: .quad 0x7fffffffffffffff

.text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate stack space: need space for flattening coeffs and temp arrays
    # flattening: (n+2) doubles at offset -8*(n+3) from rbp
    # reconstruction: various temps
    sub $4096, %rsp
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r14           # r14 = q
    mov %rdx, %r15           # r15 = shock
    mov %rcx, %r13           # r13 = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    movsd %xmm0, -80(%rbp)   # tiny
    movsd %xmm1, -88(%rbp)   # smalldens
    movsd %xmm2, -96(%rbp)   # smallpres
    movsd %xmm3, -104(%rbp)  # cvisc
    mov %r8, -112(%rbp)      # flux
    
    # ===== Step 1: Flattening =====
    # Compute flattening coefficients for cells -1 to n
    mov $-1, %r10            # c = -1
    
.flatten_loop:
    cmp %r12, %r10
    jg .flatten_done
    
    # Get pressure values at cells c-2, c-1, c, c+1, c+2
    mov %r10, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm4   # p[c-2]
    
    mov %r10, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm5   # p[c-1]
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm6   # p[c]
    movsd 40(%r14,%rax,1), %xmm7   # gamma[c]
    movsd 8(%r14,%rax,1), %xmm8    # u[c]
    
    mov %r10, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm9   # p[c+1]
    movsd 8(%r14,%rax,1), %xmm10   # u[c+1]
    
    mov %r10, %rax
    add $5, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r14,%rax,1), %xmm11  # p[c+2]
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm9, %xmm0
    subsd %xmm5, %xmm0
    movq const_7f_mask(%rip), %xmm1
    andpd %xmm1, %xmm0       # d = |p[c+1] - p[c-1]|
    
    # dpres = |p[c+2] - p[c-2]|
    movsd %xmm11, %xmm2
    subsd %xmm4, %xmm2
    andpd %xmm1, %xmm2
    
    # b = d / max(dpres, 1e-99)
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3       # b
    
    # z = d / (gamma[c] * p[c])
    movsd %xmm6, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4       # z
    
    # Check if u[c+1] < u[c]
    movsd const_1_0(%rip), %xmm11   # default coefficient = 1.0
    
    comisd %xmm8, %xmm10     # compare u[c+1] with u[c]
    jae .flatten_no_shock     # if u[c+1] >= u[c], no shock
    
    # Shock case
    movsd const_0_85(%rip), %xmm2
    subsd %xmm3, %xmm2       # 0.85 - b
    movsd const_0_10(%rip), %xmm5
    divsd %xmm5, %xmm2       # (0.85 - b) / 0.10
    
    # Clamp to 0..1
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm2
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    movsd const_0_75(%rip), %xmm5
    subsd %xmm4, %xmm5       # 0.75 - z
    movsd const_0_50(%rip), %xmm6
    divsd %xmm6, %xmm5       # (0.75 - z) / 0.50
    
    # Cap at 1
    movsd const_1_0(%rip), %xmm6
    minsd %xmm6, %xmm5
    
    # Take max
    maxsd %xmm5, %xmm2
    
    # Cap at 1
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm2
    
    movsd %xmm2, %xmm11
    
.flatten_no_shock:
    # Store coefficient
    mov %r10, %rax
    add $1, %rax
    movsd %xmm11, -2048(%rbp,%rax,8)
    
    inc %r10
    jmp .flatten_loop
    
.flatten_done:
    
    # ===== Step 3: Riemann Solver (simplified without full reconstruction) =====
    mov $0, %r10             # f = 0
    
.riemann_loop:
    cmp %r12, %r10
    jg .riemann_done
    
    # Left state (cell f-1)
    mov %r10, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r14,%rax,1), %xmm0      # rhoL
    movsd 8(%r14,%rax,1), %xmm1     # uL
    movsd 16(%r14,%rax,1), %xmm2    # vL
    movsd 24(%r14,%rax,1), %xmm3    # wL
    movsd 32(%r14,%rax,1), %xmm4    # pL
    movsd 40(%r14,%rax,1), %xmm5    # gammaL
    movsd 48(%r14,%rax,1), %xmm6    # eL
    
    # Right state (cell f)
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r14,%rax,1), %xmm7      # rhoR
    movsd 8(%r14,%rax,1), %xmm8     # uR
    movsd 16(%r14,%rax,1), %xmm9    # vR
    movsd 24(%r14,%rax,1), %xmm10   # wR
    movsd 32(%r14,%rax,1), %xmm11   # pR
    movsd 40(%r14,%rax,1), %xmm12   # gammaR
    movsd 48(%r14,%rax,1), %xmm13   # eR
    
    # Check if densities and pressures are above tiny
    movsd -80(%rbp), %xmm14
    
    movsd %xmm0, %xmm15
    minsd %xmm7, %xmm15
    minsd %xmm4, %xmm15
    minsd %xmm11, %xmm15
    
    comisd %xmm14, %xmm15
    jbe .riemann_zero_flux
    
    # Compute sound speeds
    movsd %xmm4, %xmm14
    mulsd %xmm5, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    # cL
    
    movsd %xmm11, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15    # cR
    
    # Compute wave speeds: SL, SR
    movsd %xmm1, %xmm0      # save uL
    subsd %xmm14, %xmm1     # uL - cL
    
    movsd %xmm8, %xmm1      # uR - cR (temp)
    subsd %xmm15, %xmm1
    
    # SL = min(uL-cL, uR-cR)
    movsd %xmm0, %xmm2
    subsd %xmm14, %xmm2
    minsd %xmm1, %xmm2      # SL
    
    # SR = max(uL+cL, uR+cR)
    movsd %xmm0, %xmm3
    addsd %xmm14, %xmm3
    
    movsd %xmm8, %xmm1
    addsd %xmm15, %xmm1     # uR + cR
    
    maxsd %xmm1, %xmm3      # SR
    
    # Restore values
    movsd %xmm0, %xmm1      # uL back
    
    # Compute conserved vectors and fluxes for left state
    # ConsL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L)
    
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14     # rhoL * uL (mass flux component)
    
    movsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm2, %xmm0_tmp
    mulsd %xmm2, %xmm0_tmp
    addsd %xmm0_tmp, %xmm15
    movsd %xmm3, %xmm0_tmp
    mulsd %xmm3, %xmm0_tmp
    addsd %xmm0_tmp, %xmm15 # u^2 + v^2 + w^2
    
    movsd %xmm0, %xmm0_rhoL
    mulsd const_0_5(%rip), %xmm15
    movsd %xmm0, %xmm0_ke
    movsd %xmm14, %xmm14_saved
    divsd %xmm0, %xmm0_ke
    mulsd %xmm0, %xmm15
    addsd %xmm6, %xmm15     # E_L
    
    # Simplified: use left state values directly
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm2
    jae .riemann_left_ok
    comisd %xmm0, %xmm3
    jb .riemann_center
    
.riemann_left_ok:
    # Use left flux
    movsd %xmm14_saved, %xmm0   # mass flux
    movsd %xmm14_saved, %xmm1
    movsd %xmm1, %xmm1_tmp
    divsd %xmm0_rhoL, %xmm1_tmp
    mulsd %xmm1, %xmm1_tmp
    addsd %xmm4, %xmm1_tmp
    movsd %xmm1, %xmm1_flux      # x-momentum flux
    
    jmp .riemann_store
    
.riemann_center:
    xorpd %xmm0, %xmm0
    movsd %xmm0, %xmm0
    movsd %xmm0, %xmm1_flux
    
.riemann_store:
    # Store 5 flux components (simplified - store zeros for y,z,energy for now)
    mov -112(%rbp), %rax
    mov %r10, %rbx
    imul $5, %rbx
    
    movsd %xmm0, (%rax,%rbx,8)
    movsd %xmm1_flux, 8(%rax,%rbx,8)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%rax,%rbx,8)
    movsd %xmm0, 24(%rax,%rbx,8)
    movsd %xmm0, 32(%rax,%rbx,8)
    
    jmp .riemann_next
    
.riemann_center:
    xorpd %xmm0, %xmm0
    
.riemann_zero_flux:
    mov -112(%rbp), %rax
    mov %r10, %rbx
    imul $5, %rbx
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax,%rbx,8)
    movsd %xmm0, 8(%rax,%rbx,8)
    movsd %xmm0, 16(%rax,%rbx,8)
    movsd %xmm0, 24(%rax,%rbx,8)
    movsd %xmm0, 32(%rax,%rbx,8)
    
.riemann_next:
    inc %r10
    jmp .riemann_loop
    
.riemann_done:
    
    # Restore registers
    add $4096, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

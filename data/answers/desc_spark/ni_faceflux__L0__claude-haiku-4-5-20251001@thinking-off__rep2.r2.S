.data
.align 8
const_1e99: .double 1e-99
const_1e36: .double 1e-36
const_0_5: .double 0.5
const_0_85: .double 0.85
const_0_10: .double 0.10
const_0_75: .double 0.75
const_0_50: .double 0.50
const_1_0: .double 1.0
const_0_0: .double 0.0
const_2_0: .double 2.0
const_3_0: .double 3.0
const_4_0: .double 4.0
const_5_0: .double 5.0
const_6_0: .double 6.0
const_7_0: .double 7.0
const_11_0: .double 11.0
const_13_12: .double 1.0833333333333
const_0_25: .double 0.25
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    and $-16, %rsp
    sub $512, %rsp
    
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # shock
    mov %rcx, %r15        # hybrid
    movsd %xmm0, -8(%rbp) # tiny
    movsd %xmm1, -16(%rbp)# smalldens
    movsd %xmm2, -24(%rbp)# smallpres
    movsd %xmm3, -32(%rbp)# cvisc
    mov %r8, %rbx         # flux
    
    mov $-1, %r8          # c = -1
    lea -56(%rsp), %r9    # prevp location

.loop_main:
    cmp %r12, %r8
    jg .end_main
    
    # flattening(q, c)
    mov %r13, %rdi
    mov %r8, %rsi
    call .flattening
    movsd %xmm0, -40(%rbp)
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov %r13, %rdi
    mov %r8, %rsi
    movsd -40(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    lea 64(%rsp), %rcx
    lea 128(%rsp), %rdx
    call .reconstruct
    
    cmp $0, %r8
    jl .skip_riemann
    
    # riemann(prevp, qm, hybrid && shock_info, tiny, flux)
    mov %r9, %rdi
    lea 64(%rsp), %rsi
    
    xor %edx, %edx
    cmp $1, %r15
    jne .no_hybrid_chk
    mov %r8, %rax
    cmp $-1, %rax
    jl .no_hybrid_chk
    cmp $-1, %rax
    jge .chk_shock_left
.chk_shock_left:
    mov (%r14, %rax, 8), %rax
    or %r14, %rax
    and %r14, %rax
    shr $1, %rax
    or %rax, %rdx
.no_hybrid_chk:
    movsd -8(%rbp), %xmm0
    mov %rbx, %rcx
    mov %r8, %rax
    imul $5, %rax
    imul $8, %rax
    add %rcx, %rax
    mov %rax, %r10
    call .riemann
    
    # cvisc part
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_cvisc
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %r13, %rax
    mov %rax, %r10
    
    mov %r8, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %r13, %rax
    mov %rax, %r11
    
    movsd 8(%r10), %xmm1
    movsd 8(%r11), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd -32(%rbp), %xmm1
    
    mov %r10, %rdi
    lea 192(%rsp), %rsi
    call .cons
    
    mov %r11, %rdi
    lea 232(%rsp), %rsi
    call .cons
    
    xor %ecx, %ecx
.visc_loop:
    cmp $5, %ecx
    jge .skip_cvisc
    
    mov %r8, %rax
    imul $5, %rax
    add %rcx, %rax
    imul $8, %rax
    add %rbx, %rax
    
    movsd 192(%rsp, %rcx, 8), %xmm2
    movsd 232(%rsp, %rcx, 8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax)
    
    inc %ecx
    jmp .visc_loop

.skip_cvisc:
.skip_riemann:
    
    # Copy qp to prevp
    xor %ecx, %ecx
.copy_loop:
    cmp $7, %ecx
    jge .copy_done
    
    movsd 128(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r9, %rcx, 8)
    
    inc %ecx
    jmp .copy_loop

.copy_done:
    inc %r8
    jmp .loop_main

.end_main:
    mov %rbp, %rsp
    pop %rbp
    ret

.flattening:
    push %rbp
    sub $96, %rsp
    mov %rsp, %rbp
    
    mov %rsi, %rax
    add $4, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm2
    
    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm3
    
    subsd %xmm3, %xmm2
    movsd %xmm2, (%rbp)
    
    mov %rsi, %rax
    add $5, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm3
    
    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 32(%rax), %xmm4
    
    subsd %xmm4, %xmm3
    movsd %xmm3, 8(%rbp)
    
    # abs
    movsd (%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm2, %xmm3
    jbe .abs1_ok
    negsd %xmm2
.abs1_ok:
    movsd %xmm2, (%rbp)
    
    movsd 8(%rbp), %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm2, %xmm3
    jbe .abs2_ok
    negsd %xmm2
.abs2_ok:
    movsd %xmm2, 8(%rbp)
    
    movsd 8(%rbp), %xmm2
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd (%rbp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 16(%rbp)
    
    mov %rsi, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 40(%rax), %xmm2
    movsd 32(%rax), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rbp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 24(%rbp)
    
    movsd const_0_85(%rip), %xmm2
    subsd 16(%rbp), %xmm2
    movsd const_0_10(%rip), %xmm3
    divsd %xmm3, %xmm2
    movsd const_1_0(%rip), %xmm3
    movsd const_0_0(%rip), %xmm4
    minsd %xmm3, %xmm2
    maxsd %xmm4, %xmm2
    movsd %xmm2, 32(%rbp)
    
    movsd const_1_0(%rip), %xmm5
    
    mov %rsi, %rax
    add $4, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm2
    
    mov %rsi, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd 8(%rax), %xmm3
    
    comisd %xmm3, %xmm2
    jae .no_f_upd
    
    movsd const_0_75(%rip), %xmm2
    subsd 24(%rbp), %xmm2
    movsd const_0_50(%rip), %xmm3
    divsd %xmm3, %xmm2
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm2
    
    movsd 32(%rbp), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, %xmm5

.no_f_upd:
    movsd const_1_0(%rip), %xmm2
    minsd %xmm2, %xmm5
    movsd %xmm5, %xmm0
    
    add $96, %rsp
    pop %rbp
    ret

.reconstruct:
    push %rbp
    sub $368, %rsp
    mov %rsp, %rbp
    
    movsd %xmm0, (%rbp)
    movsd %xmm1, 8(%rbp)
    movsd %xmm2, 16(%rbp)
    
    xor %r8d, %r8d
.rec_v_loop:
    cmp $7, %r8d
    jge .rec_v_done
    
    mov %rsi, %rax
    sub $2, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm3
    
    mov %rsi, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm4
    
    mov %rsi, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm5
    
    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm6
    
    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm7
    
    # cp1
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd const_7_0(%rip), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd const_11_0(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%rbp, %r8, 8)
    
    # cp2
    movsd const_5_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_2_0(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm4, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 80(%rbp, %r8, 8)
    
    # cp3
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_5_0(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm7, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 136(%rbp, %r8, 8)
    
    # cm1
    movsd const_5_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_2_0(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm3, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 192(%rbp, %r8, 8)
    
    # cm2
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_5_0(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm6, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 248(%rbp, %r8, 8)
    
    # cm3
    movsd const_11_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_7_0(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd const_2_0(%rip), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 304(%rbp, %r8, 8)
    
    # b1, b2, b3
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    subsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_13_12(%rip), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd %xmm3, %xmm1
    movsd const_4_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm1
    movsd const_3_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_0_25(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, 24(%rbp)
    
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    subsd %xmm4, %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_13_12(%rip), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd %xmm4, %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_0_25(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, 32(%rbp)
    
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm6, %xmm0
    subsd %xmm5, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_13_12(%rip), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd const_3_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_4_0(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm7, %xmm0
    mulsd %xmm0, %xmm0
    movsd const_0_25(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, 40(%rbp)
    
    # tau
    movsd 24(%rbp), %xmm0
    subsd 40(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jbe .tau_ok
    negsd %xmm0
.tau_ok:
    movsd %xmm0, 48(%rbp)
    
    # w1, w2, w3 for up
    movsd const_1e36(%rip), %xmm0
    movsd 48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd const_0_1(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 56(%rbp)
    
    movsd const_1e36(%rip), %xmm0
    movsd 48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd const_0_6(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 64(%rbp)
    
    movsd const_1e36(%rip), %xmm0
    movsd 48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd const_0_3(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 72(%rbp)
    
    movsd 56(%rbp), %xmm0
    addsd 64(%rbp), %xmm0
    addsd 72(%rbp), %xmm0
    
    movsd 56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd 24(%rbp, %r8, 8), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 64(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd 80(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 72(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd 136(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 168(%rbp)
    
    # um with w1=0.3, w2=0.6, w3=0.1
    movsd const_1e36(%rip), %xmm0
    movsd 48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd const_0_3(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 56(%rbp)
    
    movsd const_1e36(%rip), %xmm0
    movsd 48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd const_0_6(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 64(%rbp)
    
    movsd const_1e36(%rip), %xmm0
    movsd 48(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd const_0_1(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 72(%rbp)
    
    movsd 56(%rbp), %xmm0
    addsd 64(%rbp), %xmm0
    addsd 72(%rbp), %xmm0
    
    movsd 56(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd 192(%rbp, %r8, 8), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 64(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd 248(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 72(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd 304(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 176(%rbp)
    
    # Apply flattening
    movsd (%rbp), %xmm0
    movsd const_1_0(%rip), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    
    movsd 176(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm5, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, 176(%rbp)
    
    movsd 168(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm5, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, 168(%rbp)
    
    # Monotonicity
    movsd 168(%rbp), %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm5, %xmm1
    subsd 176(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .mono_ok
    
    movsd %xmm5, 168(%rbp)
    movsd %xmm5, 176(%rbp)

.mono_ok:
    movsd 176(%rbp), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    movsd 168(%rbp), %xmm0
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8d
    jmp .rec_v_loop

.rec_v_done:
    # Enforce minimums
    movsd (%rcx), %xmm0
    comisd 8(%rbp), %xmm0
    jae .qm_dens_ok
    movsd 8(%rbp), %xmm0
    movsd %xmm0, (%rcx)
.qm_dens_ok:
    
    movsd 32(%rcx), %xmm0
    comisd 16(%rbp), %xmm0
    jae .qm_pres_ok
    movsd 16(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
.qm_pres_ok:
    
    movsd (%rdx), %xmm0
    comisd 8(%rbp), %xmm0
    jae .qp_dens_ok
    movsd 8(%rbp), %xmm0
    movsd %xmm0, (%rdx)
.qp_dens_ok:
    
    movsd 32(%rdx), %xmm0
    comisd 16(%rbp), %xmm0
    jae .qp_pres_ok
    movsd 16(%rbp), %xmm0
    movsd %xmm0, 32(%rdx)
.qp_pres_ok:
    
    add $368, %rsp
    pop %rbp
    ret

.cons:
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd const_0_5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rsi)
    
    ret

.phys:
    movsd 8(%rdi), %xmm0
    
    xor %edx, %edx
.phys_loop:
    cmp $5, %edx
    jge .phys_done
    
    movsd (%rsi, %rdx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %rdx, 8)
    
    inc %edx
    jmp .phys_loop

.phys_done:
    movsd 32(%rdi), %xmm0
    movsd 8(%rcx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rcx)
    
    movsd 32(%rsi), %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    mulsd 8(%rdi), %xmm0
    movsd %xmm0, 32(%rcx)
    
    ret

.star:
    movsd 8(%rdi), %xmm5
    subsd %xmm5, %xmm0
    subsd %xmm1, %xmm2
    
    movsd (%rdi), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, (%rcx)
    
    movsd 16(%rsi), %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm3, 16(%rcx)
    
    movsd 24(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    movsd %xmm3, 24(%rcx)
    
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, 8(%rcx)
    
    movsd 32(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    movsd 32(%rdi), %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm3
    addsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 32(%rcx)
    
    ret

.riemann:
    push %rbp
    sub $280, %rsp
    mov %rsp, %rbp
    
    movsd %xmm0, (%rbp)
    mov %edx, 8(%rbp)
    mov %rcx, %r8
    
    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    minsd %xmm2, %xmm1
    movsd 32(%rdi), %xmm2
    minsd %xmm2, %xmm1
    movsd 32(%rsi), %xmm2
    minsd %xmm2, %xmm1
    
    comisd (%rbp), %xmm1
    jae .riemann_compute
    
    xorpd %xmm0, %xmm0
    xor %edx, %edx
.riemann_zero:
    cmp $5, %edx
    jge .riemann_end
    movsd %xmm0, (%r8, %rdx, 8)
    inc %edx
    jmp .riemann_zero

.riemann_compute:
    movsd 40(%rdi), %xmm0
    movsd 32(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 16(%rbp)
    
    movsd 40(%rsi), %xmm0
    movsd 32(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 24(%rbp)
    
    movsd 8(%rdi), %xmm0
    subsd 16(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    subsd 24(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 32(%rbp)
    
    movsd 8(%rdi), %xmm0
    addsd 16(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    addsd 24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%rbp)
    
    mov %rdi, %rsi
    lea 48(%rbp), %rcx
    call .cons
    
    mov %rdi, %rsi
    call .phys
    mov %rcx, 56(%rbp)
    lea 48(%rbp), %r9
    mov %r9, 64(%rbp)
    
    mov %rsi, %rdi
    lea 80(%rbp), %rcx
    call .cons
    mov %rcx, 72(%rbp)
    mov %rcx, 80(%rbp)
    
    mov %rsi, %rdi
    call .phys
    mov %rcx, 88(%rbp)
    lea 80(%rbp), %r9
    mov %r9, 96(%rbp)
    
    cmp $1, 8(%rbp)
    je .hll_solver
    
    movsd 32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hllc_sl_nope
    
    xor %edx, %edx
.hllc_left_copy:
    cmp $5, %edx
    jge .riemann_end
    lea 56(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    inc %edx
    jmp .hllc_left_copy

.hllc_sl_nope:
    movsd 40(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jb .hllc_sr_nope
    
    xor %edx, %edx
.hllc_right_copy:
    cmp $5, %edx
    jge .riemann_end
    lea 88(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    inc %edx
    jmp .hllc_right_copy

.hllc_sr_nope:
    movsd 32(%rbp), %xmm0
    movsd (%rdi), %xmm1
    movsd 8(%rdi), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, 104(%rbp)
    
    movsd 40(%rbp), %xmm0
    movsd (%rsi), %xmm1
    movsd 8(%rsi), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, 112(%rbp)
    
    movsd 112(%rbp), %xmm0
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd 104(%rbp), %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd 112(%rbp), %xmm1
    subsd 104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 120(%rbp)
    
    movsd 104(%rbp), %xmm0
    movsd 120(%rbp), %xmm1
    movsd 8(%rdi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 128(%rbp)
    
    xorpd %xmm0, %xmm0
    comisd 120(%rbp), %xmm0
    jb .contact_neg
    
    mov %rdi, %rsi
    lea 48(%rbp), %rdi
    movsd 32(%rbp), %xmm0
    movsd 120(%rbp), %xmm1
    movsd 128(%rbp), %xmm2
    lea 136(%rbp), %rcx
    call .star
    
    xor %edx, %edx
.hllc_star_l:
    cmp $5, %edx
    jge .riemann_end
    
    lea 56(%rbp), %rax
    lea 136(%rbp), %r9
    
    movsd (%rax, %rdx, 8), %xmm0
    movsd (%r9, %rdx, 8), %xmm1
    lea 48(%rbp), %r10
    movsd (%r10, %rdx, 8), %xmm2
    subsd %xmm2, %xmm1
    movsd 32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    
    inc %edx
    jmp .hllc_star_l

.contact_neg:
    mov %rsi, %rax
    mov %rax, %rsi
    lea 80(%rbp), %rdi
    movsd 40(%rbp), %xmm0
    movsd 120(%rbp), %xmm1
    movsd 128(%rbp), %xmm2
    lea 136(%rbp), %rcx
    call .star
    
    xor %edx, %edx
.hllc_star_r:
    cmp $5, %edx
    jge .riemann_end
    
    lea 88(%rbp), %rax
    lea 136(%rbp), %r9
    
    movsd (%rax, %rdx, 8), %xmm0
    movsd (%r9, %rdx, 8), %xmm1
    lea 80(%rbp), %r10
    movsd (%r10, %rdx, 8), %xmm2
    subsd %xmm2, %xmm1
    movsd 40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    
    inc %edx
    jmp .hllc_star_r

.hll_solver:
    movsd 32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hll_sl_nope
    
    xor %edx, %edx
.hll_left_copy:
    cmp $5, %edx
    jge .riemann_end
    lea 56(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    inc %edx
    jmp .hll_left_copy

.hll_sl_nope:
    movsd 40(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jb .hll_sr_nope
    
    xor %edx, %edx
.hll_right_copy:
    cmp $5, %edx
    jge .riemann_end
    lea 88(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    inc %edx
    jmp .hll_right_copy

.hll_sr_nope:
    movsd 40(%rbp), %xmm0
    subsd 32(%rbp), %xmm0
    movsd %xmm0, 144(%rbp)
    
    xor %edx, %edx
.hll_mid:
    cmp $5, %edx
    jge .riemann_end
    
    lea 56(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm0
    movsd 40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    lea 88(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm1
    movsd 32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd 40(%rbp), %xmm1
    movsd 32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    lea 80(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm2
    lea 48(%rbp), %rax
    movsd (%rax, %rdx, 8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    divsd 144(%rbp), %xmm0
    movsd %xmm0, (%r8, %rdx, 8)
    
    inc %edx
    jmp .hll_mid

.riemann_end:
    add $280, %rsp
    pop %rbp
    ret

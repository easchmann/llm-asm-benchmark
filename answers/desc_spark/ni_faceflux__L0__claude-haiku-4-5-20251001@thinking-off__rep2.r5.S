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
const_13_12: .double 13.0833333333333
const_0_25: .double 0.25
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
sign_mask: .quad 0x8000000000000000

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    and $-16, %rsp
    sub $640, %rsp
    
    mov %rdi, -8(%rbp)        # n
    mov %rsi, -16(%rbp)       # q
    mov %rdx, -24(%rbp)       # shock
    mov %rcx, -32(%rbp)       # hybrid
    movsd %xmm0, -40(%rbp)    # tiny
    movsd %xmm1, -48(%rbp)    # smalldens
    movsd %xmm2, -56(%rbp)    # smallpres
    movsd %xmm3, -64(%rbp)    # cvisc
    mov %r8, -72(%rbp)        # flux
    
    mov $-1, %r8              # c = -1

.loop_main:
    cmp -8(%rbp), %r8
    jg .end_main
    
    # flattening(q, c)
    mov -16(%rbp), %rdi
    mov %r8, %rsi
    call .flattening
    movsd %xmm0, -544(%rbp)   # f
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    mov -16(%rbp), %rdi
    mov %r8, %rsi
    movsd -544(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    lea -280(%rbp), %rcx      # qm
    lea -392(%rbp), %rdx      # qp
    call .reconstruct
    
    cmp $0, %r8
    jl .skip_riemann
    
    # riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, flux + 5*c)
    lea -168(%rbp), %rdi      # prevp
    lea -280(%rbp), %rsi      # qm
    
    xor %edx, %edx
    cmp $1, -32(%rbp)
    jne .no_hybrid_check
    
    mov -24(%rbp), %rax
    mov %r8, %r9
    add $1, %r9               # c + 1
    mov (%rax, %r8, 8), %rcx
    mov (%rax, %r9, 8), %r9
    or %r9, %rcx
    and $1, %rcx
    mov %rcx, %edx

.no_hybrid_check:
    movsd -40(%rbp), %xmm0
    mov -72(%rbp), %r9
    mov %r8, %rax
    imul $40, %rax            # 5 * 8
    add %r9, %rax             # flux + 5*c
    mov %rax, %rcx
    call .riemann
    
    # cvisc part
    movsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_cvisc
    
    # Get cell c-1 and cell c
    mov -16(%rbp), %r9
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax            # 7 * 8
    add %r9, %rax
    
    mov %r8, %r10
    add $3, %r10
    imul $56, %r10
    add %r9, %r10
    
    movsd 8(%rax), %xmm1
    movsd 8(%r10), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd -64(%rbp), %xmm1    # nu
    
    mov %rax, %rdi
    lea -400(%rbp), %rsi
    call .cons
    
    mov %r10, %rdi
    lea -448(%rbp), %rsi
    call .cons
    
    xor %ecx, %ecx
.visc_loop:
    cmp $5, %ecx
    jge .skip_cvisc
    
    mov -72(%rbp), %r9
    mov %r8, %rax
    imul $40, %rax
    add %r9, %rax
    
    movsd -400(%rbp, %rcx, 8), %xmm2
    movsd -448(%rbp, %rcx, 8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rax, %rcx, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax, %rcx, 8)
    
    inc %ecx
    jmp .visc_loop

.skip_cvisc:
.skip_riemann:
    
    # Copy qp to prevp
    xor %ecx, %ecx
.copy_loop:
    cmp $7, %ecx
    jge .copy_done
    
    movsd -392(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, -168(%rbp, %rcx, 8)
    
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
    mov %rsp, %rbp
    sub $96, %rsp
    
    mov %rsi, %r8
    mov %rdi, %r9
    
    # Q(i+1, PRES) - Q(i-1, PRES)
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 32(%rax), %xmm2
    
    mov %r8, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 32(%rax), %xmm3
    
    subsd %xmm3, %xmm2
    movsd %xmm2, (%rsp)
    
    # Q(i+2, PRES) - Q(i-2, PRES)
    mov %r8, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 32(%rax), %xmm2
    
    mov %r8, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 32(%rax), %xmm3
    
    subsd %xmm3, %xmm2
    movsd %xmm2, 8(%rsp)
    
    # abs(dp)
    movsd (%rsp), %xmm2
    movsd sign_mask(%rip), %xmm3
    andpd %xmm3, %xmm2
    movsd %xmm2, (%rsp)
    
    # abs(dp2)
    movsd 8(%rsp), %xmm2
    movsd sign_mask(%rip), %xmm3
    andpd %xmm3, %xmm2
    movsd %xmm2, 8(%rsp)
    
    # b = dp / max(dp2, 1e-99)
    movsd 8(%rsp), %xmm2
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd (%rsp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 16(%rsp)
    
    # z = dp / (gamma * P)
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 40(%rax), %xmm2
    movsd 32(%rax), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rsp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 24(%rsp)
    
    # a = (0.85 - b) / 0.10
    movsd const_0_85(%rip), %xmm2
    subsd 16(%rsp), %xmm2
    movsd const_0_10(%rip), %xmm3
    divsd %xmm3, %xmm2
    movsd const_1_0(%rip), %xmm3
    movsd const_0_0(%rip), %xmm4
    minsd %xmm3, %xmm2
    maxsd %xmm4, %xmm2
    movsd %xmm2, 32(%rsp)
    
    movsd const_1_0(%rip), %xmm5
    
    # Check if Q(i+1, VELX) < Q(i, VELX)
    mov %r8, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 8(%rax), %xmm2
    
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    add %r9, %rax
    movsd 8(%rax), %xmm3
    
    comisd %xmm3, %xmm2
    jae .no_f_upd
    
    # fz = (0.75 - z) / 0.50
    movsd const_0_75(%rip), %xmm2
    subsd 24(%rsp), %xmm2
    movsd const_0_50(%rip), %xmm3
    divsd %xmm3, %xmm2
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm2
    
    # f = max(a, fz)
    movsd 32(%rsp), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, %xmm5

.no_f_upd:
    movsd const_1_0(%rip), %xmm2
    minsd %xmm2, %xmm5
    movsd %xmm5, %xmm0
    
    mov %rbp, %rsp
    pop %rbp
    ret

.reconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $400, %rsp
    
    movsd %xmm0, -8(%rbp)     # f
    movsd %xmm1, -16(%rbp)    # smalldens
    movsd %xmm2, -24(%rbp)    # smallpres
    mov %rcx, -32(%rbp)       # qm
    mov %rdx, -40(%rbp)       # qp
    
    xor %r8, %r8
.rec_v_loop:
    cmp $7, %r8
    jge .rec_v_done
    
    # Load s0, s1, s2, s3, s4
    mov %rsi, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm3
    
    mov %rsi, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm4
    
    mov %rsi, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm5
    
    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm6
    
    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    add %rdi, %rax
    movsd (%rax, %r8, 8), %xmm7
    
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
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
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd const_5_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_2_0(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm4, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 80(%rbp, %r8, 8)
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_5_0(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm7, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 136(%rbp, %r8, 8)
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    movsd const_5_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_2_0(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm3, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 192(%rbp, %r8, 8)
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_5_0(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm6, %xmm0
    movsd const_6_0(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 248(%rbp, %r8, 8)
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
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
    
    # b1 = 13/12 * (s0-2*s1+s2)^2 + 1/4 * (s0-4*s1+3*s2)^2
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm3, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_13_12(%rip), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd const_4_0(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm3, %xmm1
    subsd %xmm0, %xmm1
    movsd const_3_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm0, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_0_25(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rsp)
    
    # b2 = 13/12 * (s1-2*s2+s3)^2 + 1/4 * (s1-s3)^2
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_13_12(%rip), %xmm2
    mulsd %xmm1, %xmm2
    
    movsd %xmm4, %xmm1
    subsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1
    movsd const_0_25(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, 8(%rsp)
    
    # b3 = 13/12 * (s2-2*s3+s4)^2 + 1/4 * (3*s2-4*s3+s4)^2
    movsd const_2_0(%rip), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm7, %xmm1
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
    movsd %xmm2, 16(%rsp)
    
    # tau = |b1 - b3|
    movsd (%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    movsd sign_mask(%rip), %xmm1
    andpd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # b1 = 1 + tau / (b1 + 1e-36)
    movsd const_1e36(%rip), %xmm0
    addsd (%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1_0(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsp)
    
    # b2 = 1 + tau / (b2 + 1e-36)
    movsd const_1e36(%rip), %xmm0
    addsd 8(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1_0(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)
    
    # b3 = 1 + tau / (b3 + 1e-36)
    movsd const_1e36(%rip), %xmm0
    addsd 16(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1_0(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)
    
    # up with w1=0.1, w2=0.6, w3=0.3
    movsd (%rsp), %xmm0
    movsd const_0_1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 8(%rsp), %xmm1
    movsd const_0_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1
    movsd const_0_3(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    movsd 56(%rsp), %xmm0
    movsd const_0_1(%rip), %xmm1
    mulsd (%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd 24(%rbp, %r8, 8), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 56(%rsp), %xmm0
    movsd const_0_6(%rip), %xmm2
    mulsd 8(%rsp), %xmm2
    divsd %xmm0, %xmm2
    movsd 80(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 56(%rsp), %xmm0
    movsd const_0_3(%rip), %xmm2
    mulsd 16(%rsp), %xmm2
    divsd %xmm0, %xmm2
    movsd 136(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 168(%rsp)
    
    # um with w1=0.3, w2=0.6, w3=0.1
    movsd (%rsp), %xmm0
    movsd const_0_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd 8(%rsp), %xmm1
    movsd const_0_6(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1
    movsd const_0_1(%rip), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    movsd 56(%rsp), %xmm0
    movsd const_0_3(%rip), %xmm1
    mulsd (%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd 192(%rbp, %r8, 8), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 56(%rsp), %xmm0
    movsd const_0_6(%rip), %xmm2
    mulsd 8(%rsp), %xmm2
    divsd %xmm0, %xmm2
    movsd 248(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    movsd 56(%rsp), %xmm0
    movsd const_0_1(%rip), %xmm2
    mulsd 16(%rsp), %xmm2
    divsd %xmm0, %xmm2
    movsd 304(%rbp, %r8, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 176(%rsp)
    
    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
    movsd -8(%rbp), %xmm0
    movsd const_1_0(%rip), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    
    movsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm5, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, 176(%rsp)
    
    movsd 168(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm5, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, 168(%rsp)
    
    # Monotonicity check
    movsd 168(%rsp), %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm5, %xmm1
    subsd 176(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .mono_ok
    
    movsd %xmm5, 168(%rsp)
    movsd %xmm5, 176(%rsp)

.mono_ok:
    mov -32(%rbp), %rax
    movsd 176(%rsp), %xmm0
    movsd %xmm0, (%rax, %r8, 8)
    
    mov -40(%rbp), %rax
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%rax, %r8, 8)
    
    inc %r8
    jmp .rec_v_loop

.rec_v_done:
    # Enforce minimums
    mov -32(%rbp), %rcx
    mov -40(%rbp), %rdx
    
    movsd (%rcx), %xmm0
    comisd -16(%rbp), %xmm0
    jae .qm_dens_ok
    movsd -16(%rbp), %xmm0
    movsd %xmm0, (%rcx)
.qm_dens_ok:
    
    movsd 32(%rcx), %xmm0
    comisd -24(%rbp), %xmm0
    jae .qm_pres_ok
    movsd -24(%rbp), %xmm0
    movsd %xmm0, 32(%rcx)
.qm_pres_ok:
    
    movsd (%rdx), %xmm0
    comisd -16(%rbp), %xmm0
    jae .qp_dens_ok
    movsd -16(%rbp), %xmm0
    movsd %xmm0, (%rdx)
.qp_dens_ok:
    
    movsd 32(%rdx), %xmm0
    comisd -24(%rbp), %xmm0
    jae .qp_pres_ok
    movsd -24(%rbp), %xmm0
    movsd %xmm0, 32(%rdx)
.qp_pres_ok:
    
    mov %rbp, %rsp
    pop %rbp
    ret

.cons:
    # u[0] = q[DENS]
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    # u[1] = q[DENS] * q[VELX]
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    
    # u[2] = q[DENS] * q[VELY]
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    
    # u[3] = q[DENS] * q[VELZ]
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    
    # u[4] = 0.5 * q[DENS] * (velx^2 + vely^2 + velz^2) + q[RHOE]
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
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rcx, -24(%rbp)
    
    # f[v] = u[v] * q[VELX]
    mov -8(%rbp), %rdi
    movsd 8(%rdi), %xmm0
    
    xor %r9d, %r9d
.phys_loop:
    cmp $5, %r9d
    jge .phys_done
    
    mov -16(%rbp), %rsi
    movsd (%rsi, %r9, 8), %xmm1
    mulsd %xmm0, %xmm1
    mov -24(%rbp), %rcx
    movsd %xmm1, (%rcx, %r9, 8)
    
    inc %r9d
    jmp .phys_loop

.phys_done:
    # f[1] += q[PRES]
    mov -8(%rbp), %rdi
    movsd 32(%rdi), %xmm0
    mov -24(%rbp), %rcx
    movsd 8(%rcx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rcx)
    
    # f[4] = (u[4] + q[PRES]) * q[VELX]
    mov -16(%rbp), %rsi
    movsd 32(%rsi), %xmm0
    mov -8(%rbp), %rdi
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    mov -24(%rbp), %rcx
    movsd %xmm0, 32(%rcx)
    
    mov %rbp, %rsp
    pop %rbp
    ret

.star:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rcx, -24(%rbp)
    
    # un = q[VELX]
    mov -8(%rbp), %rdi
    movsd 8(%rdi), %xmm5
    # numer = bound - un
    subsd %xmm5, %xmm0
    # denom = bound - contact
    subsd %xmm1, %xmm2
    
    # us[0] = q[DENS] * numer / denom
    mov -8(%rbp), %rdi
    movsd (%rdi), %xmm3
    mulsd %xmm0, %xmm3
    divsd %xmm2, %xmm3
    mov -24(%rbp), %rcx
    movsd %xmm3, (%rcx)
    
    # us[2] = u[2] * numer / denom
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4
    mov -16(%rbp), %rsi
    movsd 16(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    mov -24(%rbp), %rcx
    movsd %xmm3, 16(%rcx)
    
    # us[3] = u[3] * numer / denom
    mov -16(%rbp), %rsi
    movsd 24(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    mov -24(%rbp), %rcx
    movsd %xmm3, 24(%rcx)
    
    # us[1] = us[0] * contact
    mov -24(%rbp), %rcx
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, 8(%rcx)
    
    # us[4] = (u[4] * numer + pstar * contact - q[PRES] * un) / denom
    mov -16(%rbp), %rsi
    movsd 32(%rsi), %xmm3
    movsd %xmm0, %xmm6
    mulsd %xmm6, %xmm3
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm3
    mov -8(%rbp), %rdi
    movsd 32(%rdi), %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm3
    divsd %xmm2, %xmm3
    mov -24(%rbp), %rcx
    movsd %xmm3, 32(%rcx)
    
    mov %rbp, %rsp
    pop %rbp
    ret

.riemann:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    movsd %xmm0, -8(%rbp)
    mov %edx, -12(%rbp)
    mov %rcx, %r8
    mov %rdi, -16(%rbp)
    mov %rsi, -24(%rbp)
    
    # Check if any value < tiny
    mov -16(%rbp), %rdi
    movsd (%rdi), %xmm1
    mov -24(%rbp), %rsi
    movsd (%rsi), %xmm2
    minsd %xmm2, %xmm1
    mov -16(%rbp), %rdi
    movsd 32(%rdi), %xmm2
    minsd %xmm2, %xmm1
    mov -24(%rbp), %rsi
    movsd 32(%rsi), %xmm2
    minsd %xmm2, %xmm1
    
    comisd -8(%rbp), %xmm1
    jae .riemann_compute
    
    xorpd %xmm0, %xmm0
    xor %r9d, %r9d
.riemann_zero:
    cmp $5, %r9d
    jge .riemann_end
    movsd %xmm0, (%r8, %r9, 8)
    inc %r9d
    jmp .riemann_zero

.riemann_compute:
    # al = sqrt(L[GAMC] * L[PRES] / L[DENS])
    mov -16(%rbp), %rdi
    movsd 40(%rdi), %xmm0
    movsd 32(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -32(%rbp)
    
    # ar = sqrt(R[GAMC] * R[PRES] / R[DENS])
    mov -24(%rbp), %rsi
    movsd 40(%rsi), %xmm0
    movsd 32(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -40(%rbp)
    
    # sl = min(L[VELX] - al, R[VELX] - ar)
    mov -16(%rbp), %rdi
    movsd 8(%rdi), %xmm0
    subsd -32(%rbp), %xmm0
    mov -24(%rbp), %rsi
    movsd 8(%rsi), %xmm1
    subsd -40(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)
    
    # sr = max(L[VELX] + al, R[VELX] + ar)
    mov -16(%rbp), %rdi
    movsd 8(%rdi), %xmm0
    addsd -32(%rbp), %xmm0
    mov -24(%rbp), %rsi
    movsd 8(%rsi), %xmm1
    addsd -40(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)
    
    # cons(L, ul)
    mov -16(%rbp), %rdi
    lea -72(%rbp), %rsi
    call .cons
    
    # cons(R, ur)
    mov -24(%rbp), %rdi
    lea -112(%rbp), %rsi
    call .cons
    
    # phys(L, ul, fl)
    mov -16(%rbp), %rdi
    lea -72(%rbp), %rsi
    lea -152(%rbp), %rcx
    call .phys
    
    # phys(R, ur, fr)
    mov -24(%rbp), %rdi
    lea -112(%rbp), %rsi
    lea -192(%rbp), %rcx
    call .phys
    
    cmp $1, -12(%rbp)
    je .hll_mode
    
    # HLLC solver
    movsd -48(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hllc_sl_nope
    
    xor %r9d, %r9d
.hllc_left:
    cmp $5, %r9d
    jge .riemann_end
    movsd -152(%rbp, %r9, 8), %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    inc %r9d
    jmp .hllc_left

.hllc_sl_nope:
    movsd -56(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jb .hllc_sr_nope
    
    xor %r9d, %r9d
.hllc_right:
    cmp $5, %r9d
    jge .riemann_end
    movsd -192(%rbp, %r9, 8), %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    inc %r9d
    jmp .hllc_right

.hllc_sr_nope:
    # lm = L[DENS] * (sl - L[VELX])
    movsd -48(%rbp), %xmm0
    mov -16(%rbp), %rdi
    movsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)
    
    # rm = R[DENS] * (sr - R[VELX])
    movsd -56(%rbp), %xmm0
    mov -24(%rbp), %rsi
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)
    
    # contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm)
    movsd -80(%rbp), %xmm0
    mov -24(%rbp), %rsi
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1
    mov -16(%rbp), %rdi
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    subsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    subsd -64(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    # pstar = lm * (contact - L[VELX]) + L[PRES]
    movsd -64(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    mov -16(%rbp), %rdi
    movsd 8(%rdi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)
    
    xorpd %xmm0, %xmm0
    comisd -96(%rbp), %xmm0
    jb .contact_neg
    
    # contact >= 0: use left
    mov -16(%rbp), %rdi
    lea -72(%rbp), %rsi
    movsd -48(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    lea -232(%rbp), %rcx
    call .star
    
    xor %r9d, %r9d
.hllc_left_star:
    cmp $5, %r9d
    jge .riemann_end
    
    movsd -152(%rbp, %r9, 8), %xmm0
    movsd -232(%rbp, %r9, 8), %xmm1
    movsd -72(%rbp, %r9, 8), %xmm2
    subsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    
    inc %r9d
    jmp .hllc_left_star

.contact_neg:
    # contact < 0: use right
    mov -24(%rbp), %rdi
    lea -112(%rbp), %rsi
    movsd -56(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    lea -232(%rbp), %rcx
    call .star
    
    xor %r9d, %r9d
.hllc_right_star:
    cmp $5, %r9d
    jge .riemann_end
    
    movsd -192(%rbp, %r9, 8), %xmm0
    movsd -232(%rbp, %r9, 8), %xmm1
    movsd -112(%rbp, %r9, 8), %xmm2
    subsd %xmm2, %xmm1
    movsd -56(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    
    inc %r9d
    jmp .hllc_right_star

.hll_mode:
    movsd -48(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hll_sl_nope
    
    xor %r9d, %r9d
.hll_left:
    cmp $5, %r9d
    jge .riemann_end
    movsd -152(%rbp, %r9, 8), %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    inc %r9d
    jmp .hll_left

.hll_sl_nope:
    movsd -56(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm0, %xmm1
    jb .hll_sr_nope
    
    xor %r9d, %r9d
.hll_right:
    cmp $5, %r9d
    jge .riemann_end
    movsd -192(%rbp, %r9, 8), %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    inc %r9d
    jmp .hll_right

.hll_sr_nope:
    movsd -56(%rbp), %xmm0
    subsd -48(%rbp), %xmm0
    movsd %xmm0, -120(%rbp)
    
    xor %r9d, %r9d
.hll_mid:
    cmp $5, %r9d
    jge .riemann_end
    
    movsd -152(%rbp, %r9, 8), %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -192(%rbp, %r9, 8), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -112(%rbp, %r9, 8), %xmm2
    movsd -72(%rbp, %r9, 8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    divsd -120(%rbp), %xmm0
    movsd %xmm0, (%r8, %r9, 8)
    
    inc %r9d
    jmp .hll_mid

.riemann_end:
    mov %rbp, %rsp
    pop %rbp
    ret

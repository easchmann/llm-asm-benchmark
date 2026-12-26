.section .rodata
    .align 8
const_0_5:  .double 0.5

.text
.globl spark_riemann

spark_riemann:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = qm
    # %rdx = qp  
    # %rcx = shock
    # %r8 = hybrid
    # %xmm0 = tiny
    # %r9 = flux

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp

    # Save arguments
    movsd %xmm0, 240(%rsp)    # tiny
    movq %r9, %r10             # flux

    # r11 = face counter
    xorq %r11, %r11

.loop_faces:
    cmpq %rdi, %r11
    jg .end_loop_faces

    # Load left state from qp[7*f + ...]
    movq %r11, %rax
    imulq $7, %rax
    leaq (%rdx,%rax,8), %r12
    
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    movsd 24(%r12), %xmm3
    movsd 32(%r12), %xmm4
    movsd 40(%r12), %xmm5
    movsd 48(%r12), %xmm6

    # Load right state from qm[7*(f+1) + ...]
    movq %r11, %rax
    addq $1, %rax
    imulq $7, %rax
    leaq (%rsi,%rax,8), %r12
    
    movsd (%r12), %xmm7
    movsd 8(%r12), %xmm8
    movsd 16(%r12), %xmm9
    movsd 24(%r12), %xmm10
    movsd 32(%r12), %xmm11
    movsd 40(%r12), %xmm12
    movsd 48(%r12), %xmm13

    # Check for tiny values
    movsd 240(%rsp), %xmm14
    comisd %xmm14, %xmm0
    jb .zero_flux
    comisd %xmm14, %xmm7
    jb .zero_flux
    comisd %xmm14, %xmm4
    jb .zero_flux
    comisd %xmm14, %xmm11
    jb .zero_flux

    # Save states to stack
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    movsd %xmm7, 56(%rsp)
    movsd %xmm8, 64(%rsp)
    movsd %xmm9, 72(%rsp)
    movsd %xmm10, 80(%rsp)
    movsd %xmm11, 88(%rsp)
    movsd %xmm12, 96(%rsp)
    movsd %xmm13, 104(%rsp)

    # Compute sound speeds: cL = sqrt(gamma * p / rho)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 112(%rsp)

    movsd %xmm12, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm7, %xmm14
    sqrtsd %xmm14, %xmm14
    movsd %xmm14, 120(%rsp)

    # Compute EL = 0.5 * rho * (u^2 + v^2 + w^2) + e
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    mulsd const_0_5(%rip), %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm6, %xmm14
    movsd %xmm14, 128(%rsp)

    # Compute ER
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm14
    mulsd const_0_5(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm13, %xmm14
    movsd %xmm14, 136(%rsp)

    # Compute wave speeds
    movsd 112(%rsp), %xmm14
    movsd 120(%rsp), %xmm15

    # SL = min(uL - cL, uR - cR)
    movsd 8(%rsp), %xmm0
    subsd %xmm14, %xmm0
    movsd 64(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    subsd %xmm2, %xmm1
    comisd %xmm1, %xmm0
    jbe .sl_is_xmm0
    movsd %xmm1, %xmm0
.sl_is_xmm0:
    movsd %xmm0, 144(%rsp)

    # SR = max(uL + cL, uR + cR)
    movsd 8(%rsp), %xmm0
    addsd %xmm14, %xmm0
    movsd 64(%rsp), %xmm1
    addsd %xmm15, %xmm1
    comisd %xmm1, %xmm0
    jae .sr_is_xmm0
    movsd %xmm1, %xmm0
.sr_is_xmm0:
    movsd %xmm0, 152(%rsp)

    # Check HLLE vs HLLC
    cmpq $0, %r8
    je .use_hllc

    # Check shock flags
    movq (%rcx,%r11,8), %r13
    movq 8(%rcx,%r11,8), %r14
    orq %r14, %r13
    cmpq $0, %r13
    je .use_hllc

    # HLLE implementation
    movsd 144(%rsp), %xmm0
    movsd 152(%rsp), %xmm1
    
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm0
    ja .hlle_left
    
    comisd %xmm1, %xmm14
    jb .hlle_right

    # Mixed HLLE case
    movsd 0(%rsp), %xmm2
    movsd 8(%rsp), %xmm3
    movsd 16(%rsp), %xmm4
    movsd 24(%rsp), %xmm5
    movsd 32(%rsp), %xmm6
    movsd 128(%rsp), %xmm7
    
    movsd %xmm3, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm6, %xmm1
    movsd %xmm1, 184(%rsp)
    
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 192(%rsp)
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 200(%rsp)
    
    movsd %xmm7, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 208(%rsp)

    jmp .store_flux

.hlle_left:
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    movsd 128(%rsp), %xmm5

    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6

    movsd %xmm6, 176(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 200(%rsp)
    
    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 208(%rsp)

    jmp .store_flux

.hlle_right:
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    movsd 88(%rsp), %xmm4
    movsd 136(%rsp), %xmm5

    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6

    movsd %xmm6, 176(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 200(%rsp)
    
    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 208(%rsp)

    jmp .store_flux

.use_hllc:
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_left_flux

    # Compute contact speed and pressure
    movsd 0(%rsp), %xmm2
    movsd 8(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    movsd 56(%rsp), %xmm5
    movsd 64(%rsp), %xmm6
    movsd 88(%rsp), %xmm7
    movsd 152(%rsp), %xmm8
    movsd 144(%rsp), %xmm14

    # qs numerator part 1: rhoR*uR*(SR-uR)
    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9
    movsd %xmm5, %xmm10
    mulsd %xmm9, %xmm10
    mulsd %xmm6, %xmm10
    
    # qs numerator part 2: rhoL*uL*(SL-uL)
    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9
    movsd %xmm2, %xmm11
    mulsd %xmm9, %xmm11
    mulsd %xmm3, %xmm11
    
    # qs numerator
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    addsd %xmm4, %xmm12
    subsd %xmm7, %xmm12
    
    # qs denominator: rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9
    movsd %xmm5, %xmm13
    mulsd %xmm9, %xmm13
    
    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9
    movsd %xmm2, %xmm15
    mulsd %xmm9, %xmm15
    
    movsd %xmm13, %xmm11
    subsd %xmm15, %xmm11
    
    divsd %xmm11, %xmm12
    movsd %xmm12, 160(%rsp)

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9
    movsd %xmm12, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm9, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, 168(%rsp)

    # Check qs sign
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm12
    jae .hllc_left_star

    # Check SR
    movsd 152(%rsp), %xmm8
    comisd %xmm8, %xmm1
    jb .hllc_right_flux

    jmp .hllc_right_star

.hllc_left_star:
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    movsd 128(%rsp), %xmm5
    movsd 160(%rsp), %xmm6
    movsd 168(%rsp), %xmm7
    movsd 144(%rsp), %xmm8

    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10
    divsd %xmm9, %xmm10

    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, 176(%rsp)
    
    movsd %xmm11, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, 184(%rsp)
    
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 192(%rsp)
    
    movsd %xmm3, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 200(%rsp)
    
    movsd %xmm7, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm12
    divsd %xmm9, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 208(%rsp)
    
    movsd 8(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    addsd 32(%rsp), %xmm2
    
    movsd %xmm1, %xmm3
    mulsd 16(%rsp), %xmm3
    
    movsd %xmm1, %xmm4
    mulsd 24(%rsp), %xmm4
    
    movsd 128(%rsp), %xmm5
    addsd 32(%rsp), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd 176(%rsp), %xmm7
    subsd 0(%rsp), %xmm7
    movsd 144(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm1, %xmm7
    movsd %xmm7, 176(%rsp)
    
    movsd 184(%rsp), %xmm7
    movsd 0(%rsp), %xmm8
    movsd 8(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    movsd 144(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm7, 184(%rsp)
    
    movsd 192(%rsp), %xmm7
    movsd 0(%rsp), %xmm8
    movsd 16(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    movsd 144(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm3, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd 200(%rsp), %xmm7
    movsd 0(%rsp), %xmm8
    movsd 24(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    movsd 144(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 200(%rsp)
    
    movsd 208(%rsp), %xmm7
    subsd 128(%rsp), %xmm7
    movsd 144(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 208(%rsp)

    jmp .store_flux

.hllc_right_star:
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    movsd 88(%rsp), %xmm4
    movsd 136(%rsp), %xmm5
    movsd 160(%rsp), %xmm6
    movsd 168(%rsp), %xmm7
    movsd 152(%rsp), %xmm8

    movsd %xmm8, %xmm9
    subsd %xmm6, %xmm9
    movsd %xmm8, %xmm10
    subsd %xmm1, %xmm10
    divsd %xmm9, %xmm10

    movsd %xmm0, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, 176(%rsp)
    
    movsd %xmm11, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, 184(%rsp)
    
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 192(%rsp)
    
    movsd %xmm3, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 200(%rsp)
    
    movsd %xmm7, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm12
    divsd %xmm9, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 208(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    addsd 88(%rsp), %xmm2
    
    movsd %xmm1, %xmm3
    mulsd 72(%rsp), %xmm3
    
    movsd %xmm1, %xmm4
    mulsd 80(%rsp), %xmm4
    
    movsd 136(%rsp), %xmm5
    addsd 88(%rsp), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    
    movsd 176(%rsp), %xmm7
    subsd 56(%rsp), %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm1, %xmm7
    movsd %xmm7, 176(%rsp)
    
    movsd 184(%rsp), %xmm7
    movsd 56(%rsp), %xmm8
    movsd 64(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm2, %xmm7
    movsd %xmm7, 184(%rsp)
    
    movsd 192(%rsp), %xmm7
    movsd 56(%rsp), %xmm8
    movsd 72(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm3, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd 200(%rsp), %xmm7
    movsd 56(%rsp), %xmm8
    movsd 80(%rsp), %xmm9
    mulsd %xmm8, %xmm9
    subsd %xmm9, %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 200(%rsp)
    
    movsd 208(%rsp), %xmm7
    subsd 136(%rsp), %xmm7
    movsd 152(%rsp), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, 208(%rsp)

    jmp .store_flux

.hllc_left_flux:
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
    movsd 128(%rsp), %xmm5

    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6

    movsd %xmm6, 176(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 200(%rsp)
    
    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 208(%rsp)

    jmp .store_flux

.hllc_right_flux:
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    movsd 88(%rsp), %xmm4
    movsd 136(%rsp), %xmm5

    movsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6

    movsd %xmm6, 176(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 192(%rsp)
    
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 200(%rsp)
    
    movsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 208(%rsp)

    jmp .store_flux

.store_flux:
    movq %r11, %rax
    imulq $5, %rax
    leaq (%r10,%rax,8), %r12
    
    movsd 176(%rsp), %xmm0
    movsd 184(%rsp), %xmm1
    movsd 192(%rsp), %xmm2
    movsd 200(%rsp), %xmm3
    movsd 208(%rsp), %xmm4
    
    movsd %xmm0, (%r12)
    movsd %xmm1, 8(%r12)
    movsd %xmm2, 16(%r12)
    movsd %xmm3, 24(%r12)
    movsd %xmm4, 32(%r12)

.next_face:
    incq %r11
    jmp .loop_faces

.end_loop_faces:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.zero_flux:
    movq %r11, %rax
    imulq $5, %rax
    leaq (%r10,%rax,8), %r12
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r12)
    movsd %xmm0, 8(%r12)
    movsd %xmm0, 16(%r12)
    movsd %xmm0, 24(%r12)
    movsd %xmm0, 32(%r12)
    
    jmp .next_face

.section .data
.align 8
const_half: .double 0.5

.section .text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $320, %rsp
    
    movsd %xmm0, -328(%rbp)
    xorq %r10, %r10
    
.face_loop:
    cmpq %r10, %rdi
    jg .loop_end
    
    movq %r10, %rax
    imulq $56, %rax
    leaq (%rdx, %rax), %r11
    
    movq %r10, %rax
    addq $1, %rax
    imulq $56, %rax
    leaq (%rsi, %rax), %r12
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r13
    
    movsd 0(%r11), %xmm1
    movsd 8(%r11), %xmm2
    movsd 32(%r11), %xmm3
    movsd 40(%r11), %xmm8
    movsd 48(%r11), %xmm9
    
    movsd 0(%r12), %xmm4
    movsd 8(%r12), %xmm5
    movsd 32(%r12), %xmm6
    movsd 40(%r12), %xmm10
    movsd 48(%r12), %xmm11
    
    movsd -328(%rbp), %xmm0
    
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm1
    jp .check_rR
    ja .check_rR
    ucomisd %xmm1, %xmm0
    jbe .check_rR
    jmp .zero_flux
    
.check_rR:
    ucomisd %xmm7, %xmm4
    jp .check_pL
    ja .check_pL
    ucomisd %xmm4, %xmm0
    jbe .check_pL
    jmp .zero_flux
    
.check_pL:
    ucomisd %xmm7, %xmm3
    jp .check_pR
    ja .check_pR
    ucomisd %xmm3, %xmm0
    jbe .check_pR
    jmp .zero_flux
    
.check_pR:
    ucomisd %xmm7, %xmm6
    jp .compute_flux
    ja .compute_flux
    ucomisd %xmm6, %xmm0
    jbe .compute_flux
    jmp .zero_flux
    
.zero_flux:
    xorpd %xmm7, %xmm7
    movsd %xmm7, 0(%r13)
    movsd %xmm7, 8(%r13)
    movsd %xmm7, 16(%r13)
    movsd %xmm7, 24(%r13)
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.compute_flux:
    movsd %xmm8, %xmm12
    mulsd %xmm3, %xmm12
    divsd %xmm1, %xmm12
    sqrtsd %xmm12, %xmm12
    
    movsd %xmm10, %xmm13
    mulsd %xmm6, %xmm13
    divsd %xmm4, %xmm13
    sqrtsd %xmm13, %xmm13
    
    movsd %xmm2, %xmm14
    subsd %xmm12, %xmm14
    movsd %xmm5, %xmm15
    subsd %xmm13, %xmm15
    comisd %xmm15, %xmm14
    jle .sl_keep15
    movsd %xmm15, %xmm14
.sl_keep15:
    movsd %xmm14, -248(%rbp)
    
    movsd %xmm2, %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm5, %xmm15
    addsd %xmm13, %xmm15
    comisd %xmm15, %xmm14
    jge .sr_keep14
    movsd %xmm15, %xmm14
.sr_keep14:
    movsd %xmm14, -240(%rbp)
    
    movsd 8(%r11), %xmm14
    mulsd %xmm14, %xmm14
    movsd 16(%r11), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movsd 24(%r11), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    
    movsd 8(%r12), %xmm15
    mulsd %xmm15, %xmm15
    movsd 16(%r12), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm15
    movsd 24(%r12), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm15
    
    movsd %xmm1, -232(%rbp)
    movsd 8(%r11), %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -224(%rbp)
    movsd 16(%r11), %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -216(%rbp)
    movsd 24(%r11), %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, -208(%rbp)
    
    movsd const_half(%rip), %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm9, %xmm12
    movsd %xmm12, -200(%rbp)
    
    movsd %xmm4, -192(%rbp)
    movsd 8(%r12), %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -184(%rbp)
    movsd 16(%r12), %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -176(%rbp)
    movsd 24(%r12), %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -168(%rbp)
    
    movsd const_half(%rip), %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm15, %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, -160(%rbp)
    
    movsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, -152(%rbp)
    
    movsd %xmm12, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm3, %xmm13
    movsd %xmm13, -144(%rbp)
    
    movsd %xmm12, %xmm13
    mulsd 16(%r11), %xmm13
    movsd %xmm13, -136(%rbp)
    
    movsd %xmm12, %xmm13
    mulsd 24(%r11), %xmm13
    movsd %xmm13, -128(%rbp)
    
    movsd -200(%rbp), %xmm13
    addsd %xmm3, %xmm13
    mulsd %xmm2, %xmm13
    movsd %xmm13, -120(%rbp)
    
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -112(%rbp)
    
    movsd %xmm12, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm6, %xmm13
    movsd %xmm13, -104(%rbp)
    
    movsd %xmm12, %xmm13
    mulsd 16(%r12), %xmm13
    movsd %xmm13, -96(%rbp)
    
    movsd %xmm12, %xmm13
    mulsd 24(%r12), %xmm13
    movsd %xmm13, -88(%rbp)
    
    movsd -160(%rbp), %xmm13
    addsd %xmm6, %xmm13
    mulsd %xmm5, %xmm13
    movsd %xmm13, -80(%rbp)
    
    cmpq $0, %r8
    je .no_hybrid
    
    movq (%rcx, %r10, 8), %rax
    cmpq $0, %rax
    jne .hybrid_shock
    movq 8(%rcx, %r10, 8), %rax
    cmpq $0, %rax
    je .no_hybrid
    
.hybrid_shock:
    movsd -248(%rbp), %xmm7
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm7
    jle .hybrid_check_sr
    
    movsd -152(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -144(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -136(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -128(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -120(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.hybrid_check_sr:
    movsd -240(%rbp), %xmm7
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm7
    jge .hybrid_hllc
    
    movsd -112(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -104(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -96(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -88(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -80(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.hybrid_hllc:
    movsd -240(%rbp), %xmm8
    movsd -248(%rbp), %xmm9
    subsd %xmm9, %xmm8
    
    xorq %rbx, %rbx
.hybrid_loop:
    cmpq $5, %rbx
    je .next_face
    
    movq %rbx, %rax
    imulq $8, %rax
    
    movsd -152(%rbp, %rax), %xmm7
    movsd -240(%rbp), %xmm10
    mulsd %xmm7, %xmm10
    
    movsd -112(%rbp, %rax), %xmm7
    movsd -248(%rbp), %xmm11
    mulsd %xmm7, %xmm11
    
    subsd %xmm11, %xmm10
    
    movsd -192(%rbp, %rax), %xmm11
    movsd -232(%rbp, %rax), %xmm12
    
    subsd %xmm12, %xmm11
    
    movsd -240(%rbp), %xmm12
    movsd -248(%rbp), %xmm13
    mulsd %xmm12, %xmm13
    mulsd %xmm11, %xmm13
    
    addsd %xmm13, %xmm10
    divsd %xmm8, %xmm10
    
    movq %rbx, %rax
    imulq $8, %rax
    movsd %xmm10, (%r13, %rax)
    
    incq %rbx
    jmp .hybrid_loop
    
.no_hybrid:
    movsd -248(%rbp), %xmm7
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm7
    jle .sl_negative
    
    movsd -152(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -144(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -136(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -128(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -120(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    jmp .next_face
    
.sl_negative:
    movsd -240(%rbp), %xmm12
    subsd %xmm5, %xmm12
    
    movsd %xmm4, %xmm13
    mulsd %xmm5, %xmm13
    mulsd %xmm12, %xmm13
    
    movsd -248(%rbp), %xmm11
    movsd %xmm11, %xmm14
    subsd %xmm2, %xmm14
    
    movsd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd %xmm14, %xmm15
    
    subsd %xmm15, %xmm13
    addsd %xmm3, %xmm13
    subsd %xmm6, %xmm13
    
    movsd %xmm4, %xmm15
    movsd -240(%rbp), %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm11, %xmm15
    
    movsd %xmm1, %xmm11
    movsd -248(%rbp), %xmm14
    subsd %xmm2, %xmm14
    mulsd %xmm14, %xmm11
    
    subsd %xmm11, %xmm15
    movsd %xmm13, %xmm12
    divsd %xmm15, %xmm12
    movsd %xmm12, -72(%rbp)
    
    movsd -248(%rbp), %xmm13
    subsd %xmm2, %xmm13
    movsd %xmm1, %xmm14
    mulsd %xmm13, %xmm14
    
    movsd -72(%rbp), %xmm15
    subsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm3, %xmm14
    movsd %xmm14, -64(%rbp)
    
    movsd -248(%rbp), %xmm13
    subsd %xmm2, %xmm13
    movsd %xmm13, -56(%rbp)
    
    movsd -248(%rbp), %xmm13
    subsd -72(%rbp), %xmm13
    movsd %xmm13, -48(%rbp)
    
    movsd -240(%rbp), %xmm13
    subsd %xmm5, %xmm13
    movsd %xmm13, -40(%rbp)
    
    movsd -240(%rbp), %xmm13
    subsd -72(%rbp), %xmm13
    movsd %xmm13, -32(%rbp)
    
    xorpd %xmm13, %xmm13
    movsd -72(%rbp), %xmm14
    comisd %xmm13, %xmm14
    jl .qs_negative
    
    movsd -232(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -24(%rbp)
    
    movsd -24(%rbp), %xmm11
    movsd -72(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -16(%rbp)
    
    movsd -216(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -8(%rbp)
    
    movsd -248(%rbp), %xmm7
    
    movsd -152(%rbp), %xmm10
    movsd -24(%rbp), %xmm11
    subsd -232(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 0(%r13)
    
    movsd -144(%rbp), %xmm10
    movsd -16(%rbp), %xmm11
    subsd -224(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 8(%r13)
    
    movsd -136(%rbp), %xmm10
    movsd -8(%rbp), %xmm11
    subsd -216(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 16(%r13)
    
    movsd -208(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    
    movsd -128(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -208(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 24(%r13)
    
    movsd -200(%rbp), %xmm11
    movsd -56(%rbp), %xmm12
    movsd -48(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd -64(%rbp), %xmm12
    movsd -72(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm3, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm15, %xmm14
    subsd %xmm14, %xmm12
    movsd -48(%rbp), %xmm14
    divsd %xmm14, %xmm12
    addsd %xmm12, %xmm11
    
    movsd -120(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -200(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 32(%r13)
    jmp .next_face
    
.qs_negative:
    xorpd %xmm13, %xmm13
    movsd -240(%rbp), %xmm14
    comisd %xmm13, %xmm14
    jl .sr_negative
    
    movsd -192(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -24(%rbp)
    
    movsd -24(%rbp), %xmm11
    movsd -72(%rbp), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm11, -16(%rbp)
    
    movsd -176(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd %xmm11, -8(%rbp)
    
    movsd -240(%rbp), %xmm7
    
    movsd -112(%rbp), %xmm10
    movsd -24(%rbp), %xmm11
    subsd -192(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 0(%r13)
    
    movsd -104(%rbp), %xmm10
    movsd -16(%rbp), %xmm11
    subsd -184(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 8(%r13)
    
    movsd -96(%rbp), %xmm10
    movsd -8(%rbp), %xmm11
    subsd -176(%rbp), %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm10
    movsd %xmm10, 16(%r13)
    
    movsd -168(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    
    movsd -88(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -168(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 24(%r13)
    
    movsd -160(%rbp), %xmm11
    movsd -40(%rbp), %xmm12
    movsd -32(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    movsd -64(%rbp), %xmm12
    movsd -72(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    movsd %xmm6, %xmm14
    movsd %xmm5, %xmm15
    mulsd %xmm15, %xmm14
    subsd %xmm14, %xmm12
    movsd -32(%rbp), %xmm14
    divsd %xmm14, %xmm12
    addsd %xmm12, %xmm11
    
    movsd -80(%rbp), %xmm10
    movsd %xmm11, %xmm12
    subsd -160(%rbp), %xmm12
    movsd %xmm7, %xmm14
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10
    movsd %xmm10, 32(%r13)
    jmp .next_face
    
.sr_negative:
    movsd -112(%rbp), %xmm7
    movsd %xmm7, 0(%r13)
    movsd -104(%rbp), %xmm7
    movsd %xmm7, 8(%r13)
    movsd -96(%rbp), %xmm7
    movsd %xmm7, 16(%r13)
    movsd -88(%rbp), %xmm7
    movsd %xmm7, 24(%r13)
    movsd -80(%rbp), %xmm7
    movsd %xmm7, 32(%r13)
    
.next_face:
    incq %r10
    jmp .face_loop
    
.loop_end:
    addq $320, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

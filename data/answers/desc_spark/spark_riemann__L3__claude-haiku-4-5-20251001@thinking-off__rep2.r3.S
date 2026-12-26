.section .text
.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp
    
    // Arguments:
    // rdi = n
    // rsi = qm
    // rdx = qp
    // rcx = shock
    // r8 = hybrid
    // r9 = tiny (as long bits)
    // [rbp+16] = flux
    
    mov 16(%rbp), %r10
    
    movsd .L0p5(%rip), %xmm15  // Load 0.5 constant
    
    xor %r11, %r11  // face counter
    
.Lface_loop:
    cmp %r11, %rdi
    jge .Lexit
    
    // Calculate indices
    mov %r11, %rax
    imul $7, %rax
    mov %rax, %r12  // 7*f for left state
    
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax
    mov %rax, %r13  // 7*(f+1) for right state
    
    // Load left state from qp[7*f]
    lea (%rdx,%r12,8), %rax
    movsd (%rax), %xmm0      // rhoL
    movsd 8(%rax), %xmm1     // uL
    movsd 16(%rax), %xmm2    // vL
    movsd 24(%rax), %xmm3    // wL
    movsd 32(%rax), %xmm4    // pL
    movsd 40(%rax), %xmm5    // gammaL
    movsd 48(%rax), %xmm6    // eL
    
    movsd %xmm0, -128(%rbp)  // rhoL
    movsd %xmm1, -120(%rbp)  // uL
    movsd %xmm2, -112(%rbp)  // vL
    movsd %xmm3, -104(%rbp)  // wL
    movsd %xmm4, -96(%rbp)   // pL
    movsd %xmm5, -88(%rbp)   // gammaL
    movsd %xmm6, -80(%rbp)   // eL
    
    // Load right state from qm[7*(f+1)]
    lea (%rsi,%r13,8), %rax
    movsd (%rax), %xmm0      // rhoR
    movsd 8(%rax), %xmm1     // uR
    movsd 16(%rax), %xmm2    // vR
    movsd 24(%rax), %xmm3    // wR
    movsd 32(%rax), %xmm4    // pR
    movsd 40(%rax), %xmm5    // gammaR
    movsd 48(%rax), %xmm6    // eR
    
    movsd %xmm0, -72(%rbp)   // rhoR
    movsd %xmm1, -64(%rbp)   // uR
    movsd %xmm2, -56(%rbp)   // vR
    movsd %xmm3, -48(%rbp)   // wR
    movsd %xmm4, -40(%rbp)   // pR
    movsd %xmm5, -32(%rbp)   // gammaR
    movsd %xmm6, -24(%rbp)   // eR
    
    // Convert tiny from long to double
    mov %r9, %rax
    mov %rax, -320(%rbp)
    movsd -320(%rbp), %xmm14
    
    // Check tiny condition
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -72(%rbp), %xmm1   // rhoR
    movsd -96(%rbp), %xmm2   // pL
    movsd -40(%rbp), %xmm3   // pR
    
    xorpd %xmm4, %xmm4
    
    // rhoL > 0 and rhoL >= tiny
    comisd %xmm4, %xmm0
    jbe .Lzero_flux
    comisd %xmm14, %xmm0
    jb .Lzero_flux
    
    // rhoR > 0 and rhoR >= tiny
    comisd %xmm4, %xmm1
    jbe .Lzero_flux
    comisd %xmm14, %xmm1
    jb .Lzero_flux
    
    // pL > 0 and pL >= tiny
    comisd %xmm4, %xmm2
    jbe .Lzero_flux
    comisd %xmm14, %xmm2
    jb .Lzero_flux
    
    // pR > 0 and pR >= tiny
    comisd %xmm4, %xmm3
    jbe .Lzero_flux
    comisd %xmm14, %xmm3
    jb .Lzero_flux
    
    // Compute sound speeds
    movsd -88(%rbp), %xmm0   // gammaL
    movsd -96(%rbp), %xmm1   // pL
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1  // rhoL
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -16(%rbp)   // cL
    
    movsd -32(%rbp), %xmm0   // gammaR
    movsd -40(%rbp), %xmm1   // pR
    mulsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1   // rhoR
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -8(%rbp)    // cR
    
    // Compute wave speeds SL and SR
    movsd -120(%rbp), %xmm0  // uL
    movsd -16(%rbp), %xmm1   // cL
    subsd %xmm1, %xmm0       // uL - cL
    
    movsd -64(%rbp), %xmm2   // uR
    movsd -8(%rbp), %xmm3    // cR
    subsd %xmm3, %xmm2       // uR - cR
    
    comisd %xmm2, %xmm0
    jbe .Lsl_is_xmm0
    movsd %xmm2, %xmm0
.Lsl_is_xmm0:
    movsd %xmm0, %xmm10      // SL
    
    movsd -120(%rbp), %xmm0  // uL
    movsd -16(%rbp), %xmm1   // cL
    addsd %xmm1, %xmm0       // uL + cL
    
    movsd -64(%rbp), %xmm2   // uR
    movsd -8(%rbp), %xmm3    // cR
    addsd %xmm3, %xmm2       // uR + cR
    
    comisd %xmm0, %xmm2
    jae .Lsr_is_xmm2
    movsd %xmm0, %xmm2
.Lsr_is_xmm2:
    movsd %xmm2, %xmm11      // SR
    
    // Check hybrid and shock flags
    test %r8, %r8
    jz .Luse_hllc
    
    // Check shock[f+1] (cell f-1) and shock[f+2] (cell f)
    mov %r11, %rax
    add $1, %rax
    mov (%rcx,%rax,8), %rax
    test %rax, %rax
    jnz .Luse_hlle
    
    mov %r11, %rax
    add $2, %rax
    mov (%rcx,%rax,8), %rax
    test %rax, %rax
    jz .Luse_hllc
    
.Luse_hlle:
    // HLLE solver
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10
    ja .Lhlle_left
    
    comisd %xmm0, %xmm11
    jb .Lhlle_right
    
    // Intermediate HLLE
    // Compute left conserved and flux
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -96(%rbp), %xmm4   // pL
    movsd -80(%rbp), %xmm5   // eL
    
    // Compute EL = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6      // EL
    movsd %xmm6, -160(%rbp)
    
    // Right conserved and flux
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -40(%rbp), %xmm4   // pR
    movsd -24(%rbp), %xmm5   // eR
    
    // Compute ER
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6      // ER
    movsd %xmm6, -152(%rbp)
    
    // Compute flux_L
    movsd -128(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    movsd -96(%rbp), %xmm4
    movsd -160(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6      // rhoL*uL
    movsd %xmm6, -144(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6      // rhoL*uL^2+pL
    movsd %xmm6, -136(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6      // rhoL*uL*vL
    movsd %xmm6, -128(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6      // rhoL*uL*wL
    movsd %xmm6, -120(%rbp)
    
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6      // (EL+pL)*uL
    movsd %xmm6, -112(%rbp)
    
    // Compute flux_R
    movsd -72(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    movsd -152(%rbp), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -104(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -96(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -88(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -80(%rbp)
    
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -72(%rbp)
    
    // HLLE computation
    movsd %xmm11, %xmm0
    movsd %xmm10, %xmm1
    subsd %xmm1, %xmm0      // SR - SL
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    // Component 0: (SR*flux_L - SL*flux_R + SR*SL*(rhoR-rhoL))/(SR-SL)
    movsd %xmm11, %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -72(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r14)
    
    // Component 1
    movsd %xmm11, %xmm1
    movsd -136(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -72(%rbp), %xmm3
    movsd -64(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4
    movsd -120(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%r14)
    
    // Component 2
    movsd %xmm11, %xmm1
    movsd -128(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    movsd -88(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -72(%rbp), %xmm3
    movsd -56(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4
    movsd -112(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%r14)
    
    // Component 3
    movsd %xmm11, %xmm1
    movsd -120(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    movsd -80(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -72(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4
    movsd -104(%rbp), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 24(%r14)
    
    // Component 4
    movsd %xmm11, %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm10, %xmm2
    movsd -72(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd %xmm11, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm3, %xmm2
    
    movsd -152(%rbp), %xmm3
    movsd -160(%rbp), %xmm4
    subsd %xmm4, %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 32(%r14)
    
    jmp .Lnext_face
    
.Lhlle_left:
    // Use left flux
    movsd -128(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    movsd -96(%rbp), %xmm4
    movsd -80(%rbp), %xmm5
    
    // EL
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, (%rax)
    
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rax)
    
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%rax)
    
    jmp .Lnext_face
    
.Lhlle_right:
    // Use right flux
    movsd -72(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    movsd -24(%rbp), %xmm5
    
    // ER
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, (%rax)
    
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rax)
    
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%rax)
    
    jmp .Lnext_face
    
.Luse_hllc:
    // HLLC solver
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10
    jae .Lhllc_left_flux
    
    // Compute qs and ps
    movsd -72(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    movsd %xmm11, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0      // rhoR*uR*(SR-uR)
    movsd %xmm0, -200(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd %xmm10, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0      // rhoL*uL*(SL-uL)
    
    movsd -200(%rbp), %xmm2
    subsd %xmm0, %xmm2
    movsd -96(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -40(%rbp), %xmm3
    subsd %xmm3, %xmm2      // qs numerator
    
    movsd -72(%rbp), %xmm0
    movsd %xmm11, %xmm1
    movsd -64(%rbp), %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -128(%rbp), %xmm1
    movsd %xmm10, %xmm3
    movsd -120(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0      // qs denominator
    divsd %xmm0, %xmm2
    movsd %xmm2, %xmm12     // qs
    
    // ps = rhoL(SL-uL)(qs-uL) + pL
    movsd -128(%rbp), %xmm0
    movsd %xmm10, %xmm1
    movsd -120(%rbp), %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm12, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    movsd -96(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm13     // ps
    
    comisd %xmm4, %xmm4     // Compare qs with 0
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm12
    jae .Lhllc_use_left
    
    comisd %xmm0, %xmm11
    jae .Lhllc_use_right
    
    // SR < 0, use right flux
    jmp .Lhllc_right_flux
    
.Lhllc_use_left:
    // Use left side with S = SL
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    movsd -128(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    movsd -96(%rbp), %xmm4
    movsd -80(%rbp), %xmm5
    
    movsd %xmm10, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm10, %xmm7
    subsd %xmm12, %xmm7
    divsd %xmm7, %xmm6      // r = (SL - uL)/(SL - qs)
    
    // Compute EL
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm15, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7      // EL
    
    // flux[0] = rho*r*qs
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm8, (%r14)
    
    // flux[1] = rho*r*qs^2 + ps
    movsd %xmm12, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm0, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm13, %xmm9
    movsd %xmm9, 8(%r14)
    
    // flux[2] = rho*r*qs*v*r
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, 16(%r14)
    
    // flux[3] = rho*r*qs*w*r
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, 24(%r14)
    
    // flux[4] = EL*r + (ps*qs - pL*uL)/(SL-qs)
    movsd %xmm7, %xmm8
    mulsd %xmm6, %xmm8
    movsd %xmm13, %xmm9
    movsd %xmm12, %xmm10_temp
    mulsd %xmm10_temp, %xmm9
    movsd %xmm1, %xmm10_temp
    mulsd %xmm4, %xmm10_temp
    subsd %xmm10_temp, %xmm9
    movsd %xmm10, %xmm10_temp
    subsd %xmm12, %xmm10_temp
    divsd %xmm10_temp, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm8, 32(%r14)
    
    jmp .Lnext_face
    
.Lhllc_use_right:
    // Use right side with S = SR
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    movsd -72(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    movsd -24(%rbp), %xmm5
    
    movsd %xmm11, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm11, %xmm7
    subsd %xmm12, %xmm7
    divsd %xmm7, %xmm6      // r = (SR - uR)/(SR - qs)
    
    // Compute ER
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm15, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7      // ER
    
    // flux[0] = rho*r*qs
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm8, (%r14)
    
    // flux[1] = rho*r*qs^2 + ps
    movsd %xmm12, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm0, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm13, %xmm9
    movsd %xmm9, 8(%r14)
    
    // flux[2] = rho*r*qs*v*r
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, 16(%r14)
    
    // flux[3] = rho*r*qs*w*r
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9
    movsd %xmm9, 24(%r14)
    
    // flux[4] = ER*r + (ps*qs - pR*uR)/(SR-qs)
    movsd %xmm7, %xmm8
    mulsd %xmm6, %xmm8
    movsd %xmm13, %xmm9
    movsd %xmm12, %xmm10_temp
    mulsd %xmm10_temp, %xmm9
    movsd %xmm1, %xmm10_temp
    mulsd %xmm4, %xmm10_temp
    subsd %xmm10_temp, %xmm9
    movsd %xmm11, %xmm10_temp
    subsd %xmm12, %xmm10_temp
    divsd %xmm10_temp, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm12, %xmm8
    movsd %xmm8, 32(%r14)
    
    jmp .Lnext_face
    
.Lhllc_left_flux:
    // SL >= 0, use left physical flux
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    movsd -128(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    movsd -96(%rbp), %xmm4
    movsd -80(%rbp), %xmm5
    
    // EL
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, (%rax)
    
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rax)
    
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%rax)
    
    jmp .Lnext_face
    
.Lhllc_right_flux:
    // SR < 0, use right physical flux
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    movsd -72(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    movsd -24(%rbp), %xmm5
    
    // ER
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm5, %xmm6
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, (%rax)
    
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rax)
    
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rax)
    
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%rax)
    
    jmp .Lnext_face
    
.Lzero_flux:
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    
.Lnext_face:
    inc %r11
    jmp .Lface_loop
    
.Lexit:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.L0p5:
    .double 0.5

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
    sub $128, %rsp           // Local space for temporary values
    
    // Arguments:
    // rdi = n (long)
    // rsi = qm (const double *)
    // rdx = qp (const double *)
    // rcx = shock (const long *)
    // r8  = hybrid (long)
    // r9  = tiny (double)
    // [rbp+16] = flux (double *)
    
    mov [rbp+16], %r10       // r10 = flux pointer
    
    test %rdi, %rdi
    jle .Lexit
    
    xor %r11, %r11           // r11 = face counter (f)
    
.Lface_loop:
    cmp %r11, %rdi
    jge .Lexit
    
    // Calculate indices: for cell i, index is 7*(i+1)
    // Left state from qp at cell (f-1): index 7*f
    // Right state from qm at cell f: index 7*(f+1)
    
    mov %r11, %rax
    imul $7, %rax            // rax = 7*f (index for left state in qp)
    mov %rax, %r12           // r12 = 7*f
    
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax            // rax = 7*(f+1) (index for right state in qm)
    mov %rax, %r13           // r13 = 7*(f+1)
    
    // Load left state from qp[7*f..7*f+6]
    lea (%rdx,%r12,8), %rax
    movsd (%rax), %xmm0      // rhoL
    movsd 8(%rax), %xmm1     // uL
    movsd 16(%rax), %xmm2    // vL
    movsd 24(%rax), %xmm3    // wL
    movsd 32(%rax), %xmm4    // pL
    movsd 40(%rax), %xmm5    // gammaL
    movsd 48(%rax), %xmm6    // eL (internal energy per volume)
    
    // Store left state
    movsd %xmm0, -128(%rbp)  // rhoL
    movsd %xmm1, -120(%rbp)  // uL
    movsd %xmm2, -112(%rbp)  // vL
    movsd %xmm3, -104(%rbp)  // wL
    movsd %xmm4, -96(%rbp)   // pL
    movsd %xmm5, -88(%rbp)   // gammaL
    movsd %xmm6, -80(%rbp)   // eL
    
    // Load right state from qm[7*(f+1)..7*(f+1)+6]
    lea (%rsi,%r13,8), %rax
    movsd (%rax), %xmm0      // rhoR
    movsd 8(%rax), %xmm1     // uR
    movsd 16(%rax), %xmm2    // vR
    movsd 24(%rax), %xmm3    // wR
    movsd 32(%rax), %xmm4    // pR
    movsd 40(%rax), %xmm5    // gammaR
    movsd 48(%rax), %xmm6    // eR
    
    // Store right state
    movsd %xmm0, -72(%rbp)   // rhoR
    movsd %xmm1, -64(%rbp)   // uR
    movsd %xmm2, -56(%rbp)   // vR
    movsd %xmm3, -48(%rbp)   // wR
    movsd %xmm4, -40(%rbp)   // pR
    movsd %xmm5, -32(%rbp)   // gammaR
    movsd %xmm6, -24(%rbp)   // eR
    
    // Check tiny condition
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -72(%rbp), %xmm1   // rhoR
    movsd -96(%rbp), %xmm2   // pL
    movsd -40(%rbp), %xmm3   // pR
    
    xorpd %xmm4, %xmm4
    movsd %r9, %xmm5         // tiny
    
    // Check if any value is in (0, tiny)
    comisd %xmm4, %xmm0      // rhoL > 0?
    jbe .Lzero_flux
    comisd %xmm5, %xmm0      // rhoL < tiny?
    jb .Lzero_flux
    
    comisd %xmm4, %xmm1      // rhoR > 0?
    jbe .Lzero_flux
    comisd %xmm5, %xmm1      // rhoR < tiny?
    jb .Lzero_flux
    
    comisd %xmm4, %xmm2      // pL > 0?
    jbe .Lzero_flux
    comisd %xmm5, %xmm2      // pL < tiny?
    jb .Lzero_flux
    
    comisd %xmm4, %xmm3      // pR > 0?
    jbe .Lzero_flux
    comisd %xmm5, %xmm3      // pR < tiny?
    jb .Lzero_flux
    
    // Compute sound speeds and other quantities
    // cL = sqrt(gammaL * pL / rhoL)
    movsd -88(%rbp), %xmm0   // gammaL
    movsd -96(%rbp), %xmm1   // pL
    mulsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1  // rhoL
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -16(%rbp)   // cL
    
    // cR = sqrt(gammaR * pR / rhoR)
    movsd -32(%rbp), %xmm0   // gammaR
    movsd -40(%rbp), %xmm1   // pR
    mulsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1   // rhoR
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -8(%rbp)    // cR
    
    // Compute wave speeds
    // SL = min(uL - cL, uR - cR)
    movsd -120(%rbp), %xmm0  // uL
    movsd -16(%rbp), %xmm1   // cL
    subsd %xmm1, %xmm0       // uL - cL
    
    movsd -64(%rbp), %xmm2   // uR
    movsd -8(%rbp), %xmm3    // cR
    subsd %xmm3, %xmm2       // uR - cR
    
    comisd %xmm2, %xmm0
    jbe .Lsl_set
    movsd %xmm2, %xmm0
.Lsl_set:
    movsd %xmm0, %xmm10      // SL in xmm10
    
    // SR = max(uL + cL, uR + cR)
    movsd -120(%rbp), %xmm0  // uL
    movsd -16(%rbp), %xmm1   // cL
    addsd %xmm1, %xmm0       // uL + cL
    
    movsd -64(%rbp), %xmm2   // uR
    movsd -8(%rbp), %xmm3    // cR
    addsd %xmm3, %xmm2       // uR + cR
    
    comisd %xmm0, %xmm2
    jae .Lsr_set
    movsd %xmm0, %xmm2
.Lsr_set:
    movsd %xmm2, %xmm11      // SR in xmm11
    
    // Check hybrid flag and shock status
    test %r8, %r8
    jz .Luse_hllc
    
    // Check shock flags: shock[f] and shock[f+1]
    mov %r11, %rax
    add $1, %rax
    cmp $0, (%rcx,%rax,8)    // shock[f+1] (cell f-1)
    jne .Luse_hlle
    
    mov %r11, %rax
    add $2, %rax
    cmp $0, (%rcx,%rax,8)    // shock[f+2] (cell f)
    je .Luse_hllc
    
.Luse_hlle:
    // HLLE solver
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10     // SL > 0?
    ja .Lhlle_left_flux
    
    comisd %xmm0, %xmm11     // SR < 0?
    jb .Lhlle_right_flux
    
    // Intermediate HLLE flux
    // Compute left and right physical fluxes and conserved vectors
    jmp .Lcompute_hlle_middle
    
.Lhlle_left_flux:
    // Use left physical flux
    jmp .Loutput_left_flux
    
.Lhlle_right_flux:
    // Use right physical flux
    jmp .Loutput_right_flux
    
.Lcompute_hlle_middle:
    // Complex HLLE computation - for now output zero
    jmp .Lzero_flux
    
.Luse_hllc:
    // HLLC solver
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10     // SL >= 0?
    jae .Loutput_left_flux
    
    // Compute contact speed and pressure
    // qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd %xmm11, %xmm2      // SR
    subsd %xmm1, %xmm2       // SR - uR
    mulsd %xmm1, %xmm0       // rhoR * uR
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3       // rhoR*uR*(SR-uR)
    movsd %xmm3, -72(%rbp)   // temp storage
    
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd %xmm10, %xmm2      // SL
    subsd %xmm1, %xmm2       // SL - uL
    mulsd %xmm1, %xmm0       // rhoL * uL
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3       // rhoL*uL*(SL-uL)
    
    // qs numerator
    movsd -72(%rbp), %xmm4   // rhoR*uR*(SR-uR)
    subsd %xmm3, %xmm4       // rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd -96(%rbp), %xmm5   // pL
    addsd %xmm5, %xmm4
    movsd -40(%rbp), %xmm5   // pR
    subsd %xmm5, %xmm4       // numerator for qs
    
    // qs denominator
    movsd -72(%rbp), %xmm0   // rhoR
    movsd %xmm11, %xmm1      // SR
    movsd -64(%rbp), %xmm2   // uR
    subsd %xmm2, %xmm1       // SR - uR
    mulsd %xmm1, %xmm0       // rhoR * (SR - uR)
    
    movsd -128(%rbp), %xmm1  // rhoL
    movsd %xmm10, %xmm2      // SL
    movsd -120(%rbp), %xmm3  // uL
    subsd %xmm3, %xmm2       // SL - uL
    mulsd %xmm2, %xmm1       // rhoL * (SL - uL)
    
    subsd %xmm1, %xmm0       // denominator for qs
    divsd %xmm0, %xmm4       // qs
    movsd %xmm4, %xmm7       // qs in xmm7
    
    // Check contact speed sign
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm7      // qs >= 0?
    jae .Lhllc_left_side
    
    comisd %xmm0, %xmm11     // SR >= 0?
    jae .Lhllc_right_side
    
    // SR < 0, use right physical flux
    jmp .Loutput_right_flux
    
.Lhllc_left_side:
    // Use left side with S = SL
    movsd %xmm10, %xmm8      // S = SL
    jmp .Lhllc_compute_flux
    
.Lhllc_right_side:
    // Use right side with S = SR
    movsd %xmm11, %xmm8      // S = SR
    jmp .Lhllc_compute_flux
    
.Lhllc_compute_flux:
    // Compute star state and flux - simplified for now
    jmp .Lzero_flux
    
.Loutput_left_flux:
    // Compute and output left physical flux
    // F = (rho*u, rho*u*u + p, rho*u*v, rho*u*w, (E+p)*u)
    
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -96(%rbp), %xmm4   // pL
    
    // Compute E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm5       // uL
    mulsd %xmm5, %xmm5       // u^2
    movsd %xmm2, %xmm6       // vL
    mulsd %xmm6, %xmm6       // v^2
    addsd %xmm6, %xmm5       // u^2 + v^2
    movsd %xmm3, %xmm6       // wL
    mulsd %xmm6, %xmm6       // w^2
    addsd %xmm6, %xmm5       // u^2 + v^2 + w^2
    mov $2, %rax
    cvtsi2sd %rax, %xmm6
    divsd %xmm6, %xmm5       // 0.5 * (u^2 + v^2 + w^2)
    mulsd %xmm0, %xmm5       // 0.5 * rho * (u^2 + v^2 + w^2)
    movsd -80(%rbp), %xmm6   // eL
    addsd %xmm6, %xmm5       // E = 0.5*rho*(u^2+v^2+w^2) + e
    
    // flux[5*f+0] = rho*u
    movsd %xmm0, %xmm6       // rhoL
    mulsd %xmm1, %xmm6       // rho*u
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    movsd %xmm6, (%rax)
    
    // flux[5*f+1] = rho*u*u + p
    movsd %xmm1, %xmm6       // uL
    mulsd %xmm1, %xmm6       // u*u
    mulsd %xmm0, %xmm6       // rho*u*u
    addsd %xmm4, %xmm6       // rho*u*u + p
    movsd %xmm6, 8(%rax)
    
    // flux[5*f+2] = rho*u*v
    movsd %xmm0, %xmm6       // rhoL
    mulsd %xmm1, %xmm6       // rho*u
    mulsd %xmm2, %xmm6       // rho*u*v
    movsd %xmm6, 16(%rax)
    
    // flux[5*f+3] = rho*u*w
    movsd %xmm0, %xmm6       // rhoL
    mulsd %xmm1, %xmm6       // rho*u
    mulsd %xmm3, %xmm6       // rho*u*w
    movsd %xmm6, 24(%rax)
    
    // flux[5*f+4] = (E+p)*u
    movsd %xmm5, %xmm6       // E
    addsd %xmm4, %xmm6       // E + p
    mulsd %xmm1, %xmm6       // (E+p)*u
    movsd %xmm6, 32(%rax)
    
    jmp .Lnext_face
    
.Loutput_right_flux:
    // Compute and output right physical flux
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -40(%rbp), %xmm4   // pR
    
    // Compute E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm5       // uR
    mulsd %xmm5, %xmm5       // u^2
    movsd %xmm2, %xmm6       // vR
    mulsd %xmm6, %xmm6       // v^2
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6       // wR
    mulsd %xmm6, %xmm6       // w^2
    addsd %xmm6, %xmm5
    mov $2, %rax
    cvtsi2sd %rax, %xmm6
    divsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -24(%rbp), %xmm6   // eR
    addsd %xmm6, %xmm5
    
    // flux[5*f+0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    movsd %xmm6, (%rax)
    
    // flux[5*f+1] = rho*u*u + p
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rax)
    
    // flux[5*f+2] = rho*u*v
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rax)
    
    // flux[5*f+3] = rho*u*w
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rax)
    
    // flux[5*f+4] = (E+p)*u
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rax)
    
    jmp .Lnext_face
    
.Lzero_flux:
    // Output zero flux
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
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

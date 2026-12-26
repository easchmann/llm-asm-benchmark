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
    sub $256, %rsp           // Local space for temporary values
    
    // Arguments:
    // rdi = n (long)
    // rsi = qm (const double *)
    // rdx = qp (const double *)
    // rcx = shock (const long *)
    // r8  = hybrid (long)
    // r9d = tiny (double) - note: in xmm0 on entry for floating point
    // [rbp+16] = flux (double *)
    
    mov 16(%rbp), %r10       // r10 = flux pointer
    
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
    movsd %xmm0, %xmm5       // tiny is in r9, but we need it as double
    
    // tiny is passed in r9 as a long representation of double
    // We need to handle this carefully
    mov %r9, %rax
    mov %rax, -256(%rbp)
    movsd -256(%rbp), %xmm5  // tiny
    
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
    
    // Intermediate HLLE flux: (SR * left - SL * right + SR*SL*(right_cons - left_cons)) / (SR - SL)
    
    // Compute left conserved state
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -80(%rbp), %xmm4   // eL
    
    // EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -144(%rbp)  // EL
    
    // Compute right conserved state
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -24(%rbp), %xmm4   // eR
    
    // ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + eR
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, -136(%rbp)  // ER
    
    // Compute left physical flux
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -96(%rbp), %xmm4   // pL
    movsd -144(%rbp), %xmm5  // EL
    
    // flux_L[0] = rhoL*uL
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -160(%rbp)
    
    // flux_L[1] = rhoL*uL*uL + pL
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, -152(%rbp)
    
    // flux_L[2] = rhoL*uL*vL
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -144(%rbp)  // reuse
    
    // flux_L[3] = rhoL*uL*wL
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -136(%rbp)  // reuse
    
    // flux_L[4] = (EL+pL)*uL
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -128(%rbp)  // reuse
    
    // Compute right physical flux
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -40(%rbp), %xmm4   // pR
    movsd -136(%rbp), %xmm5  // ER
    
    // flux_R[0] = rhoR*uR
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -120(%rbp)
    
    // flux_R[1] = rhoR*uR*uR + pR
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, -112(%rbp)
    
    // flux_R[2] = rhoR*uR*vR
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -104(%rbp)
    
    // flux_R[3] = rhoR*uR*wR
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -96(%rbp)
    
    // flux_R[4] = (ER+pR)*uR
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -88(%rbp)
    
    // HLLE = (SR*flux_L - SL*flux_R + SR*SL*(cons_R - cons_L)) / (SR - SL)
    movsd %xmm10, %xmm0     // SL
    movsd %xmm11, %xmm1     // SR
    subsd %xmm0, %xmm1      // SR - SL
    
    // Compute flux components
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14  // r14 = flux array for this face
    
    movsd %xmm11, %xmm2     // SR
    movsd -160(%rbp), %xmm3  // flux_L[0]
    mulsd %xmm3, %xmm2      // SR * flux_L[0]
    
    movsd %xmm10, %xmm3     // SL
    movsd -120(%rbp), %xmm4  // flux_R[0]
    mulsd %xmm4, %xmm3      // SL * flux_R[0]
    
    subsd %xmm3, %xmm2      // SR*flux_L[0] - SL*flux_R[0]
    
    movsd %xmm11, %xmm3     // SR
    movsd %xmm10, %xmm4     // SL
    mulsd %xmm4, %xmm3      // SR*SL
    
    // cons_L[0] = rhoL, cons_R[0] = rhoR
    movsd -72(%rbp), %xmm4   // rhoR
    movsd -128(%rbp), %xmm5  // rhoL
    subsd %xmm5, %xmm4      // rhoR - rhoL
    mulsd %xmm4, %xmm3      // SR*SL*(rhoR - rhoL)
    
    addsd %xmm3, %xmm2      // numerator for component 0
    divsd %xmm1, %xmm2      // divide by (SR - SL)
    movsd %xmm2, (%r14)     // flux[5*f+0]
    
    // Similar for other components - simplified version outputs flux_L
    movsd %xmm11, %xmm2     // SR
    movsd -152(%rbp), %xmm3  // flux_L[1]
    mulsd %xmm3, %xmm2
    
    movsd %xmm10, %xmm3     // SL
    movsd -112(%rbp), %xmm4  // flux_R[1]
    mulsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    
    movsd %xmm11, %xmm3     // SR
    movsd %xmm10, %xmm4     // SL
    mulsd %xmm4, %xmm3
    
    // cons_L[1] = rho*u_L, cons_R[1] = rho*u_R
    movsd -72(%rbp), %xmm4   // rhoR
    movsd -64(%rbp), %xmm5   // uR
    mulsd %xmm5, %xmm4      // rhoR*uR
    
    movsd -128(%rbp), %xmm5  // rhoL
    movsd -120(%rbp), %xmm6  // uL
    mulsd %xmm6, %xmm5      // rhoL*uL
    
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 8(%r14)    // flux[5*f+1]
    
    movsd %xmm11, %xmm2     // SR
    movsd -144(%rbp), %xmm3  // flux_L[2]
    mulsd %xmm3, %xmm2
    
    movsd %xmm10, %xmm3     // SL
    movsd -104(%rbp), %xmm4  // flux_R[2]
    mulsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    
    movsd %xmm11, %xmm3     // SR
    movsd %xmm10, %xmm4     // SL
    mulsd %xmm4, %xmm3
    
    // cons_L[2] = rho*v_L, cons_R[2] = rho*v_R
    movsd -72(%rbp), %xmm4   // rhoR
    movsd -56(%rbp), %xmm5   // vR
    mulsd %xmm5, %xmm4
    
    movsd -128(%rbp), %xmm5  // rhoL
    movsd -112(%rbp), %xmm6  // vL
    mulsd %xmm6, %xmm5
    
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 16(%r14)   // flux[5*f+2]
    
    movsd %xmm11, %xmm2     // SR
    movsd -136(%rbp), %xmm3  // flux_L[3]
    mulsd %xmm3, %xmm2
    
    movsd %xmm10, %xmm3     // SL
    movsd -96(%rbp), %xmm4   // flux_R[3]
    mulsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    
    movsd %xmm11, %xmm3     // SR
    movsd %xmm10, %xmm4     // SL
    mulsd %xmm4, %xmm3
    
    // cons_L[3] = rho*w_L, cons_R[3] = rho*w_R
    movsd -72(%rbp), %xmm4   // rhoR
    movsd -48(%rbp), %xmm5   // wR
    mulsd %xmm5, %xmm4
    
    movsd -128(%rbp), %xmm5  // rhoL
    movsd -104(%rbp), %xmm6  // wL
    mulsd %xmm6, %xmm5
    
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 24(%r14)   // flux[5*f+3]
    
    movsd %xmm11, %xmm2     // SR
    movsd -128(%rbp), %xmm3  // flux_L[4]
    mulsd %xmm3, %xmm2
    
    movsd %xmm10, %xmm3     // SL
    movsd -88(%rbp), %xmm4   // flux_R[4]
    mulsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    
    movsd %xmm11, %xmm3     // SR
    movsd %xmm10, %xmm4     // SL
    mulsd %xmm4, %xmm3
    
    // cons_L[4] = E_L, cons_R[4] = E_R
    movsd -136(%rbp), %xmm4  // ER
    movsd -144(%rbp), %xmm5  // EL
    subsd %xmm5, %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, 32(%r14)   // flux[5*f+4]
    
    jmp .Lnext_face
    
.Lhlle_left_flux:
    // Use left physical flux
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -96(%rbp), %xmm4   // pL
    
    // Compute E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -80(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    // flux[5*f+0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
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
    
.Lhlle_right_flux:
    // Use right physical flux
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -40(%rbp), %xmm4   // pR
    
    // Compute E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -24(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    // flux[5*f+0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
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
    
.Luse_hllc:
    // HLLC solver
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm10     // SL >= 0?
    jae .Loutput_left_flux_hllc
    
    // Compute contact speed and pressure
    // qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd %xmm11, %xmm2      // SR
    movsd %xmm1, %xmm3       // uR
    subsd %xmm3, %xmm2       // SR - uR
    movsd %xmm0, %xmm3       // rhoR
    mulsd %xmm1, %xmm3       // rhoR * uR
    movsd %xmm2, %xmm4       // SR - uR
    mulsd %xmm3, %xmm4       // rhoR*uR*(SR-uR)
    movsd %xmm4, -200(%rbp)  // temp1
    
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd %xmm10, %xmm2      // SL
    movsd %xmm1, %xmm3       // uL
    subsd %xmm3, %xmm2       // SL - uL
    movsd %xmm0, %xmm3       // rhoL
    mulsd %xmm1, %xmm3       // rhoL * uL
    movsd %xmm2, %xmm4       // SL - uL
    mulsd %xmm3, %xmm4       // rhoL*uL*(SL-uL)
    
    // qs numerator
    movsd -200(%rbp), %xmm5  // rhoR*uR*(SR-uR)
    subsd %xmm4, %xmm5       // rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    movsd -96(%rbp), %xmm6   // pL
    addsd %xmm6, %xmm5
    movsd -40(%rbp), %xmm6   // pR
    subsd %xmm6, %xmm5       // numerator for qs
    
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
    divsd %xmm0, %xmm5       // qs
    movsd %xmm5, %xmm7       // qs in xmm7
    
    // Compute ps = rhoL(SL - uL)(qs - uL) + pL
    movsd -128(%rbp), %xmm0  // rhoL
    movsd %xmm10, %xmm1      // SL
    movsd -120(%rbp), %xmm2  // uL
    subsd %xmm2, %xmm1       // SL - uL
    movsd %xmm7, %xmm3       // qs
    subsd %xmm2, %xmm3       // qs - uL
    mulsd %xmm1, %xmm0       // rhoL * (SL - uL)
    mulsd %xmm3, %xmm0       // rhoL * (SL - uL) * (qs - uL)
    movsd -96(%rbp), %xmm1   // pL
    addsd %xmm1, %xmm0       // ps
    movsd %xmm0, %xmm8       // ps in xmm8
    
    // Check contact speed sign
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm7      // qs >= 0?
    jae .Lhllc_left_side
    
    comisd %xmm0, %xmm11     // SR >= 0?
    jae .Lhllc_right_side
    
    // SR < 0, use right physical flux
    jmp .Loutput_right_flux_hllc
    
.Lhllc_left_side:
    // Use left side with S = SL
    movsd %xmm10, %xmm9      // S = SL
    
    // Compute star state and flux for left side
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -96(%rbp), %xmm4   // pL
    
    // r = (S - u) / (S - qs)
    movsd %xmm9, %xmm5       // S = SL
    subsd %xmm1, %xmm5       // S - uL
    movsd %xmm9, %xmm6       // S = SL
    subsd %xmm7, %xmm6       // S - qs
    divsd %xmm6, %xmm5       // r
    
    // Star state: (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs))
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6       // rho*r
    
    movsd %xmm0, %xmm10_copy
    mulsd %xmm5, %xmm10_copy
    mulsd %xmm7, %xmm10_copy // rho*r*qs
    
    // Compute EL
    movsd %xmm1, %xmm11_copy
    mulsd %xmm11_copy, %xmm11_copy
    movsd %xmm2, %xmm12_copy
    mulsd %xmm12_copy, %xmm12_copy
    addsd %xmm12_copy, %xmm11_copy
    movsd %xmm3, %xmm12_copy
    mulsd %xmm12_copy, %xmm12_copy
    addsd %xmm12_copy, %xmm11_copy
    movsd $0.5, %xmm12_copy
    mulsd %xmm12_copy, %xmm11_copy
    mulsd %xmm0, %xmm11_copy
    movsd -80(%rbp), %xmm12_copy
    addsd %xmm12_copy, %xmm11_copy // EL
    
    // Conserved state: (rho, rho*u, rho*v, rho*w, E)
    // Physical flux: (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    
    // For simplicity, compute flux directly from star state
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    // flux[0] = rho_star * qs
    movsd %xmm6, %xmm12_copy
    mulsd %xmm7, %xmm12_copy
    movsd %xmm12_copy, (%r14)
    
    // flux[1] = rho_star * qs * qs + ps
    movsd %xmm6, %xmm12_copy
    movsd %xmm7, %xmm13_copy
    mulsd %xmm13_copy, %xmm13_copy
    mulsd %xmm12_copy, %xmm13_copy
    addsd %xmm8, %xmm13_copy
    movsd %xmm13_copy, 8(%r14)
    
    // flux[2] = rho_star * qs * v_star = rho*r*qs*v*r
    movsd %xmm0, %xmm12_copy
    mulsd %xmm5, %xmm12_copy
    mulsd %xmm7, %xmm12_copy
    movsd %xmm2, %xmm13_copy
    mulsd %xmm5, %xmm13_copy
    mulsd %xmm12_copy, %xmm13_copy
    movsd %xmm13_copy, 16(%r14)
    
    // flux[3] = rho_star * qs * w_star
    movsd %xmm0, %xmm12_copy
    mulsd %xmm5, %xmm12_copy
    mulsd %xmm7, %xmm12_copy
    movsd %xmm3, %xmm13_copy
    mulsd %xmm5, %xmm13_copy
    mulsd %xmm12_copy, %xmm13_copy
    movsd %xmm13_copy, 24(%r14)
    
    // flux[4] = energy star * qs
    movsd %xmm11_copy, %xmm12_copy
    mulsd %xmm5, %xmm12_copy
    movsd %xmm8, %xmm13_copy
    movsd %xmm7, %xmm14_copy
    mulsd %xmm13_copy, %xmm14_copy
    movsd %xmm1, %xmm15_copy
    mulsd %xmm4, %xmm15_copy
    subsd %xmm15_copy, %xmm14_copy
    movsd %xmm9, %xmm15_copy
    subsd %xmm7, %xmm15_copy
    divsd %xmm15_copy, %xmm14_copy
    addsd %xmm14_copy, %xmm12_copy
    mulsd %xmm7, %xmm12_copy
    movsd %xmm12_copy, 32(%r14)
    
    jmp .Lnext_face
    
.Lhllc_right_side:
    // Use right side with S = SR
    movsd %xmm11, %xmm9      // S = SR
    
    // Similar computation for right side
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -40(%rbp), %xmm4   // pR
    
    // r = (S - u) / (S - qs)
    movsd %xmm9, %xmm5       // S = SR
    subsd %xmm1, %xmm5       // S - uR
    movsd %xmm9, %xmm6       // S = SR
    subsd %xmm7, %xmm6       // S - qs
    divsd %xmm6, %xmm5       // r
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %r14
    
    // flux[0] = rho_star * qs
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm7, %xmm6
    movsd %xmm6, (%r14)
    
    // flux[1] = rho_star * qs * qs + ps
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm7, %xmm10_copy
    mulsd %xmm10_copy, %xmm10_copy
    mulsd %xmm6, %xmm10_copy
    addsd %xmm8, %xmm10_copy
    movsd %xmm10_copy, 8(%r14)
    
    // flux[2] = rho*r*qs*v*r
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm7, %xmm6
    movsd %xmm2, %xmm10_copy
    mulsd %xmm5, %xmm10_copy
    mulsd %xmm6, %xmm10_copy
    movsd %xmm10_copy, 16(%r14)
    
    // flux[3] = rho*r*qs*w*r
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm7, %xmm6
    movsd %xmm3, %xmm10_copy
    mulsd %xmm5, %xmm10_copy
    mulsd %xmm6, %xmm10_copy
    movsd %xmm10_copy, 24(%r14)
    
    // Compute ER
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm2, %xmm10_copy
    mulsd %xmm10_copy, %xmm10_copy
    addsd %xmm10_copy, %xmm6
    movsd %xmm3, %xmm10_copy
    mulsd %xmm10_copy, %xmm10_copy
    addsd %xmm10_copy, %xmm6
    movsd $0.5, %xmm10_copy
    mulsd %xmm10_copy, %xmm6
    mulsd %xmm0, %xmm6
    movsd -24(%rbp), %xmm10_copy
    addsd %xmm10_copy, %xmm6 // ER
    
    // flux[4] = ER*r + (ps*qs - pR*uR)/(SR-qs)
    movsd %xmm6, %xmm10_copy
    mulsd %xmm5, %xmm10_copy
    movsd %xmm8, %xmm11_copy
    movsd %xmm7, %xmm12_copy
    mulsd %xmm11_copy, %xmm12_copy
    movsd %xmm1, %xmm11_copy
    mulsd %xmm4, %xmm11_copy
    subsd %xmm11_copy, %xmm12_copy
    movsd %xmm9, %xmm11_copy
    subsd %xmm7, %xmm11_copy
    divsd %xmm11_copy, %xmm12_copy
    addsd %xmm12_copy, %xmm10_copy
    mulsd %xmm7, %xmm10_copy
    movsd %xmm10_copy, 32(%r14)
    
    jmp .Lnext_face
    
.Loutput_left_flux_hllc:
    movsd -128(%rbp), %xmm0  // rhoL
    movsd -120(%rbp), %xmm1  // uL
    movsd -112(%rbp), %xmm2  // vL
    movsd -104(%rbp), %xmm3  // wL
    movsd -96(%rbp), %xmm4   // pL
    
    // Compute E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -80(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    // flux[5*f+0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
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
    
.Loutput_right_flux_hllc:
    movsd -72(%rbp), %xmm0   // rhoR
    movsd -64(%rbp), %xmm1   // uR
    movsd -56(%rbp), %xmm2   // vR
    movsd -48(%rbp), %xmm3   // wR
    movsd -40(%rbp), %xmm4   // pR
    
    // Compute E = 0.5*rho*(u^2+v^2+w^2) + e
    movsd %xmm1, %xmm5
    mulsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd $0.5, %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -24(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    mov %r11, %rax
    imul $5, %rax
    lea (%r10,%rax,8), %rax
    
    // flux[5*f+0] = rho*u
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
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
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

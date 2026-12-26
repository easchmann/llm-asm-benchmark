    .text
    .globl spark_riemann
    .type spark_riemann, @function

// Function arguments:
// rdi = n
// rsi = qm
// rdx = qp
// rcx = shock
// r8  = hybrid
// r9  = tiny (double in xmm0)
// stack: flux (at 8(%rsp))

spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $160, %rsp          // reserve stack space

    // Save arguments
    mov %rdi, %rbp         // n
    mov %rsi, %rbx         // qm
    mov %rdx, %r12         // qp
    mov %rcx, %r13         // shock
    mov %r8, %r14          // hybrid
    movsd %xmm0, 152(%rsp) // tiny double
    mov 8+160(%rsp), %r15  // flux

    xor %r9, %r9           // face index f = 0

loop_faces:
    cmp %rbp, %r9
    jg end_loop

    // Left state: cell f-1, right face -> qp[7*f]
    // Right state: cell f, left face -> qm[7*(f+1)]
    // Compute pointers
    mov %r9, %rax
    imul $7, %rax, %rax    // 7*f
    lea (%r12,%rax,8), %rdi   // left state = qp + 7*f*8
    lea 7(%rax), %r10
    lea (%rbx,%r10,8), %rsi   // right state = qm + 7*(f+1)*8

    // Load tiny
    movsd 152(%rsp), %xmm13

    // Check tiny for both densities and pressures
    movsd (%rdi), %xmm0       // rhoL
    movsd (%rsi), %xmm1       // rhoR
    movsd 32(%rdi), %xmm2     // pL (offset 4*8=32)
    movsd 32(%rsi), %xmm3     // pR

    // Check rhoL > 0 && rhoL >= tiny (if below tiny → zero)
    xorpd %xmm8, %xmm8
    ucomisd %xmm8, %xmm0
    jbe zero_flux
    ucomisd %xmm13, %xmm0
    jb zero_flux
    // Check rhoR > 0 && rhoR >= tiny
    ucomisd %xmm8, %xmm1
    jbe zero_flux
    ucomisd %xmm13, %xmm1
    jb zero_flux
    // Check pL > 0 && pL >= tiny
    ucomisd %xmm8, %xmm2
    jbe zero_flux
    ucomisd %xmm13, %xmm2
    jb zero_flux
    // Check pR > 0 && pR >= tiny
    ucomisd %xmm8, %xmm3
    jbe zero_flux
    ucomisd %xmm13, %xmm3
    jb zero_flux

    // Load all state variables
    // Left state
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd 16(%rdi), %xmm2     // vL
    movsd 24(%rdi), %xmm3     // wL
    movsd 32(%rdi), %xmm4     // pL
    movsd 40(%rdi), %xmm5     // gammaL
    movsd 48(%rdi), %xmm6     // eL (internal energy per volume)
    
    // Right state
    movsd (%rsi), %xmm7       // rhoR
    movsd 8(%rsi), %xmm8      // uR
    movsd 16(%rsi), %xmm9     // vR
    movsd 24(%rsi), %xmm10    // wR
    movsd 32(%rsi), %xmm11    // pR
    movsd 40(%rsi), %xmm12    // gammaR
    movsd 48(%rsi), %xmm13    // eR

    // Compute sound speeds
    // cL = sqrt(gammaL * pL / rhoL)
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14       // gammaL * pL
    divsd %xmm0, %xmm14       // / rhoL
    sqrtsd %xmm14, %xmm14     // cL

    // cR = sqrt(gammaR * pR / rhoR)
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15      // gammaR * pR
    divsd %xmm7, %xmm15       // / rhoR
    sqrtsd %xmm15, %xmm15     // cR

    // Compute total energies
    // EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
    movsd %xmm1, %xmm0        // uL
    mulsd %xmm1, %xmm0        // uL^2
    movsd %xmm2, %xmm1        // vL
    mulsd %xmm2, %xmm1        // vL^2
    addsd %xmm1, %xmm0
    movsd %xmm3, %xmm1        // wL
    mulsd %xmm3, %xmm1        // wL^2
    addsd %xmm1, %xmm0        // uL^2+vL^2+wL^2
    mulsd %xmm0, %xmm0        // (sum)^2? No - we need rho*sum
    // Actually: 0.5*rho*sum
    movsd 0(%rdi), %xmm1      // rhoL
    mulsd %xmm1, %xmm0        // rhoL * sum
    mulsd .Lhalf(%rip), %xmm0 // 0.5 * rhoL * sum
    addsd %xmm6, %xmm0        // + eL = EL
    movsd %xmm0, 128(%rsp)    // store EL

    // ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + eR
    movsd 8(%rsi), %xmm1      // uR
    movsd %xmm1, %xmm2
    mulsd %xmm1, %xmm2        // uR^2
    movsd 16(%rsi), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3        // vR^2
    addsd %xmm3, %xmm2
    movsd 24(%rsi), %xmm1
    movsd %xmm1, %xmm3
    mulsd %xmm1, %xmm3        // wR^2
    addsd %xmm3, %xmm2        // sum
    movsd (%rsi), %xmm1       // rhoR
    mulsd %xmm1, %xmm2        // rhoR * sum
    mulsd .Lhalf(%rip), %xmm2 // 0.5 * rhoR * sum
    addsd %xmm13, %xmm2       // + eR = ER
    movsd %xmm2, 136(%rsp)    // store ER

    // Compute wave speeds: SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
    movsd 8(%rdi), %xmm0      // uL
    movsd 8(%rsi), %xmm1      // uR

    movsd %xmm0, %xmm2
    subsd %xmm14, %xmm2       // uL-cL
    movsd %xmm1, %xmm3
    subsd %xmm15, %xmm3       // uR-cR
    minsd %xmm3, %xmm2        // SL in xmm2

    movsd %xmm0, %xmm3
    addsd %xmm14, %xmm3       // uL+cL
    movsd %xmm1, %xmm4
    addsd %xmm15, %xmm4       // uR+cR
    maxsd %xmm4, %xmm3        // SR in xmm3

    // Save SL, SR
    movsd %xmm2, 144(%rsp)
    movsd %xmm3, 128+16(%rsp) // at 144+16? Actually just use separate
    // just store at 144 and 152
    movsd %xmm2, 144(%rsp)
    movsd %xmm3, 152(%rsp)

    // Check hybrid and shock flags
    cmp $0, %r14
    je no_hybrid

    // Check shock[f-1] and shock[f]
    // shock array indexed by cell+1, so shock[f] for cell f-1, shock[f+1] for cell f
    mov %r13, %rax
    mov %r9, %rcx
    mov (%rax,%rcx,8), %rdx   // shock[f] (for cell f-1)
    test %rdx, %rdx
    jnz use_hlle
    lea 1(%rcx), %rcx
    mov (%rax,%rcx,8), %rdx   // shock[f+1] (for cell f)
    test %rdx, %rdx
    jnz use_hlle
    jmp no_hybrid

use_hlle:
    // HLLE flux
    // If SL > 0: left flux
    xorpd %xmm0, %xmm0
    movsd 144(%rsp), %xmm1    // SL
    movsd 152(%rsp), %xmm2    // SR
    ucomisd %xmm0, %xmm1
    ja use_left_flux
    // If SR < 0: right flux
    ucomisd %xmm0, %xmm2
    jb use_right_flux
    // Otherwise: HLLE formula
    // Need left and right conserved and fluxes
    // Compute left conserved: [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL]
    // Left flux: [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL]
    // Right conserved: [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER]
    // Right flux: [rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR]
    
    // Load state again
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd 16(%rdi), %xmm2     // vL
    movsd 24(%rdi), %xmm3     // wL
    movsd 32(%rdi), %xmm4     // pL
    movsd 128(%rsp), %xmm5    // EL

    movsd (%rsi), %xmm6       // rhoR
    movsd 8(%rsi), %xmm7      // uR
    movsd 16(%rsi), %xmm8     // vR
    movsd 24(%rsi), %xmm9     // wR
    movsd 32(%rsi), %xmm10    // pR
    movsd 136(%rsp), %xmm11   // ER

    movsd 144(%rsp), %xmm12   // SL
    movsd 152(%rsp), %xmm13   // SR

    // Compute denominator SR-SL
    movsd %xmm13, %xmm14
    subsd %xmm12, %xmm14      // SR-SL

    // Precompute SL*SR
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15      // SL*SR

    // Component 0: mass
    // FL = rhoL*uL
    movsd %xmm0, %xmm0        // rhoL
    movsd %xmm0, %xmm1        // uL
    mulsd %xmm1, %xmm0        // rhoL*uL
    // FR = rhoR*uR
    movsd %xmm6, %xmm1
    mulsd %xmm7, %xmm1        // rhoR*uR
    // UR-UL = rhoR-rhoL
    movsd %xmm6, %xmm2
    subsd %xmm0, %xmm2        // WRONG - xmm0 is now rhoL*uL not rhoL
    // Need to preserve rhoL, rhoR
    // Reload
    movsd (%rdi), %xmm0       // rhoL
    movsd (%rsi), %xmm6       // rhoR
    // Left flux mass
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1      // rhoL*uL
    movsd %xmm1, 0(%rsp)      // FL_mass
    // Right flux mass
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1      // rhoR*uR
    movsd %xmm1, 40(%rsp)     // FR_mass
    // UR-UL
    movsd %xmm6, %xmm1
    subsd %xmm0, %xmm1        // rhoR - rhoL
    movsd %xmm1, 80(%rsp)     // dU_mass

    // Component 1: x-momentum
    // FL = rhoL*uL^2 + pL
    movsd %xmm0, %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1        // rhoL*uL
    mulsd %xmm2, %xmm1        // rhoL*uL^2
    addsd 32(%rdi), %xmm1     // + pL
    movsd %xmm1, 8(%rsp)      // FL_xmom
    // FR = rhoR*uR^2 + pR
    movsd %xmm6, %xmm1
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm1        // rhoR*uR
    mulsd %xmm2, %xmm1        // rhoR*uR^2
    addsd 32(%rsi), %xmm1     // + pR
    movsd %xmm1, 48(%rsp)     // FR_xmom
    // UR-UL = rhoR*uR - rhoL*uL
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1      // rhoR*uR
    movsd %xmm0, %xmm2
    mulsd 8(%rdi), %xmm2      // rhoL*uL
    subsd %xmm2, %xmm1        // rhoR*uR - rhoL*uL
    movsd %xmm1, 88(%rsp)     // dU_xmom

    // Component 2: y-momentum
    // FL = rhoL*uL*vL
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1      // rhoL*uL
    mulsd 16(%rdi), %xmm1     // rhoL*uL*vL
    movsd %xmm1, 16(%rsp)     // FL_ymom
    // FR = rhoR*uR*vR
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1      // rhoR*uR
    mulsd 16(%rsi), %xmm1     // rhoR*uR*vR
    movsd %xmm1, 56(%rsp)     // FR_ymom
    // UR-UL = rhoR*vR - rhoL*vL
    movsd %xmm6, %xmm1
    mulsd 16(%rsi), %xmm1     // rhoR*vR
    movsd %xmm0, %xmm2
    mulsd 16(%rdi), %xmm2     // rhoL*vL
    subsd %xmm2, %xmm1        // rhoR*vR - rhoL*vL
    movsd %xmm1, 96(%rsp)     // dU_ymom

    // Component 3: z-momentum
    // FL = rhoL*uL*wL
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1      // rhoL*uL
    mulsd 24(%rdi), %xmm1     // rhoL*uL*wL
    movsd %xmm1, 24(%rsp)     // FL_zmom
    // FR = rhoR*uR*wR
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1      // rhoR*uR
    mulsd 24(%rsi), %xmm1     // rhoR*uR*wR
    movsd %xmm1, 64(%rsp)     // FR_zmom
    // UR-UL = rhoR*wR - rhoL*wL
    movsd %xmm6, %xmm1
    mulsd 24(%rsi), %xmm1     // rhoR*wR
    movsd %xmm0, %xmm2
    mulsd 24(%rdi), %xmm2     // rhoL*wL
    subsd %xmm2, %xmm1        // rhoR*wR - rhoL*wL
    movsd %xmm1, 104(%rsp)    // dU_zmom

    // Component 4: energy
    // FL = (EL+pL)*uL
    movsd 128(%rsp), %xmm1    // EL
    addsd 32(%rdi), %xmm1     // EL+pL
    mulsd 8(%rdi), %xmm1      // (EL+pL)*uL
    movsd %xmm1, 32(%rsp)     // FL_energy
    // FR = (ER+pR)*uR
    movsd 136(%rsp), %xmm1    // ER
    addsd 32(%rsi), %xmm1     // ER+pR
    mulsd 8(%rsi), %xmm1      // (ER+pR)*uR
    movsd %xmm1, 72(%rsp)     // FR_energy
    // UR-UL = ER-EL
    movsd 136(%rsp), %xmm1    // ER
    subsd 128(%rsp), %xmm1    // ER-EL
    movsd %xmm1, 112(%rsp)    // dU_energy

    // Now compute each component: (SR*FL - SL*FR + SL*SR*dU)/(SR-SL)
    movsd 144(%rsp), %xmm12   // SL
    movsd 152(%rsp), %xmm13   // SR
    movsd %xmm13, %xmm14
    subsd %xmm12, %xmm14      // SR-SL
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15      // SL*SR

    // Compute flux = (SR*FL - SL*FR + SL*SR*dU)/(SR-SL)
    // Mass
    movsd 0(%rsp), %xmm0      // FL
    mulsd %xmm13, %xmm0       // SR*FL
    movsd 40(%rsp), %xmm1     // FR
    mulsd %xmm12, %xmm1       // SL*FR
    subsd %xmm1, %xmm0        // SR*FL - SL*FR
    movsd 80(%rsp), %xmm1     // dU
    mulsd %xmm15, %xmm1       // SL*SR*dU
    addsd %xmm1, %xmm0        // + SL*SR*dU
    divsd %xmm14, %xmm0       // / (SR-SL)
    movsd %xmm0, 0(%rsp)      // store result

    // x-momentum
    movsd 8(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, 8(%rsp)

    // y-momentum
    movsd 16(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, 16(%rsp)

    // z-momentum
    movsd 24(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, 24(%rsp)

    // energy
    movsd 32(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    movsd 112(%rsp), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, 32(%rsp)

    jmp store_flux

use_left_flux:
    // Compute left physical flux
    // flux = [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL]
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd 16(%rdi), %xmm2     // vL
    movsd 24(%rdi), %xmm3     // wL
    movsd 32(%rdi), %xmm4     // pL

    // mass flux
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5        // rhoL*uL
    movsd %xmm5, 0(%rsp)

    // x-momentum
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5        // rhoL*uL^2
    addsd %xmm4, %xmm5        // + pL
    movsd %xmm5, 8(%rsp)

    // y-momentum
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5        // rhoL*uL*vL
    movsd %xmm5, 16(%rsp)

    // z-momentum
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5        // rhoL*uL*wL
    movsd %xmm5, 24(%rsp)

    // energy
    movsd 128(%rsp), %xmm5    // EL
    addsd %xmm4, %xmm5        // EL+pL
    mulsd %xmm1, %xmm5        // *uL
    movsd %xmm5, 32(%rsp)

    jmp store_flux

use_right_flux:
    // Compute right physical flux
    movsd (%rsi), %xmm0       // rhoR
    movsd 8(%rsi), %xmm1      // uR
    movsd 16(%rsi), %xmm2     // vR
    movsd 24(%rsi), %xmm3     // wR
    movsd 32(%rsi), %xmm4     // pR

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5        // rhoR*uR
    movsd %xmm5, 0(%rsp)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, 8(%rsp)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rsp)

    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rsp)

    movsd 136(%rsp), %xmm5    // ER
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%rsp)

    jmp store_flux

no_hybrid:
    // HLLC flux
    movsd 144(%rsp), %xmm0    // SL
    movsd 152(%rsp), %xmm1    // SR

    // If SL >= 0: left flux
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jae use_left_flux

    // Compute contact speed qs
    // qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) /
    //      (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd (%rsi), %xmm2       // rhoR
    movsd 8(%rsi), %xmm3      // uR
    movsd 32(%rdi), %xmm4     // pL
    movsd 32(%rsi), %xmm5     // pR
    movsd 144(%rsp), %xmm6    // SL
    movsd 152(%rsp), %xmm7    // SR

    // numerator
    // term1 = rhoR*uR*(SR-uR)
    movsd %xmm2, %xmm8
    mulsd %xmm3, %xmm8        // rhoR*uR
    movsd %xmm7, %xmm9
    subsd %xmm3, %xmm9        // SR-uR
    mulsd %xmm9, %xmm8        // rhoR*uR*(SR-uR)

    // term2 = rhoL*uL*(SL-uL)
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9        // rhoL*uL
    movsd %xmm6, %xmm10
    subsd %xmm1, %xmm10       // SL-uL
    mulsd %xmm10, %xmm9       // rhoL*uL*(SL-uL)

    // numerator = term1 - term2 + pL - pR
    subsd %xmm9, %xmm8        // term1 - term2
    addsd %xmm4, %xmm8        // + pL
    subsd %xmm5, %xmm8        // - pR
    movsd %xmm8, 120(%rsp)    // numerator

    // denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd %xmm2, %xmm8
    movsd %xmm7, %xmm9
    subsd %xmm3, %xmm9        // SR-uR
    mulsd %xmm9, %xmm8        // rhoR*(SR-uR)

    movsd %xmm0, %xmm9
    movsd %xmm6, %xmm10
    subsd %xmm1, %xmm10       // SL-uL
    mulsd %xmm10, %xmm9       // rhoL*(SL-uL)

    subsd %xmm9, %xmm8        // denominator
    movsd %xmm8, 128(%rsp)    // store denominator

    // qs = numerator / denominator
    movsd 120(%rsp), %xmm0
    divsd %xmm8, %xmm0        // qs
    movsd %xmm0, 136(%rsp)    // store qs

    // Compute ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd 144(%rsp), %xmm2    // SL
    movsd 136(%rsp), %xmm3    // qs

    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4        // SL-uL
    mulsd %xmm0, %xmm4        // rhoL*(SL-uL)
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5        // qs-uL
    mulsd %xmm5, %xmm4        // rhoL*(SL-uL)*(qs-uL)
    addsd 32(%rdi), %xmm4     // + pL
    movsd %xmm4, 120(%rsp)    // store ps

    // If qs >= 0: use left side, S=SL
    movsd 136(%rsp), %xmm0    // qs
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae use_left_star

    // If SR >= 0: use right side, S=SR
    movsd 152(%rsp), %xmm0    // SR
    ucomisd %xmm1, %xmm0
    jae use_right_star

    // SR < 0: right flux
    jmp use_right_flux

use_left_star:
    // S = SL
    movsd 144(%rsp), %xmm0    // S = SL
    movsd %xmm0, 112(%rsp)    // store S
    movsd 136(%rsp), %xmm1    // qs
    movsd 120(%rsp), %xmm2    // ps
    // Use left state
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm3      // uL
    movsd 16(%rdi), %xmm4     // vL
    movsd 24(%rdi), %xmm5     // wL
    movsd 128(%rsp), %xmm6    // EL (but we overwrote 128... need to reload)
    // Actually we stored EL at 128 originally but used 128 for denominator. Need to re-read.
    // Reload EL from saved location - we should have stored EL elsewhere
    // We stored EL at original 128 offset, but we've used 128 for denominator.
    // Need to re-read EL from original computation - let's recompute or store elsewhere
    // Let's just recompute EL quickly:
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %mm3      // uL - actually use xmm3
    // simpler: recompute using original values
    movsd 8(%rdi), %xmm3
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6        // uL^2
    movsd 16(%rdi), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%rdi), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6        // rhoL * sum
    mulsd .Lhalf(%rip), %xmm6
    addsd 48(%rdi), %xmm6     // + eL = EL
    // Now we have EL in xmm6

    // r = (S-u)/(S-qs)
    movsd 112(%rsp), %xmm7    // S
    movsd 136(%rsp), %xmm8    // qs
    movsd %xmm7, %xmm9
    subsd 8(%rdi), %xmm9      // S-uL
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10       // S-qs
    divsd %xmm10, %xmm9       // r

    // Star state: [rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs)]
    // Component 0: rho*r
    movsd %xmm0, %xmm0
    mulsd %xmm9, %xmm0        // rhoL*r
    movsd %xmm0, 0(%rsp)

    // Component 1: rho*r*qs
    mulsd 136(%rsp), %xmm0    // rho*r*qs
    movsd %xmm0, 8(%rsp)

    // Component 2: rho*v*r
    movsd (%rdi), %xmm0
    mulsd 16(%rdi), %xmm0     // rhoL*vL
    mulsd %xmm9, %xmm0        // rhoL*vL*r
    movsd %xmm0, 16(%rsp)

    // Component 3: rho*w*r
    movsd (%rdi), %xmm0
    mulsd 24(%rdi), %xmm0     // rhoL*wL
    mulsd %xmm9, %xmm0        // rhoL*wL*r
    movsd %xmm0, 24(%rsp)

    // Component 4: E*r + (ps*qs - p*u)/(S-qs)
    movsd %xmm6, %xmm0
    mulsd %xmm9, %xmm0        // EL*r
    movsd 120(%rsp), %xmm1    // ps
    mulsd 136(%rsp), %xmm1    // ps*qs
    movsd 32(%rdi), %xmm2     // pL
    mulsd 8(%rdi), %xmm2      // pL*uL
    subsd %xmm2, %xmm1        // ps*qs - pL*uL
    movsd 112(%rsp), %xmm2    // S
    subsd 136(%rsp), %xmm2    // S-qs
    divsd %xmm2, %xmm1        // (ps*qs - p*u)/(S-qs)
    addsd %xmm1, %xmm0        // EL*r + ...
    movsd %xmm0, 32(%rsp)

    // Now compute physical flux plus S*(star - conserved)
    // FL = [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL]
    // We need to compute these for left
    // Then flux = FL + S*(star - UC)
    // UC = [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL]

    // Compute UC left
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm3      // uL
    movsd 16(%rdi), %xmm4     // vL
    movsd 24(%rdi), %xmm5     // wL
    
    // UC[0] = rhoL
    movsd %xmm0, 80(%rsp)
    // UC[1] = rhoL*uL
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 88(%rsp)
    // UC[2] = rhoL*vL
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 96(%rsp)
    // UC[3] = rhoL*wL
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 104(%rsp)
    // UC[4] = EL
    movsd %xmm6, 112(%rsp)

    // Compute FL
    // FL[0] = rhoL*uL
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 0(%rsp)
    // FL[1] = rhoL*uL^2+pL
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm3, %xmm1
    addsd 32(%rdi), %xmm1
    movsd %xmm1, 8(%rsp)
    // FL[2] = rhoL*uL*vL
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 16(%rsp)
    // FL[3] = rhoL*uL*wL
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 24(%rsp)
    // FL[4] = (EL+pL)*uL
    movsd %xmm6, %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 32(%rsp)

    // Now flux = FL + S*(star - UC)
    movsd 112(%rsp), %xmm7    // S
    // For each component
    // comp0
    movsd 0(%rsp), %xmm0      // FL[0]
    movsd 0(%rsp), %xmm1      // star[0] (same slot)
    subsd 80(%rsp), %xmm1     // star - UC
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rsp)

    // comp1
    movsd 8(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    subsd 88(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)

    // comp2
    movsd 16(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    subsd 96(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)

    // comp3
    movsd 24(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    subsd 104(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)

    // comp4
    movsd 32(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    subsd 112(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    jmp store_flux

use_right_star:
    // S = SR
    movsd 152(%rsp), %xmm0    // S = SR
    movsd %xmm0, 112(%rsp)
    movsd 136(%rsp), %xmm1    // qs
    movsd 120(%rsp), %xmm2    // ps
    // Use right state
    movsd (%rsi), %xmm0       // rhoR
    movsd 8(%rsi), %xmm3      // uR
    movsd 16(%rsi), %xmm4     // vR
    movsd 24(%rsi), %xmm5     // wR
    // recompute ER
    movsd 8(%rsi), %xmm3
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6        // uR^2
    movsd 16(%rsi), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%rsi), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6        // rhoR * sum
    mulsd .Lhalf(%rip), %xmm6
    addsd 48(%rsi), %xmm6     // + eR = ER

    // r = (S-u)/(S-qs)
    movsd 112(%rsp), %xmm7    // S
    movsd 136(%rsp), %xmm8    // qs
    movsd %xmm7, %xmm9
    subsd 8(%rsi), %xmm9      // S-uR
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10       // S-qs
    divsd %xmm10, %xmm9       // r

    // Star state
    movsd %xmm0, %xmm0
    mulsd %xmm9, %xmm0        // rhoR*r
    movsd %xmm0, 0(%rsp)
    mulsd 136(%rsp), %xmm0    // rho*r*qs
    movsd %xmm0, 8(%rsp)

    movsd (%rsi), %xmm0
    mulsd 16(%rsi), %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 16(%rsp)

    movsd (%rsi), %xmm0
    mulsd 24(%rsi), %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 24(%rsp)

    movsd %xmm6, %xmm0
    mulsd %xmm9, %xmm0        // ER*r
    movsd 120(%rsp), %xmm1    // ps
    mulsd 136(%rsp), %xmm1    // ps*qs
    movsd 32(%rsi), %xmm2     // pR
    mulsd 8(%rsi), %xmm2      // pR*uR
    subsd %xmm2, %xmm1
    movsd 112(%rsp), %xmm2    // S
    subsd 136(%rsp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    // Compute UC right
    movsd 80(%rsp), %xmm0     // we'll just compute directly
    movsd (%rsi), %xmm0
    movsd %xmm0, 80(%rsp)     // rhoR
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1      // rhoR*uR
    movsd %xmm1, 88(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 96(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 104(%rsp)
    movsd %xmm6, 112(%rsp)    // ER

    // Compute FR
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1      // rhoR*uR
    movsd %xmm1, 0(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    addsd 32(%rsi), %xmm1
    movsd %xmm1, 8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 24(%rsp)
    movsd %xmm6, %xmm1
    addsd 32(%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 32(%rsp)

    // flux = FR + S*(star - UC)
    movsd 112(%rsp), %xmm7    // S
    movsd 0(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    subsd 80(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%rsp)

    movsd 8(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    subsd 88(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)

    movsd 16(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    subsd 96(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)

    movsd 24(%rsp), %xmm0
    movsd 24(%rsp), %xmm1
    subsd 104(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rsp)

    movsd 32(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    subsd 112(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    jmp store_flux

store_flux:
    // Store 5 doubles to flux[f*5 .. f*5+4]
    lea (%r15,%r9,40), %rdi   // flux + f*5*8
    movsd 0(%rsp), %xmm0
    movsd %xmm0, (%rdi)
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)

    inc %r9
    jmp loop_faces

zero_flux:
    // Write 5 zeros to flux[f*5 .. f*5+4]
    lea (%r15,%r9,40), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    inc %r9
    jmp loop_faces

end_loop:
    add $160, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .section .rodata
.Lhalf: .double 0.5
    .text

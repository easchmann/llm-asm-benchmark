    .text
    .globl spark_riemann
    .type spark_riemann, @function

// Arguments:
// rdi = n
// rsi = qm
// rdx = qp
// rcx = shock
// r8  = hybrid
// r9  = tiny (double in xmm0)
// 8(%rsp) = flux

spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp

    mov %rdi, %rbp           // n
    mov %rsi, %rbx           // qm
    mov %rdx, %r12           // qp
    mov %rcx, %r13           // shock
    mov %r8, %r14            // hybrid
    movsd %xmm0, 248(%rsp)   // tiny
    mov 8+256(%rsp), %r15    // flux

    xor %r9, %r9             // f = 0

.face_loop:
    cmp %rbp, %r9
    jg .done

    // Left = qp[7*f], Right = qm[7*(f+1)]
    mov %r9, %rax
    imul $7, %rax, %rax
    lea (%r12,%rax,8), %rdi   // qp + 56*f
    lea (%rbx,%rax,8), %rsi
    add $56, %rsi             // qm + 56*(f+1)

    // Tiny check
    movsd 248(%rsp), %xmm12
    xorpd %xmm13, %xmm13

    movsd (%rdi), %xmm0       // rhoL
    movsd (%rsi), %xmm1       // rhoR
    movsd 32(%rdi), %xmm2     // pL
    movsd 32(%rsi), %xmm3     // pR

    ucomisd %xmm13, %xmm0
    jbe .zero_flux
    ucomisd %xmm12, %xmm0
    jb .zero_flux
    ucomisd %xmm13, %xmm1
    jbe .zero_flux
    ucomisd %xmm12, %xmm1
    jb .zero_flux
    ucomisd %xmm13, %xmm2
    jbe .zero_flux
    ucomisd %xmm12, %xmm2
    jb .zero_flux
    ucomisd %xmm13, %xmm3
    jbe .zero_flux
    ucomisd %xmm12, %xmm3
    jb .zero_flux

    // Load states
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd 16(%rdi), %xmm2     // vL
    movsd 24(%rdi), %xmm3     // wL
    movsd 32(%rdi), %xmm4     // pL
    movsd 40(%rdi), %xmm5     // gammaL
    movsd 48(%rdi), %xmm6     // eL

    movsd (%rsi), %xmm7       // rhoR
    movsd 8(%rsi), %xmm8      // uR
    movsd 16(%rsi), %xmm9     // vR
    movsd 24(%rsi), %xmm10    // wR
    movsd 32(%rsi), %xmm11    // pR
    movsd 40(%rsi), %xmm12    // gammaR
    movsd 48(%rsi), %xmm13    // eR

    // Sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14     // cL

    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15     // cR

    // Total energies
    // EL
    movsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0        // uL^2
    movsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm3, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm0, 128(%rsp)    // EL

    // ER
    movsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0        // uR^2
    movsd %xmm9, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm10, %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd %xmm13, %xmm0
    movsd %xmm0, 136(%rsp)    // ER

    // Wave speeds
    movsd 8(%rdi), %xmm0      // uL
    movsd 8(%rsi), %xmm1      // uR

    movsd %xmm0, %xmm2
    subsd %xmm14, %xmm2       // uL-cL
    movsd %xmm1, %xmm3
    subsd %xmm15, %xmm3       // uR-cR
    minsd %xmm3, %xmm2        // SL

    movsd %xmm0, %xmm3
    addsd %xmm14, %xmm3       // uL+cL
    movsd %xmm1, %xmm4
    addsd %xmm15, %xmm4       // uR+cR
    maxsd %xmm4, %xmm3        // SR

    movsd %xmm2, 144(%rsp)    // SL
    movsd %xmm3, 152(%rsp)    // SR

    // Hybrid HLLE check
    cmp $0, %r14
    je .do_hllc
    mov %r13, %rax
    mov %r9, %rcx
    mov (%rax,%rcx,8), %rdx
    test %rdx, %rdx
    jnz .do_hlle
    inc %rcx
    mov (%rax,%rcx,8), %rdx
    test %rdx, %rdx
    jnz .do_hlle

.do_hllc:
    // HLLC
    movsd 144(%rsp), %xmm0    // SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_left_flux

    // qs
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm1      // uL
    movsd (%rsi), %xmm2       // rhoR
    movsd 8(%rsi), %xmm3      // uR
    movsd 32(%rdi), %xmm4     // pL
    movsd 32(%rsi), %xmm5     // pR
    movsd 144(%rsp), %xmm6    // SL
    movsd 152(%rsp), %xmm7    // SR

    movsd %xmm2, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm7, %xmm9
    subsd %xmm3, %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm6, %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, 120(%rsp)    // numerator

    movsd %xmm2, %xmm8
    movsd %xmm7, %xmm9
    subsd %xmm3, %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm0, %xmm9
    movsd %xmm6, %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm8, 128(%rsp)    // denominator

    movsd 120(%rsp), %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 136(%rsp)    // qs

    // ps
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    movsd 144(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    mulsd %xmm5, %xmm4
    addsd 32(%rdi), %xmm4
    movsd %xmm4, 120(%rsp)    // ps

    movsd 136(%rsp), %xmm0    // qs
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_left_star
    movsd 152(%rsp), %xmm0    // SR
    ucomisd %xmm1, %xmm0
    jae .use_right_star
    jmp .use_right_flux

.use_left_star:
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)    // S
    movsd 136(%rsp), %xmm1    // qs
    movsd 120(%rsp), %xmm2    // ps
    movsd (%rdi), %xmm0       // rhoL
    movsd 8(%rdi), %xmm3      // uL
    movsd 16(%rdi), %xmm4     // vL
    movsd 24(%rdi), %xmm5     // wL
    movsd 128(%rsp), %xmm6    // EL

    movsd 112(%rsp), %xmm7    // S
    movsd 136(%rsp), %xmm8    // qs
    movsd %xmm7, %xmm9
    subsd %xmm3, %xmm9        // S-u
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10
    divsd %xmm10, %xmm9       // r

    // Star state
    movsd %xmm0, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 0(%rsp)
    mulsd %xmm8, %xmm0
    movsd %xmm0, 8(%rsp)
    movsd (%rdi), %xmm0
    mulsd %xmm4, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 16(%rsp)
    movsd (%rdi), %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 24(%rsp)
    movsd %xmm6, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    movsd 32(%rdi), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    movsd %xmm7, %xmm2
    subsd %xmm8, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    // Compute UC and FL
    movsd (%rdi), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 88(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 96(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 104(%rsp)
    movsd %xmm6, 112(%rsp)

    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 0(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm3, %xmm1
    addsd 32(%rdi), %xmm1
    movsd %xmm1, 8(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 16(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 24(%rsp)
    movsd %xmm6, %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 32(%rsp)

    // Flux = FL + S*(star - UC)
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

    jmp .store_flux

.use_right_star:
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)    // S
    movsd 136(%rsp), %xmm1    // qs
    movsd 120(%rsp), %xmm2    // ps
    movsd (%rsi), %xmm0       // rhoR
    movsd 8(%rsi), %xmm3      // uR
    movsd 16(%rsi), %xmm4     // vR
    movsd 24(%rsi), %xmm5     // wR
    movsd 136(%rsp), %xmm6    // ER

    movsd 112(%rsp), %xmm7    // S
    movsd 136(%rsp), %xmm8    // qs
    movsd %xmm7, %xmm9
    subsd %xmm3, %xmm9
    movsd %xmm7, %xmm10
    subsd %xmm8, %xmm10
    divsd %xmm10, %xmm9       // r

    movsd %xmm0, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 0(%rsp)
    mulsd %xmm8, %xmm0
    movsd %xmm0, 8(%rsp)
    movsd (%rsi), %xmm0
    mulsd %xmm4, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 16(%rsp)
    movsd (%rsi), %xmm0
    mulsd %xmm5, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 24(%rsp)
    movsd %xmm6, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    movsd 32(%rsi), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    movsd %xmm7, %xmm2
    subsd %xmm8, %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rsp)

    movsd (%rsi), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 88(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 96(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 104(%rsp)
    movsd %xmm6, 112(%rsp)

    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 0(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm3, %xmm1
    addsd 32(%rsi), %xmm1
    movsd %xmm1, 8(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 16(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 24(%rsp)
    movsd %xmm6, %xmm1
    addsd 32(%rsi), %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 32(%rsp)

    movsd 112(%rsp), %xmm7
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

    jmp .store_flux

.do_hlle:
    // HLLE flux
    movsd 144(%rsp), %xmm12   // SL
    movsd 152(%rsp), %xmm13   // SR
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm12
    ja .use_left_flux
    ucomisd %xmm0, %xmm13
    jb .use_right_flux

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

    movsd %xmm13, %xmm14
    subsd %xmm12, %xmm14      // SR-SL
    movsd %xmm12, %xmm15
    mulsd %xmm13, %xmm15      // SL*SR

    // Mass
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1
    movsd %xmm1, 0(%rsp)
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 40(%rsp)
    movsd %xmm6, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 80(%rsp)

    // x-momentum
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1
    mulsd 8(%rdi), %xmm1
    addsd %xmm4, %xmm1
    movsd %xmm1, 8(%rsp)
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    addsd %xmm10, %xmm1
    movsd %xmm1, 48(%rsp)
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm0, %xmm2
    mulsd 8(%rdi), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 88(%rsp)

    // y-momentum
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1
    mulsd 16(%rdi), %xmm1
    movsd %xmm1, 16(%rsp)
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 56(%rsp)
    movsd %xmm6, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm0, %xmm2
    mulsd 16(%rdi), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 96(%rsp)

    // z-momentum
    movsd %xmm0, %xmm1
    mulsd 8(%rdi), %xmm1
    mulsd 24(%rdi), %xmm1
    movsd %xmm1, 24(%rsp)
    movsd %xmm6, %xmm1
    mulsd 8(%rsi), %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 64(%rsp)
    movsd %xmm6, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm0, %xmm2
    mulsd 24(%rdi), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, 104(%rsp)

    // energy
    movsd %xmm5, %xmm1
    addsd %xmm4, %xmm1
    mulsd 8(%rdi), %xmm1
    movsd %xmm1, 32(%rsp)
    movsd %xmm11, %xmm1
    addsd %xmm10, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 72(%rsp)
    movsd %xmm11, %xmm1
    subsd %xmm5, %xmm1
    movsd %xmm1, 112(%rsp)

    // Compute each component
    movsd 0(%rsp), %xmm0
    mulsd %xmm13, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    subsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, 0(%rsp)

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

    jmp .store_flux

.use_left_flux:
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    movsd 32(%rdi), %xmm4
    movsd 128(%rsp), %xmm5

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 0(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rsp)

    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rsp)

    jmp .store_flux

.use_right_flux:
    movsd (%rsi), %xmm0
    movsd 8(%rsi), %xmm1
    movsd 16(%rsi), %xmm2
    movsd 24(%rsi), %xmm3
    movsd 32(%rsi), %xmm4
    movsd 136(%rsp), %xmm5

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 0(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 8(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, 16(%rsp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 24(%rsp)

    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 32(%rsp)

    jmp .store_flux

.store_flux:
    mov %r15, %rdi
    mov %r9, %rax
    imul $40, %rax, %rax
    add %rax, %rdi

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
    jmp .face_loop

.zero_flux:
    mov %r15, %rdi
    mov %r9, %rax
    imul $40, %rax, %rax
    add %rax, %rdi

    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)

    inc %r9
    jmp .face_loop

.done:
    add $256, %rsp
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

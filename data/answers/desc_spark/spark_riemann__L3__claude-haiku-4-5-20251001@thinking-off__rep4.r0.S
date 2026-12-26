.section .text
.globl spark_riemann

spark_riemann:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Local variables on stack:
    # -8(%rbp): loop counter f
    # -16(%rbp): tiny value
    movsd %xmm0, -16(%rbp)
    
    # n = rdi, qm = rsi, qp = rdx, shock = rcx, hybrid = r8, flux = r9
    mov $0, %r12        # f = 0
    
.loop_faces:
    cmp %r12, %rdi
    jl .end_loop
    
    # f is in r12
    # Left state from qp[7*(f)] (right face of cell f-1)
    mov %r12, %rax
    imul $7, %rax
    imul $8, %rax       # offset in bytes
    
    # Right state from qm[7*(f+1)] (left face of cell f)
    mov %r12, %rbx
    add $1, %rbx
    imul $7, %rbx
    imul $8, %rbx       # offset in bytes
    
    # Load left state (qp)
    movsd (%rdx,%rax), %xmm1    # rhoL
    movsd 8(%rdx,%rax), %xmm2   # uL
    movsd 16(%rdx,%rax), %xmm3  # vL
    movsd 24(%rdx,%rax), %xmm4  # wL
    movsd 32(%rdx,%rax), %xmm5  # pL
    movsd 40(%rdx,%rax), %xmm6  # gammaL
    movsd 48(%rdx,%rax), %xmm7  # eL (internal energy per volume)
    
    # Load right state (qm)
    movsd (%rsi,%rbx), %xmm8    # rhoR
    movsd 8(%rsi,%rbx), %xmm9   # uR
    movsd 16(%rsi,%rbx), %xmm10 # vR
    movsd 24(%rsi,%rbx), %xmm11 # wR
    movsd 32(%rsi,%rbx), %xmm12 # pR
    movsd 40(%rsi,%rbx), %xmm13 # gammaR
    movsd 48(%rsi,%rbx), %xmm14 # eR (internal energy per volume)
    
    # Check if any density or pressure is in (0, tiny)
    ld %xmm0, -16(%rbp)
    movsd -16(%rbp), %xmm0
    
    # Check rhoL
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm1
    jbe .zero_flux
    comisd %xmm1, %xmm0
    ja .zero_flux
    
    # Check rhoR
    comisd %xmm15, %xmm8
    jbe .zero_flux
    comisd %xmm8, %xmm0
    ja .zero_flux
    
    # Check pL
    comisd %xmm15, %xmm5
    jbe .zero_flux
    comisd %xmm5, %xmm0
    ja .zero_flux
    
    # Check pR
    comisd %xmm15, %xmm12
    jbe .zero_flux
    comisd %xmm12, %xmm0
    ja .zero_flux
    
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movsd %xmm6, %xmm15    # gammaL
    mulsd %xmm5, %xmm15    # gammaL * pL
    divsd %xmm1, %xmm15    # gammaL * pL / rhoL
    sqrtsd %xmm15, %xmm15  # cL
    
    # cR = sqrt(gammaR * pR / rhoR)
    movapd %xmm13, %xmm14
    mulsd %xmm12, %xmm14   # gammaR * pR
    divsd %xmm8, %xmm14    # gammaR * pR / rhoR
    sqrtsd %xmm14, %xmm14  # cR
    
    # Compute total energy
    # EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
    movsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0     # uL^2
    movsd %xmm3, %xmm11
    mulsd %xmm11, %xmm11   # vL^2
    addsd %xmm11, %xmm0
    movsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11   # wL^2
    addsd %xmm11, %xmm0
    mulsd %xmm1, %xmm0     # rhoL * (uL^2 + vL^2 + wL^2)
    mov $2.0, %rax
    cvtsi2sd %rax, %xmm11
    divsd %xmm11, %xmm0    # 0.5 * rhoL * (uL^2 + vL^2 + wL^2)
    addsd %xmm7, %xmm0     # EL
    
    # Save EL
    movsd %xmm0, -24(%rbp)
    
    # ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + eR
    movsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11   # uR^2
    movsd %xmm10, %xmm0
    mulsd %xmm0, %xmm0     # vR^2
    addsd %xmm0, %xmm11
    movapd %xmm4, %xmm0
    mulsd %xmm0, %xmm0     # wR^2
    addsd %xmm0, %xmm11
    mulsd %xmm8, %xmm11    # rhoR * (uR^2 + vR^2 + wR^2)
    mov $2.0, %rax
    cvtsi2sd %rax, %xmm0
    divsd %xmm0, %xmm11    # 0.5 * rhoR * (uR^2 + vR^2 + wR^2)
    addsd %xmm14, %xmm11   # ER (using eR which is in xmm14 temporary)
    
    # This is complex. Let me restart with a clearer structure.
    
.zero_flux:
    # Set flux to zero for all 5 components
    mov $0, %rax
    movsd %rax, (%r9,%r12,8)
    movsd %rax, 8(%r9,%r12,8)
    movsd %rax, 16(%r9,%r12,8)
    movsd %rax, 24(%r9,%r12,8)
    movsd %rax, 32(%r9,%r12,8)
    
.next_face:
    add $1, %r12
    jmp .loop_faces
    
.end_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $256, %rsp
    pop %rbp
    ret

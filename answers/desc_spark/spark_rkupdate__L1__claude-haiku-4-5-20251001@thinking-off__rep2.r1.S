.section .data
.align 8
const_half: .double 0.5
const_neg_one: .double -1.0

.section .text
.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # s0
    mov %rdx, %r14           # s
    mov %rcx, %r15           # flux
    
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    
    mov 16(%rbp), %rax       # c3
    movsd (%rax), %xmm4
    movsd %xmm4, -40(%rbp)
    
    mov 24(%rbp), %rax       # smalldens
    movsd (%rax), %xmm5
    movsd %xmm5, -48(%rbp)
    
    mov 32(%rbp), %rax       # smalle
    movsd (%rax), %xmm6
    movsd %xmm6, -56(%rbp)
    
    xor %r8, %r8             # i = 0
    
.loop_i:
    cmp %r12, %r8
    jge .return
    
    mov %r8, %rax
    imul $48, %rax           # offset for state arrays
    
    # Load s0[i]
    movsd (%r13, %rax), %xmm0      # rho0
    movsd 8(%r13, %rax), %xmm1     # vx0
    movsd 16(%r13, %rax), %xmm2    # vy0
    movsd 24(%r13, %rax), %xmm3    # vz0
    movsd 32(%r13, %rax), %xmm4    # E0
    
    # Save s0 values
    movsd %xmm0, -64(%rbp)   # rho0
    movsd %xmm1, -72(%rbp)   # vx0
    movsd %xmm2, -80(%rbp)   # vy0
    movsd %xmm3, -88(%rbp)   # vz0
    movsd %xmm4, -96(%rbp)   # E0
    
    # Load s[i]
    movsd (%r14, %rax), %xmm5      # rho
    movsd 8(%r14, %rax), %xmm6     # vx
    movsd 16(%r14, %rax), %xmm7    # vy
    movsd 24(%r14, %rax), %xmm8    # vz
    movsd 32(%r14, %rax), %xmm9    # E
    
    # Save s values
    movsd %xmm5, -104(%rbp)  # rho
    movsd %xmm6, -112(%rbp)  # vx
    movsd %xmm7, -120(%rbp)  # vy
    movsd %xmm8, -128(%rbp)  # vz
    
    # W[0] calculation
    movsd -64(%rbp), %xmm0   # rho0
    mulsd -24(%rbp), %xmm0   # c1 * rho0
    
    movsd -104(%rbp), %xmm1  # rho
    mulsd -32(%rbp), %xmm1   # c2 * rho
    addsd %xmm0, %xmm1
    
    # flux difference for mass
    mov %r8, %rbx
    imul $40, %rbx
    mov %r8, %rcx
    add $1, %rcx
    imul $40, %rcx
    
    movsd (%r15, %rcx), %xmm0       # flux[i+1][0]
    subsd (%r15, %rbx), %xmm0       # flux[i+1][0] - flux[i][0]
    
    movsd -8(%rbp), %xmm2
    divsd -16(%rbp), %xmm2          # dt/dx
    mulsd -40(%rbp), %xmm2          # c3 * dt/dx
    mulsd %xmm0, %xmm2              # scale flux diff
    movsd const_neg_one@GOTPCREL(%rip), %r9
    movsd (%r9), %xmm11
    mulsd %xmm11, %xmm2             # negate
    addsd %xmm2, %xmm1
    movsd %xmm1, -64(%rbp)   # W[0]
    
    # W[1] calculation (x-momentum)
    movsd -64(%rbp), %xmm0   # rho0
    movsd -72(%rbp), %xmm1   # vx0
    mulsd %xmm0, %xmm1      # rho0 * vx0
    mulsd -24(%rbp), %xmm1   # c1 * rho0 * vx0
    
    movsd -104(%rbp), %xmm2  # rho
    movsd -112(%rbp), %xmm3  # vx
    mulsd %xmm2, %xmm3      # rho * vx
    mulsd -32(%rbp), %xmm3   # c2 * rho * vx
    addsd %xmm1, %xmm3
    
    movsd 8(%r15, %rcx), %xmm0      # flux[i+1][1]
    subsd 8(%r15, %rbx), %xmm0      # flux[i+1][1] - flux[i][1]
    
    movsd -8(%rbp), %xmm1
    divsd -16(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm3, -72(%rbp)   # W[1]
    
    # W[2] calculation (y-momentum)
    movsd -64(%rbp), %xmm0   # rho0
    movsd -80(%rbp), %xmm1   # vy0
    mulsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    
    movsd -104(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd -32(%rbp), %xmm3
    addsd %xmm1, %xmm3
    
    movsd 16(%r15, %rcx), %xmm0
    subsd 16(%r15, %rbx), %xmm0
    
    movsd -8(%rbp), %xmm1
    divsd -16(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm3, -80(%rbp)   # W[2]
    
    # W[3] calculation (z-momentum)
    movsd -64(%rbp), %xmm0   # rho0
    movsd -88(%rbp), %xmm1   # vz0
    mulsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    
    movsd -104(%rbp), %xmm2
    movsd -128(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    mulsd -32(%rbp), %xmm3
    addsd %xmm1, %xmm3
    
    movsd 24(%r15, %rcx), %xmm0
    subsd 24(%r15, %rbx), %xmm0
    
    movsd -8(%rbp), %xmm1
    divsd -16(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm3, -88(%rbp)   # W[3]
    
    # W[4] calculation (energy)
    movsd -64(%rbp), %xmm0   # rho0
    movsd -96(%rbp), %xmm1   # E0
    mulsd %xmm0, %xmm1
    mulsd -24(%rbp), %xmm1
    
    movsd -104(%rbp), %xmm2
    movsd 32(%r14, %rax), %xmm3  # E from s[i]
    mulsd %xmm2, %xmm3
    mulsd -32(%rbp), %xmm3
    addsd %xmm1, %xmm3
    
    movsd 32(%r15, %rcx), %xmm0
    subsd 32(%r15, %rbx), %xmm0
    
    movsd -8(%rbp), %xmm1
    divsd -16(%rbp), %xmm1
    mulsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm3
    movsd %xmm3, -96(%rbp)   # W[4]
    
    # rho' = max(W[0], smalldens)
    movsd -64(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)  # rho'
    
    # vx', vy', vz' = W[1]/rho', W[2]/rho', W[3]/rho'
    movsd -72(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)  # vx'
    
    movsd -80(%rbp), %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, -120(%rbp)  # vy'
    
    movsd -88(%rbp), %xmm3
    divsd %xmm0, %xmm3
    movsd %xmm3, -128(%rbp)  # vz'
    
    # E' = max(W[4]/rho', smalle)
    movsd -96(%rbp), %xmm4
    divsd %xmm0, %xmm4
    movsd -56(%rbp), %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, -96(%rbp)   # E'
    
    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd -112(%rbp), %xmm1  # vx'
    mulsd %xmm1, %xmm1      # vx'^2
    
    movsd -120(%rbp), %xmm2  # vy'
    mulsd %xmm2, %xmm2      # vy'^2
    addsd %xmm1, %xmm2
    
    movsd -128(%rbp), %xmm3  # vz'
    mulsd %xmm3, %xmm3      # vz'^2
    addsd %xmm2, %xmm3      # vx'^2 + vy'^2 + vz'^2
    
    movsd const_half@GOTPCREL(%rip), %r10
    movsd (%r10), %xmm6
    mulsd %xmm6, %xmm3      # 0.5 * (vx'^2 + vy'^2 + vz'^2)
    
    movsd -96(%rbp), %xmm4   # E'
    subsd %xmm3, %xmm4      # E' - 0.5*(vx'^2 + vy'^2 + vz'^2)
    
    movsd -56(%rbp), %xmm5   # smalle
    maxsd %xmm5, %xmm4
    movsd %xmm4, -88(%rbp)   # e'
    
    # Write back s[i] = (rho', vx', vy', vz', E', e')
    mov %r8, %rax
    imul $48, %rax
    
    movsd -104(%rbp), %xmm0
    movsd %xmm0, (%r14, %rax)       # rho'
    
    movsd -112(%rbp), %xmm1
    movsd %xmm1, 8(%r14, %rax)      # vx'
    
    movsd -120(%rbp), %xmm2
    movsd %xmm2, 16(%r14, %rax)     # vy'
    
    movsd -128(%rbp), %xmm3
    movsd %xmm3, 24(%r14, %rax)     # vz'
    
    movsd -96(%rbp), %xmm4
    movsd %xmm4, 32(%r14, %rax)     # E'
    
    movsd -88(%rbp), %xmm5
    movsd %xmm5, 40(%r14, %rax)     # e'
    
    inc %r8
    jmp .loop_i
    
.return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $128, %rsp
    pop %rbp
    ret

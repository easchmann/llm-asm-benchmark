.globl spark_rkupdate
.text
.align 16

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate 80 bytes for local storage (aligned to 16)
    # We need: u0[5], us[5], u[5] = 15 doubles = 120 bytes
    # Plus some temp space
    sub $128, %rsp
    
    # Ensure 16-byte alignment: after all pushes (48 bytes) and sub, we're at (%rsp) aligned
    # 48 + 128 = 176, which is 16-byte aligned (176/16 = 11)
    
    # Arguments (System V calling convention):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # Stack: 8(%rbp) = return addr, 16(%rbp) = c3, 24(%rbp) = smalldens, 32(%rbp) = smalle
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # s0
    mov %rdx, %r14           # s
    mov %rcx, %r15           # flux
    
    # Save floating point args on stack
    movsd %xmm0, -8(%rbp)    # dt
    movsd %xmm1, -16(%rbp)   # dx
    movsd %xmm2, -24(%rbp)   # c1
    movsd %xmm3, -32(%rbp)   # c2
    
    movsd 16(%rbp), %xmm4
    movsd %xmm4, -40(%rbp)   # c3
    
    movsd 24(%rbp), %xmm4
    movsd %xmm4, -48(%rbp)   # smalldens
    
    movsd 32(%rbp), %xmm4
    movsd %xmm4, -56(%rbp)   # smalle
    
    # Compute r = dt / dx
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   # r
    
    xor %rbx, %rbx           # i = 0
    
.loop:
    cmp %r12, %rbx
    jge .done
    
    # Calculate byte offsets
    mov %rbx, %rax
    imul $48, %rax           # 6*i*8 bytes (6 doubles per cell)
    mov %rbx, %rcx
    imul $40, %rcx           # 5*i*8 bytes (5 flux components per face)
    
    # Address calculations
    lea (%r13, %rax), %r8    # a = s0 + 6*i (byte offset)
    lea (%r14, %rax), %r9    # b = s + 6*i
    lea (%r15, %rcx), %r10   # fl = flux + 5*i
    lea 40(%r10), %r11       # fr = fl + 40 (next face)
    
    # Local variable layout (relative to %rsp):
    # 0-39: u0[5] (5 doubles)
    # 40-79: us[5] (5 doubles)
    # 80-119: u[5] (5 doubles)
    
    # Load a[0..4]
    movsd (%r8), %xmm4       # a[DENS]
    movsd 8(%r8), %xmm5      # a[VELX]
    movsd 16(%r8), %xmm6     # a[VELY]
    movsd 24(%r8), %xmm7     # a[VELZ]
    movsd 32(%r8), %xmm0     # a[ENER]
    
    # Compute u0[0..4]
    movsd %xmm4, (%rsp)      # u0[0] = a[DENS]
    
    movsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 8(%rsp)     # u0[1] = a[DENS]*a[VELX]
    
    movsd %xmm6, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 16(%rsp)    # u0[2] = a[DENS]*a[VELY]
    
    movsd %xmm7, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 24(%rsp)    # u0[3] = a[DENS]*a[VELZ]
    
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 32(%rsp)    # u0[4] = a[DENS]*a[ENER]
    
    # Load b[0..4]
    movsd (%r9), %xmm4       # b[DENS]
    movsd 8(%r9), %xmm5      # b[VELX]
    movsd 16(%r9), %xmm6     # b[VELY]
    movsd 24(%r9), %xmm7     # b[VELZ]
    movsd 32(%r9), %xmm0     # b[ENER]
    
    # Compute us[0..4]
    movsd %xmm4, 40(%rsp)    # us[0] = b[DENS]
    
    movsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 48(%rsp)    # us[1] = b[DENS]*b[VELX]
    
    movsd %xmm6, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 56(%rsp)    # us[2] = b[DENS]*b[VELY]
    
    movsd %xmm7, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 64(%rsp)    # us[3] = b[DENS]*b[VELZ]
    
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 72(%rsp)    # us[4] = b[DENS]*b[ENER]
    
    # Load coefficients
    movsd -24(%rbp), %xmm2   # c1
    movsd -32(%rbp), %xmm3   # c2
    movsd -40(%rbp), %xmm4   # c3
    movsd -64(%rbp), %xmm5   # r
    
    # Compute u[v] for v=0..4
    # u[v] = c1*u0[v] + c2*us[v] + c3*-(r*(fr[v]-fl[v]))
    
    movsd (%r10), %xmm0      # fl[0]
    movsd (%r11), %xmm1      # fr[0]
    subsd %xmm0, %xmm1       # fr[0] - fl[0]
    mulsd %xmm5, %xmm1       # r*(fr[0]-fl[0])
    mulsd %xmm4, %xmm1       # c3*r*(fr[0]-fl[0])
    
    movsd (%rsp), %xmm0      # u0[0]
    mulsd %xmm2, %xmm0       # c1*u0[0]
    movsd 40(%rsp), %xmm6    # us[0]
    mulsd %xmm3, %xmm6       # c2*us[0]
    addsd %xmm6, %xmm0       # c1*u0[0] + c2*us[0]
    subsd %xmm1, %xmm0       # - c3*r*(fr[0]-fl[0])
    movsd %xmm0, 80(%rsp)    # u[0]
    
    # u[1]
    movsd 8(%r10), %xmm0     # fl[1]
    movsd 8(%r11), %xmm1     # fr[1]
    subsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 8(%rsp), %xmm0     # u0[1]
    mulsd %xmm2, %xmm0
    movsd 48(%rsp), %xmm6    # us[1]
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)    # u[1]
    
    # u[2]
    movsd 16(%r10), %xmm0    # fl[2]
    movsd 16(%r11), %xmm1    # fr[2]
    subsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 16(%rsp), %xmm0    # u0[2]
    mulsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm6    # us[2]
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)    # u[2]
    
    # u[3]
    movsd 24(%r10), %xmm0    # fl[3]
    movsd 24(%r11), %xmm1    # fr[3]
    subsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 24(%rsp), %xmm0    # u0[3]
    mulsd %xmm2, %xmm0
    movsd 64(%rsp), %xmm6    # us[3]
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 104(%rsp)   # u[3]
    
    # u[4]
    movsd 32(%r10), %xmm0    # fl[4]
    movsd 32(%r11), %xmm1    # fr[4]
    subsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    
    movsd 32(%rsp), %xmm0    # u0[4]
    mulsd %xmm2, %xmm0
    movsd 72(%rsp), %xmm6    # us[4]
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp)   # u[4]
    
    # rho = max(u[0], smalldens)
    movsd 80(%rsp), %xmm0    # u[0]
    movsd -48(%rbp), %xmm1   # smalldens
    maxsd %xmm1, %xmm0       # max with AVX (if available) or manual comparison
    comisd %xmm1, %xmm0
    jae .rho_ok
    movsd %xmm1, %xmm0
.rho_ok:
    movsd %xmm0, -72(%rbp)   # save rho
    
    # vx = u[1] / rho
    movsd 88(%rsp), %xmm1    # u[1]
    divsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp)   # save vx
    
    # vy = u[2] / rho
    movsd 96(%rsp), %xmm1    # u[2]
    divsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)   # save vy
    
    # vz = u[3] / rho
    movsd 104(%rsp), %xmm1   # u[3]
    divsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)   # save vz
    
    # e = u[4] / rho
    movsd 112(%rsp), %xmm1   # u[4]
    divsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)  # save e
    
    # e = max(e, smalle)
    movsd -56(%rbp), %xmm0   # smalle
    movsd -104(%rbp), %xmm1  # e
    comisd %xmm0, %xmm1
    jae .e_ok
    movsd %xmm0, %xmm1
.e_ok:
    movsd %xmm1, -104(%rbp)  # e updated
    
    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd -80(%rbp), %xmm0   # vx
    mulsd %xmm0, %xmm0       # vx^2
    
    movsd -88(%rbp), %xmm1   # vy
    mulsd %xmm1, %xmm1       # vy^2
    addsd %xmm1, %xmm0
    
    movsd -96(%rbp), %xmm1   # vz
    mulsd %xmm1, %xmm1       # vz^2
    addsd %xmm1, %xmm0       # vx^2 + vy^2 + vz^2
    
    movsd .LC0(%rip), %xmm1  # 0.5
    mulsd %xmm1, %xmm0       # 0.5 * (vx^2 + vy^2 + vz^2)
    
    movsd -104(%rbp), %xmm1  # e
    subsd %xmm0, %xmm1       # ei
    movsd %xmm1, -112(%rbp)  # save ei
    
    # ei = max(ei, smalle)
    movsd -56(%rbp), %xmm0   # smalle
    movsd -112(%rbp), %xmm1  # ei
    comisd %xmm0, %xmm1
    jae .ei_ok
    movsd %xmm0, %xmm1
.ei_ok:
    movsd %xmm1, -112(%rbp)  # ei updated
    
    # Store results in b
    movsd -72(%rbp), %xmm0
    movsd %xmm0, (%r9)       # b[DENS]
    
    movsd -80(%rbp), %xmm0
    movsd %xmm0, 8(%r9)      # b[VELX]
    
    movsd -88(%rbp), %xmm0
    movsd %xmm0, 16(%r9)     # b[VELY]
    
    movsd -96(%rbp), %xmm0
    movsd %xmm0, 24(%r9)     # b[VELZ]
    
    movsd -104(%rbp), %xmm0
    movsd %xmm0, 32(%r9)     # b[ENER]
    
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 40(%r9)     # b[EINT]
    
    inc %rbx
    jmp .loop
    
.done:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC0: .double 0.5

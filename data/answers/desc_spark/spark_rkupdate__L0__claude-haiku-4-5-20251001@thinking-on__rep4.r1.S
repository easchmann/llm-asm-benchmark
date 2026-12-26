.section .rodata
.align 8
.LC0: .double 0.5

.section .text
.globl spark_rkupdate

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $128, %rsp
    
    # Compute r = dt / dx in xmm7
    movsd %xmm0, %xmm7
    divsd %xmm1, %xmm7
    
    xor %r12, %r12
    
.loop:
    cmp %rdi, %r12
    jge .loop_end
    
    # Calculate array indices: r8 = 6*i*8 = 48*i, r9 = 5*i*8 = 40*i
    mov %r12, %r8
    imul $6, %r8
    shl $3, %r8
    
    mov %r12, %r9
    imul $5, %r9
    shl $3, %r9
    
    # Calculate pointers
    lea (%rsi,%r8), %r13    # r13 = &s0[6*i]
    lea (%rdx,%r8), %r14    # r14 = &s[6*i]
    lea (%rcx,%r9), %r15    # r15 = &flux[5*i]
    lea 40(%rcx,%r9), %rbx  # rbx = &flux[5*(i+1)]
    
    # Compute u0[v] = a[v] (v=0) or a[0]*a[v] (v>0)
    movsd (%r13), %xmm0
    movsd %xmm0, (%rsp)
    
    movsd 8(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)
    
    movsd 16(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)
    
    movsd 24(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)
    
    movsd 32(%r13), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)
    
    # Compute us[v] = b[v] (v=0) or b[0]*b[v] (v>0)
    movsd (%r14), %xmm0
    movsd %xmm0, 40(%rsp)
    
    movsd 8(%r14), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)
    
    movsd 16(%r14), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)
    
    movsd 24(%r14), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)
    
    movsd 32(%r14), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)
    
    # Compute u[v] for v=0..4
    xor %r8, %r8
.u_loop:
    cmp $5, %r8
    jge .u_done
    
    mov %r8, %rax
    shl $3, %rax
    
    # u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v]-fl[v])
    movsd (%rsp,%rax), %xmm0
    mulsd %xmm2, %xmm0
    
    movsd 40(%rsp,%rax), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    
    movsd (%rbx,%rax), %xmm1
    subsd (%r15,%rax), %xmm1
    mulsd %xmm7, %xmm1
    mulsd %xmm4, %xmm1
    
    subsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp,%rax)
    
    inc %r8
    jmp .u_loop
    
.u_done:
    # rho = max(u[0], smalldens)
    movsd 80(%rsp), %xmm0
    comisd %xmm5, %xmm0
    ja .rho_ok
    movsd %xmm5, %xmm0
.rho_ok:
    
    # vx = u[1] / rho
    movsd 88(%rsp), %xmm1
    divsd %xmm0, %xmm1
    
    # vy = u[2] / rho
    movsd 96(%rsp), %xmm2
    divsd %xmm0, %xmm2
    
    # vz = u[3] / rho
    movsd 104(%rsp), %xmm3
    divsd %xmm0, %xmm3
    
    # e = u[4] / rho, then e = max(smalle, e)
    movsd 112(%rsp), %xmm4
    divsd %xmm0, %xmm4
    
    comisd %xmm6, %xmm4
    ja .e_ok
    movsd %xmm6, %xmm4
.e_ok:
    
    # Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2)
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    
    movsd %xmm3, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    
    movsd .LC0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    
    # ei = e - kinetic_energy
    movsd %xmm4, %xmm9
    subsd %xmm8, %xmm9
    
    # ei = max(smalle, ei)
    comisd %xmm6, %xmm9
    ja .ei_ok
    movsd %xmm6, %xmm9
.ei_ok:
    
    # Write results back to s[6*i]
    movsd %xmm0, (%r14)
    movsd %xmm1, 8(%r14)
    movsd %xmm2, 16(%r14)
    movsd %xmm3, 24(%r14)
    movsd %xmm4, 32(%r14)
    movsd %xmm9, 40(%r14)
    
    inc %r12
    jmp .loop
    
.loop_end:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

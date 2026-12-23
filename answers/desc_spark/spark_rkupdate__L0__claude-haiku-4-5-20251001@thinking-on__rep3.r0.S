.section .rodata
.align 8
half_constant: .quad 0x3fe0000000000000

.text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $200, %rsp
    
    push %rbx
    push %r12
    push %r13
    
    # Load constants from stack
    movsd 16(%rbp), %xmm10   # c1
    movsd 24(%rbp), %xmm2    # c2
    movsd 32(%rbp), %xmm11   # c3
    movsd 40(%rbp), %xmm12   # smalldens
    movsd 48(%rbp), %xmm13   # smalle
    
    # Compute r = dt / dx
    movsd %r8, %xmm14
    divsd %r9, %xmm14
    
    # Load 0.5 constant
    movsd half_constant(%rip), %xmm15
    
    xor %r15, %r15           # i = 0
    
.L_main_loop:
    cmp %r15, %rdi
    jge .L_main_loop_end
    
    # Offsets: 48*i for s0/s (6*8), 40*i for flux (5*8)
    mov %r15, %r8
    imul $48, %r8
    
    mov %r15, %r9
    imul $40, %r9
    
    # Setup flux pointers
    mov %rcx, %r10
    add %r9, %r10   # r10 = flux + 40*i (left face)
    lea 40(%r10), %r11      # r11 = flux + 40*i + 40 (right face)
    
    # Load s0 values
    movsd (%rsi,%r8), %xmm0
    movsd 8(%rsi,%r8), %xmm1
    movsd 16(%rsi,%r8), %xmm3
    movsd 24(%rsi,%r8), %xmm4
    movsd 32(%rsi,%r8), %xmm5
    
    # Compute u0[5]
    movsd %xmm0, (%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 8(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 16(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, 24(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, 32(%rsp)
    
    # Load s values
    movsd (%rdx,%r8), %xmm0
    movsd 8(%rdx,%r8), %xmm1
    movsd 16(%rdx,%r8), %xmm3
    movsd 24(%rdx,%r8), %xmm4
    movsd 32(%rdx,%r8), %xmm5
    
    # Compute us[5]
    movsd %xmm0, 40(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 48(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, 56(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm6, 64(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, 72(%rsp)
    
    # Compute u[v] for each component
    xor %rax, %rax
    
.L_compute_u:
    cmp $5, %rax
    jge .L_compute_u_done
    
    mov %rax, %rbx
    imul $8, %rbx
    
    # u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]))
    movsd (%rsp,%rbx), %xmm0
    mulsd %xmm10, %xmm0
    
    movsd 40(%rsp,%rbx), %xmm6
    mulsd %xmm2, %xmm6
    
    movsd (%r10,%rbx), %xmm7
    movsd (%r11,%rbx), %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm14, %xmm8
    negsd %xmm8
    mulsd %xmm11, %xmm8
    
    addsd %xmm6, %xmm0
    addsd %xmm8, %xmm0
    movsd %xmm0, 80(%rsp,%rbx)
    
    inc %rax
    jmp .L_compute_u
    
.L_compute_u_done:
    
    # rho = max(u[0], smalldens)
    movsd 80(%rsp), %xmm0
    maxsd %xmm12, %xmm0
    
    # Velocities: vx, vy, vz
    movsd 88(%rsp), %xmm1
    divsd %xmm0, %xmm1
    
    movsd 96(%rsp), %xmm2
    divsd %xmm0, %xmm2
    
    movsd 104(%rsp), %xmm3
    divsd %xmm0, %xmm3
    
    # e = max(u[4]/rho, smalle)
    movsd 112(%rsp), %xmm4
    divsd %xmm0, %xmm4
    maxsd %xmm13, %xmm4
    
    # ei = e - 0.5 * (vx^2 + vy^2 + vz^2)
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm15, %xmm5
    
    movsd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm13, %xmm6
    
    # Store results
    movsd %xmm0, (%rdx,%r8)
    movsd %xmm1, 8(%rdx,%r8)
    movsd %xmm2, 16(%rdx,%r8)
    movsd %xmm3, 24(%rdx,%r8)
    movsd %xmm4, 32(%rdx,%r8)
    movsd %xmm6, 40(%rdx,%r8)
    
    inc %r15
    jmp .L_main_loop
    
.L_main_loop_end:
    
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

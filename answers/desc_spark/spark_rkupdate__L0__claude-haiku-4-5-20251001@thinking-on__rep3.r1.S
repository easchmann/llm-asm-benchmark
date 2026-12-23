.section .rodata
.align 8
const_half: .quad 0x3fe0000000000000

.text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $200, %rsp
    
    push %rbx
    
    # Compute r = dt / dx
    movsd %xmm0, %xmm8      # r = dt (xmm0 has dt)
    divsd %xmm1, %xmm8      # r = dt / dx (xmm1 has dx)
    
    # Save constants in registers
    movsd %xmm2, %xmm9      # c1
    movsd %xmm3, %xmm10     # c2
    movsd %xmm4, %xmm11     # c3
    movsd %xmm5, %xmm12     # smalldens
    movsd %xmm6, %xmm13     # smalle
    
    # Load 0.5 constant
    movsd const_half(%rip), %xmm14
    
    xor %r15, %r15          # i = 0
    
.L_main_loop:
    cmp %rdi, %r15
    jge .L_main_loop_end
    
    # Offsets: 48*i for s0/s (6*8), 40*i for flux (5*8)
    mov %r15, %r8
    imul $48, %r8
    
    mov %r15, %r9
    imul $40, %r9
    
    # Setup flux pointers
    mov %rcx, %r10
    add %r9, %r10           # r10 = flux + 40*i (left face)
    lea 40(%r10), %r11      # r11 = flux + 40*i + 40 (right face)
    
    # Load s0 values
    movsd (%rsi,%r8), %xmm0
    movsd 8(%rsi,%r8), %xmm1
    movsd 16(%rsi,%r8), %xmm2
    movsd 24(%rsi,%r8), %xmm3
    movsd 32(%rsi,%r8), %xmm4
    
    # Compute u0[5]
    movsd %xmm0, (%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 32(%rsp)
    
    # Load s values
    movsd (%rdx,%r8), %xmm0
    movsd 8(%rdx,%r8), %xmm1
    movsd 16(%rdx,%r8), %xmm2
    movsd 24(%rdx,%r8), %xmm3
    movsd 32(%rdx,%r8), %xmm4
    
    # Compute us[5]
    movsd %xmm0, 40(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 48(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 56(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 64(%rsp)
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 72(%rsp)
    
    # Compute u[v] for each component
    xor %rax, %rax
    
.L_compute_u:
    cmp $5, %rax
    jge .L_compute_u_done
    
    mov %rax, %rbx
    imul $8, %rbx
    
    # u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v]))
    movsd (%rsp,%rbx), %xmm0
    mulsd %xmm9, %xmm0         # c1 * u0[v]
    
    movsd 40(%rsp,%rbx), %xmm1
    mulsd %xmm10, %xmm1        # c2 * us[v]
    
    movsd (%r10,%rbx), %xmm2   # fl[v]
    movsd (%r11,%rbx), %xmm3   # fr[v]
    subsd %xmm3, %xmm2         # fl[v] - fr[v] = -(fr[v] - fl[v])
    mulsd %xmm8, %xmm2         # r * (fl[v] - fr[v])
    mulsd %xmm11, %xmm2        # c3 * r * (fl[v] - fr[v])
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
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
    mulsd %xmm14, %xmm5        # Multiply by 0.5
    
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
    
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

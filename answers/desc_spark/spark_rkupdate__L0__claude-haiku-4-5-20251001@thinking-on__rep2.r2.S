.section .text
.globl spark_rkupdate

spark_rkupdate:
    # Parameters:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $160, %rsp
    
    # Compute r = dt / dx
    divsd %xmm1, %xmm0
    
    # Save parameters on stack
    movsd %xmm0, 0(%rsp)       # r
    movsd %xmm2, 8(%rsp)       # c1
    movsd %xmm3, 16(%rsp)      # c2
    movsd %xmm4, 24(%rsp)      # c3
    movsd %xmm5, 32(%rsp)      # smalldens
    movsd %xmm6, 40(%rsp)      # smalle
    
    xorl %r8d, %r8d            # i = 0
    
.loop_i:
    cmpl %edi, %r8d            # i < n?
    jge .loop_i_end
    
    # Compute pointers: r9 = 48*i (6 doubles * 8 bytes)
    movq %r8, %r9
    leaq (%r9,%r9,1), %r9      # r9 = i + i = 2*i
    leaq (%r9,%r9,2), %r9      # r9 = 2*i + 2*2*i = 6*i
    shlq $3, %r9               # r9 = 48*i
    
    leaq (%rsi,%r9), %r10      # r10 = a = s0 + 48*i
    leaq (%rdx,%r9), %r11      # r11 = b = s + 48*i
    
    # Compute pointers: r12 = 40*i (5 doubles * 8 bytes)
    movq %r8, %r12
    leaq (%r12,%r12,4), %r12   # r12 = i + 4*i = 5*i
    shlq $3, %r12              # r12 = 40*i
    
    leaq (%rcx,%r12), %r13     # r13 = fl = flux + 40*i
    leaq 40(%rcx,%r12), %r14   # r14 = fr = flux + 40*i + 40
    
    # Load computation parameters
    movsd 0(%rsp), %xmm7       # r
    movsd 8(%rsp), %xmm2       # c1
    movsd 16(%rsp), %xmm3      # c2
    movsd 24(%rsp), %xmm4      # c3
    
    # Compute u[v] for v = 0..4
    xorl %ebx, %ebx            # v = 0
    
.loop_v:
    cmpl $5, %ebx
    jge .loop_v_end
    
    movl %ebx, %eax
    shlq $3, %rax              # offset = 8*v
    
    # Compute u0[v] = a[0] * (a[v] if v>0 else 1)
    movsd (%r10), %xmm0        # a[0]
    testl %ebx, %ebx
    jz .u0_v_is_0
    
    mulsd (%r10,%rax), %xmm0   # u0[v] = a[0] * a[v]
    
.u0_v_is_0:
    # Compute us[v] = b[0] * (b[v] if v>0 else 1)
    movsd (%r11), %xmm1        # b[0]
    testl %ebx, %ebx
    jz .us_v_is_0
    
    movsd (%r11,%rax), %xmm8
    movsd %xmm1, %xmm5
    mulsd %xmm8, %xmm5         # us[v] = b[0] * b[v]
    jmp .us_v_done
    
.us_v_is_0:
    movsd %xmm1, %xmm5         # us[v] = b[0]
    
.us_v_done:
    # Compute flux difference
    movsd (%r14,%rax), %xmm9   # fr[v]
    movsd (%r13,%rax), %xmm10  # fl[v]
    subsd %xmm10, %xmm9        # fr[v] - fl[v]
    
    # u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v]-fl[v])
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6         # c1 * u0[v]
    
    movsd %xmm5, %xmm8
    mulsd %xmm3, %xmm8         # c2 * us[v]
    addsd %xmm8, %xmm6
    
    movsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8         # r * (fr[v] - fl[v])
    mulsd %xmm4, %xmm8         # c3 * r * (fr[v] - fl[v])
    subsd %xmm8, %xmm6         # subtract from accumulator
    
    # Save u[v]
    movsd %xmm6, 48(%rsp,%rax)
    
    incl %ebx
    jmp .loop_v
    
.loop_v_end:
    
    # rho = (u[0] > smalldens) ? u[0] : smalldens
    movsd 48(%rsp), %xmm0      # u[0]
    movsd 32(%rsp), %xmm1      # smalldens
    
    comisd %xmm1, %xmm0
    ja .rho_is_u0
    
    movsd %xmm1, %xmm5         # rho = smalldens
    jmp .rho_done
    
.rho_is_u0:
    movsd %xmm0, %xmm5         # rho = u[0]
    
.rho_done:
    
    # vx = u[1] / rho
    movsd 56(%rsp), %xmm0      # u[1]
    divsd %xmm5, %xmm0
    movsd %xmm0, 88(%rsp)
    
    # vy = u[2] / rho
    movsd 64(%rsp), %xmm0      # u[2]
    divsd %xmm5, %xmm0
    movsd %xmm0, 96(%rsp)
    
    # vz = u[3] / rho
    movsd 72(%rsp), %xmm0      # u[3]
    divsd %xmm5, %xmm0
    movsd %xmm0, 104(%rsp)
    
    # e = max(u[4] / rho, smalle)
    movsd 80(%rsp), %xmm0      # u[4]
    divsd %xmm5, %xmm0
    movsd 40(%rsp), %xmm1      # smalle
    
    comisd %xmm1, %xmm0
    ja .e_ok
    movsd %xmm1, %xmm0
    
.e_ok:
    movsd %xmm0, 112(%rsp)
    
    # ei = e - 0.5 * (vx^2 + vy^2 + vz^2)
    movsd 88(%rsp), %xmm0      # vx
    mulsd %xmm0, %xmm0
    
    movsd 96(%rsp), %xmm1      # vy
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 104(%rsp), %xmm1     # vz
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 112(%rsp), %xmm1     # e
    subsd %xmm0, %xmm1         # ei
    
    # ei = max(ei, smalle)
    movsd 40(%rsp), %xmm0      # smalle
    comisd %xmm0, %xmm1
    ja .ei_ok
    movsd %xmm0, %xmm1
    
.ei_ok:
    
    # Store results: b[DENS..EINT]
    movsd %xmm5, (%r11)        # b[0] = rho
    
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 8(%r11)       # b[1] = vx
    
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 16(%r11)      # b[2] = vy
    
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 24(%r11)      # b[3] = vz
    
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 32(%r11)      # b[4] = e
    
    movsd %xmm1, 40(%r11)      # b[5] = ei
    
    incl %r8d
    jmp .loop_i
    
.loop_i_end:
    
    addq $160, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.half:
    .double 0.5

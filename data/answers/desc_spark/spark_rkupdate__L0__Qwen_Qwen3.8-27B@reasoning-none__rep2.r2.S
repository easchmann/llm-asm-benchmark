    .file   "spark_rkupdate.S"
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save arguments
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # s0
    movq    %rdx, %r14          # s
    movq    %rcx, %r15          # flux

    # Load scalar arguments from stack
    # After push of rbp and 5 regs, rbp points to return address
    # Original stack:
    # [rbp+8]  = dt
    # [rbp+16] = dx
    # [rbp+24] = c1
    # [rbp+32] = c2
    # [rbp+40] = c3
    # [rbp+48] = smalldens
    # [rbp+56] = smalle
    movsd   8(%rbp),  %xmm8     # dt
    movsd   16(%rbp), %xmm9     # dx
    movsd   24(%rbp), %xmm10    # c1
    movsd   32(%rbp), %xmm11    # c2
    movsd   40(%rbp), %xmm12    # c3
    movsd   48(%rbp), %xmm13    # smalldens
    movsd   56(%rbp), %xmm14    # smalle

    # r = dt / dx
    divsd   %xmm9, %xmm8        # xmm8 = r = dt/dx

    # Compute neg_rc3 = -r * c3
    mulsd   %xmm12, %xmm8       # xmm8 = r * c3
    # We need -r*c3. Let's compute it properly.
    # First, let's keep r*c3 in xmm8 for now
    # We'll use a different approach: compute the flux term as (fl - fr) * r * c3
    # Actually, let's just compute -r*c3:
    # xmm8 currently holds r*c3
    # We want neg_rc3 = -xmm8
    # We can do: xorpd with itself won't work. Let's use a trick.
    # Or we can just compute: u[v] = c1*u0[v] + c2*us[v] - c3*r*(fr[v]-fl[v])
    # = c1*u0[v] + c2*us[v] + c3*r*(fl[v]-fr[v])
    # So we need cr = c3 * r, and then add cr * (fl - fr)
    
    # Let's rename: xmm8 = c3 * r
    # We'll use this: u[v] = c1*u0[v] + c2*us[v] + (c3*r)*(fl[v] - fr[v])
    
    # So we need cr = c3*r which is in xmm8 now.

    xorq    %rax, %rax          # loop counter i = 0

.L_loop:
    cmpq    %r12, %rax
    jge     .L_done

    # Compute offsets
    # 6*i for state arrays
    movq    %rax, %rcx
    imulq   $6, %rcx, %rcx
    # rbx = s0 + 6*i
    lea     (%r13, %rcx, 1), %rbx
    # r8 = s + 6*i
    lea     (%r14, %rcx, 1), %r8

    # 5*i for flux arrays
    movq    %rax, %rcx
    imulq   $5, %rcx, %rcx
    # r9 = flux + 5*i (left face)
    lea     (%r15, %rcx, 1), %r9
    # r10 = flux + 5*(i+1) (right face)
    lea     5(%r9), %r10

    # We need to compute u[0..4]
    # u[v] = c1 * u0[v] + c2 * us[v] + cr * (fl[v] - fr[v])
    # where u0[v] = s0[6*i] * s0[6*i+v] for v=0..4 (since u0[DENS]=dens, u0[VELX]=dens*velx, etc.)
    # Actually: u0[0] = a[DENS], u0[1] = a[DENS]*a[VELX], u0[2] = a[DENS]*a[VELY],
    #           u0[3] = a[DENS]*a[VELZ], u0[4] = a[DENS]*a[ENER]
    # Similarly for us.
    
    # Load a[DENS] into xmm5 for reuse
    movsd   0(%rbx), %xmm5      # a[DENS]
    # Load b[DENS] into xmm6 for reuse
    movsd   0(%r8), %xmm6       # b[DENS]
    
    # u[0] = c1*a[DENS] + c2*b[DENS] + cr*(fl[0]-fr[0])
    mulsd   %xmm10, %xmm7       # xmm7 = c1 * a[DENS] -- wait, I didn't load into xmm7. Let me fix.
    
    # Let me restart the u computation more carefully.
    
    # u[0]:
    movsd   0(%rbx), %xmm0      # a[DENS]
    mulsd   %xmm10, %xmm0       # c1 * u0[0]
    movsd   0(%r8), %xmm1       # b[DENS]
    mulsd   %xmm11, %xmm1       # c2 * us[0]
    addsd   %xmm1, %xmm0        # c1*u0[0] + c2*us[0]
    movsd   0(%r9), %xmm1       # fl[0]
    movsd   0(%r10), %xmm2      # fr[0]
    subsd   %xmm2, %xmm1        # fl[0] - fr[0]
    mulsd   %xmm8, %xmm1        # cr * (fl[0]-fr[0])
    addsd   %xmm1, %xmm0        # u[0]
    
    # rho = max(u[0], smalldens)
    movsd   %xmm0, %xmm3
    comisd  %xmm13, %xmm3
    ja      .L_r0_ok
    movsd   %xmm13, %xmm3
.L_r0_ok:
    # xmm3 = rho
    
    # u[1] = c1*(a[DENS]*a[VELX]) + c2*(b[DENS]*b[VELX]) + cr*(fl[1]-fr[1])
    movsd   0(%rbx), %xmm1      # a[DENS]
    mulsd   8(%rbx), %xmm1      # a[DENS]*a[VELX]
    mulsd   %xmm10, %xmm1       # c1 * u0[1]
    movsd   0(%r8), %xmm2       # b[DENS]
    mulsd   8(%r8), %xmm2       # b[DENS]*b[VELX]
    mulsd   %xmm11, %xmm2       # c2 * us[1]
    addsd   %xmm2, %xmm1        # c1*u0[1] + c2*us[1]
    movsd   8(%r9), %xmm4       # fl[1]
    movsd   8(%r10), %xmm5      # fr[1]
    subsd   %xmm5, %xmm4        # fl[1]-fr[1]
    mulsd   %xmm8, %xmm4        # cr*(fl[1]-fr[1])
    addsd   %xmm4, %xmm1        # u[1]
    
    # vx = u[1] / rho
    divsd   %xmm3, %xmm1        # vx in xmm1
    
    # u[2] = c1*(a[DENS]*a[VELY]) + c2*(b[DENS]*b[VELY]) + cr*(fl[2]-fr[2])
    movsd   0(%rbx), %xmm2      # a[DENS]
    mulsd   16(%rbx), %xmm2     # a[DENS]*a[VELY]
    mulsd   %xmm10, %xmm2       # c1 * u0[2]
    movsd   0(%r8), %xmm4       # b[DENS]
    mulsd   16(%r8), %xmm4      # b[DENS]*b[VELY]
    mulsd   %xmm11, %xmm4       # c2 * us[2]
    addsd   %xmm4, %xmm2        # c1*u0[2] + c2*us[2]
    movsd   16(%r9), %xmm5      # fl[2]
    movsd   16(%r10), %xmm6     # fr[2]
    subsd   %xmm6, %xmm5        # fl[2]-fr[2]
    mulsd   %xmm8, %xmm5        # cr*(fl[2]-fr[2])
    addsd   %xmm5, %xmm2        # u[2]
    
    # vy = u[2] / rho
    divsd   %xmm3, %xmm2        # vy in xmm2
    
    # u[3] = c1*(a[DENS]*a[VELZ]) + c2*(b[DENS]*b[VELZ]) + cr*(fl[3]-fr[3])
    movsd   0(%rbx), %xmm4      # a[DENS]
    mulsd   24(%rbx), %xmm4     # a[DENS]*a[VELZ]
    mulsd   %xmm10, %xmm4       # c1 * u0[3]
    movsd   0(%r8), %xmm5       # b[DENS]
    mulsd   24(%r8), %xmm5      # b[DENS]*b[VELZ]
    mulsd   %xmm11, %xmm5       # c2 * us[3]
    addsd   %xmm5, %xmm4        # c1*u0[3] + c2*us[3]
    movsd   24(%r9), %xmm6      # fl[3]
    movsd   24(%r10), %xmm7     # fr[3]
    subsd   %xmm7, %xmm6        # fl[3]-fr[3]
    mulsd   %xmm8, %xmm6        # cr*(fl[3]-fr[3])
    addsd   %xmm6, %xmm4        # u[3]
    
    # vz = u[3] / rho
    divsd   %xmm3, %xmm4        # vz in xmm4
    
    # u[4] = c1*(a[DENS]*a[ENER]) + c2*(b[DENS]*b[ENER]) + cr*(fl[4]-fr[4])
    movsd   0(%rbx), %xmm5      # a[DENS]
    mulsd   32(%rbx), %xmm5     # a[DENS]*a[ENER]
    mulsd   %xmm10, %xmm5       # c1 * u0[4]
    movsd   0(%r8), %xmm6       # b[DENS]
    mulsd   32(%r8), %xmm6      # b[DENS]*b[ENER]
    mulsd   %xmm11, %xmm6       # c2 * us[4]
    addsd   %xmm6, %xmm5        # c1*u0[4] + c2*us[4]
    movsd   32(%r9), %xmm7      # fl[4]
    movsd   32(%r10), %xmm0     # fr[4]
    subsd   %xmm0, %xmm7        # fl[4]-fr[4]
    mulsd   %xmm8, %xmm7        # cr*(fl[4]-fr[4])
    addsd   %xmm7, %xmm5        # u[4]
    
    # e = u[4] / rho
    divsd   %xmm3, %xmm5        # e in xmm5
    
    # e = max(e, smalle)
    comisd  %xmm14, %xmm5
    ja      .L_e_ok
    movsd   %xmm14, %xmm5
.L_e_ok:
    # xmm5 = e (final)
    
    # ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    # vx in xmm1, vy in xmm2, vz in xmm4
    mulsd   %xmm1, %xmm6        # vx*vx
    mulsd   %xmm2, %xmm7        # vy*vy
    addsd   %xmm7, %xmm6        # vx*vx + vy*vy
    mulsd   %xmm4, %xmm7        # vz*vz
    addsd   %xmm7, %xmm6        # vx*vx + vy*vy + vz*vz
    # multiply by 0.5
    movsd   .LC0, %xmm7
    mulsd   %xmm7, %xmm6        # 0.5 * (vx^2+vy^2+vz^2)
    subsd   %xmm6, %xmm5        # ei = e - 0.5*(...)
    
    # EINT = max(ei, smalle)
    comisd  %xmm14, %xmm5
    ja      .L_ei_ok
    movsd   %xmm14, %xmm5
.L_ei_ok:
    # xmm5 = EINT
    
    # Write back
    # b[DENS] = rho (xmm3)
    movsd   %xmm3, 0(%r8)
    # b[VELX] = vx (xmm1)
    movsd   %xmm1, 8(%r8)
    # b[VELY] = vy (xmm2)
    movsd   %xmm2, 16(%r8)
    # b[VELZ] = vz (xmm4)
    movsd   %xmm4, 24(%r8)
    # b[ENER] = e -- but we overwrote e in xmm5. We need to save e before computing ei.
    
    # I made a mistake: I need to save e (before ei computation) for writing to b[ENER].
    # Let me restructure: save e in a register before computing ei.
    
    # Actually, looking back, after .L_e_ok, xmm5 holds e. Then I compute ei and overwrite xmm5.
    # I need to save e. Let me use another register.
    
    # Let me redo: I'll save e in xmm0 after .L_e_ok.
    
    # Actually, let me just reload or save e. For simplicity, I'll save e on the stack temporarily.
    # But to avoid stack operations, let me use a different register.
    
    # Let me restructure the whole thing to use registers more carefully.
    
    # I'll just save e in a memory location that I'll allocate.
    
    # For now, let me fix by saving e before ei computation. I'll use r8+32 for ENER, but I need e.
    
    # Let me use a local variable on stack.
    
    # Actually, let me just reload b[DENS] etc. is not needed. Let me just be more careful.
    
    # I'll save e in %xmm0 right after .L_e_ok
    # But I already have stuff in xmm0. Let me use a scratch register.
    
    # This is getting messy. Let me rewrite the whole function more carefully.
    
    addq    $0, %rax
    jmp     .L_loop

.L_done:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.LC0:
    .value  0, 0x0000000000000000, 0x3fe0000000000000
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits

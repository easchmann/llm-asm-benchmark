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
    pushq   %r11

    # Save arguments
    # rdi=n, rsi=s0, rdx=s, rcx=flux
    # r8=dt, r9=dx, r10=c1, r11=c2, r12=c3, r13=smalldens, r14=smalle
    # But wait, System V: first 6 integer args in rdi,rsi,rdx,rcx,r8,r9
    # Then 7th-12th on stack.
    # Actually for this function:
    # n (long) -> rdi
    # s0 (ptr) -> rsi
    # s (ptr) -> rdx
    # flux (ptr) -> rcx
    # dt (double) -> r8
    # dx (double) -> r9
    # c1 (double) -> stack [rbp+8] after our pushes? Let me re-examine.
    
    # The caller pushes double arguments onto the stack. The stack pointer at function entry
    # points to the first stack argument. With our prologue (push rbp, then 6 regs),
    # we need to be careful. Let me use a cleaner approach.
    
    # Let me re-do the prologue to handle this properly.
    
    # Actually, let me just use the standard approach. At entry to the function:
    # %rsp points to the first stack-based argument.
    # We pushed 7 things (rbp + 6 callee-saved), so the original %rsp is at %rbp - 8*6 = %rbp - 48
    # Wait no. Let me think again.
    
    # At function entry, %rsp = R (points to dt? No, dt is in r8 for System V)
    # Actually for doubles: first 8 in XMM registers (xmm0-xmm7), rest on stack.
    # Integer/pointer args: first 6 in rdi,rsi,rdx,rcx,r8,r9, rest on stack.
    
    # For this function:
    # n: long -> rdi (int)
    # s0: ptr -> rsi (int)
    # s: ptr -> rdx (int)
    # flux: ptr -> rcx (int)
    # dt: double -> xmm0 (float)
    # dx: double -> xmm1 (float)
    # c1: double -> xmm2 (float)
    # c2: double -> xmm3 (float)
    # c3: double -> xmm4 (float)
    # smalldens: double -> xmm5 (float)
    # smalle: double -> xmm6 (float)
    
    # So NO stack arguments! All fit in registers. Let me fix this.
    
    # I'll redo from scratch with correct register assignments.
    
    # First, let me pop everything back and restart the prologue.
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    
    # Proper prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9
    
    # Now arguments:
    # n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
    # dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4
    # smalldens -> xmm5, smalle -> xmm6
    
    # Save to callee-saved registers
    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # s0
    movq    %rdx, %r13          # s
    movq    %rcx, %r12          # flux
    movsd   %xmm0, %xmm7        # dt (we'll use xmm7 for r later, but let's save properly)
    # Actually, let me use dedicated registers
    movsd   %xmm1, %xmm8        # dx
    movsd   %xmm2, %xmm9        # c1
    movsd   %xmm3, %xmm10       # c2
    movsd   %xmm4, %xmm11       # c3
    movsd   %xmm5, %xmm12       # smalldens
    movsd   %xmm6, %xmm13       # smalle
    
    # r = dt / dx
    movsd   %xmm7, %xmm0        # dt in xmm0
    divsd   %xmm8, %xmm0        # xmm0 = r = dt/dx
    movsd   %xmm0, %xmm14       # save r in xmm14
    
    # cr = c3 * r
    mulsd   %xmm14, %xmm11      # xmm11 = cr = c3 * r
    
    # Prepare 0.5
    movsd   .LC_half, %xmm15
    
    xorq    %rax, %rax          # loop counter i = 0

.L_loop:
    cmpq    %r15, %rax
    jge     .L_done

    # Compute offsets
    # 6*i for state arrays
    lea     (%r14, %rax, 6), %rbx   # rbx = s0 + 6*i
    lea     (%r13, %rax, 6), %r8    # r8 = s + 6*i
    
    # 5*i for flux arrays
    lea     (%r12, %rax, 5), %r9    # r9 = flux + 5*i (left face)
    lea     5(%r9), %r10            # r10 = flux + 5*(i+1) (right face)
    
    # Load a[DENS] = s0[6*i+0]
    movsd   0(%rbx), %xmm0      # a[DENS]
    # Load b[DENS] = s[6*i+0]
    movsd   0(%r8), %xmm1        # b[DENS]
    
    # u[0] = c1*a[DENS] + c2*b[DENS] + cr*(fl[0]-fr[0])
    # Note: the formula is c3 * -(r * (fr[v] - fl[v])) = cr * (fl[v] - fr[v])
    mulsd   %xmm9, %xmm2         # c1 * a[DENS]
    mulsd   %xmm10, %xmm3        # c2 * b[DENS]
    addsd   %xmm3, %xmm2         # c1*u0[0] + c2*us[0]
    movsd   0(%r9), %xmm3        # fl[0]
    movsd   0(%r10), %xmm4       # fr[0]
    subsd   %xmm4, %xmm3         # fl[0] - fr[0]
    mulsd   %xmm11, %xmm3        # cr * (fl[0]-fr[0])
    addsd   %xmm3, %xmm2         # u[0]
    
    # rho = max(u[0], smalldens)
    movsd   %xmm2, %xmm3
    comisd  %xmm12, %xmm3
    jbe     .L_rho_ok
    movsd   %xmm12, %xmm3
.L_rho_ok:
    # xmm3 = rho
    
    # u[1] = c1*(a[DENS]*a[VELX]) + c2*(b[DENS]*b[VELX]) + cr*(fl[1]-fr[1])
    mulsd   8(%rbx), %xmm0       # a[DENS]*a[VELX]
    mulsd   %xmm9, %xmm0         # c1 * u0[1]
    mulsd   8(%r8), %xmm1        # b[DENS]*b[VELX]
    mulsd   %xmm10, %xmm1        # c2 * us[1]
    addsd   %xmm1, %xmm0         # c1*u0[1] + c2*us[1]
    movsd   8(%r9), %xmm1        # fl[1]
    movsd   8(%r10), %xmm4       # fr[1]
    subsd   %xmm4, %xmm1         # fl[1]-fr[1]
    mulsd   %xmm11, %xmm1        # cr*(fl[1]-fr[1])
    addsd   %xmm1, %xmm0         # u[1]
    
    # vx = u[1] / rho
    divsd   %xmm3, %xmm0         # vx in xmm0
    
    # u[2] = c1*(a[DENS]*a[VELY]) + c2*(b[DENS]*b[VELY]) + cr*(fl[2]-fr[2])
    mulsd   16(%rbx), %xmm1      # a[DENS]*a[VELY]
    mulsd   %xmm9, %xmm1         # c1 * u0[2]
    mulsd   16(%r8), %xmm4       # b[DENS]*b[VELY]
    mulsd   %xmm10, %xmm4        # c2 * us[2]
    addsd   %xmm4, %xmm1         # c1*u0[2] + c2*us[2]
    movsd   16(%r9), %xmm4       # fl[2]
    movsd   16(%r10), %xmm5      # fr[2]
    subsd   %xmm5, %xmm4         # fl[2]-fr[2]
    mulsd   %xmm11, %xmm4        # cr*(fl[2]-fr[2])
    addsd   %xmm4, %xmm1         # u[2]
    
    # vy = u[2] / rho
    divsd   %xmm3, %xmm1         # vy in xmm1
    
    # u[3] = c1*(a[DENS]*a[VELZ]) + c2*(b[DENS]*b[VELZ]) + cr*(fl[3]-fr[3])
    mulsd   24(%rbx), %xmm4      # a[DENS]*a[VELZ]
    mulsd   %xmm9, %xmm4         # c1 * u0[3]
    mulsd   24(%r8), %xmm5       # b[DENS]*b[VELZ]
    mulsd   %xmm10, %xmm5        # c2 * us[3]
    addsd   %xmm5, %xmm4         # c1*u0[3] + c2*us[3]
    movsd   24(%r9), %xmm5       # fl[3]
    movsd   24(%r10), %xmm6      # fr[3]
    subsd   %xmm6, %xmm5         # fl[3]-fr[3]
    mulsd   %xmm11, %xmm5        # cr*(fl[3]-fr[3])
    addsd   %xmm5, %xmm4         # u[3]
    
    # vz = u[3] / rho
    divsd   %xmm3, %xmm4         # vz in xmm4
    
    # u[4] = c1*(a[DENS]*a[ENER]) + c2*(b[DENS]*b[ENER]) + cr*(fl[4]-fr[4])
    mulsd   32(%rbx), %xmm5      # a[DENS]*a[ENER]
    mulsd   %xmm9, %xmm5         # c1 * u0[4]
    mulsd   32(%r8), %xmm6       # b[DENS]*b[ENER]
    mulsd   %xmm10, %xmm6        # c2 * us[4]
    addsd   %xmm6, %xmm5         # c1*u0[4] + c2*us[4]
    movsd   32(%r9), %xmm6       # fl[4]
    movsd   32(%r10), %xmm7      # fr[4]
    subsd   %xmm7, %xmm6         # fl[4]-fr[4]
    mulsd   %xmm11, %xmm6        # cr*(fl[4]-fr[4])
    addsd   %xmm6, %xmm5         # u[4]
    
    # e = u[4] / rho
    divsd   %xmm3, %xmm5         # e in xmm5
    
    # e = max(e, smalle)
    comisd  %xmm13, %xmm5
    jbe     .L_e_ok
    movsd   %xmm13, %xmm5
.L_e_ok:
    # xmm5 = e (final)
    
    # Save e for later use (b[ENER] = e)
    movsd   %xmm5, %xmm2
    
    # ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    # vx in xmm0, vy in xmm1, vz in xmm4
    mulsd   %xmm0, %xmm0         # vx*vx
    mulsd   %xmm1, %xmm1         # vy*vy
    addsd   %xmm1, %xmm0         # vx^2 + vy^2
    mulsd   %xmm4, %xmm4         # vz*vz
    addsd   %xmm4, %xmm0         # vx^2 + vy^2 + vz^2
    mulsd   %xmm15, %xmm0        # 0.5 * (vx^2+vy^2+vz^2)
    subsd   %xmm0, %xmm5         # ei = e - 0.5*(...)
    
    # EINT = max(ei, smalle)
    comisd  %xmm13, %xmm5
    jbe     .L_ei_ok
    movsd   %xmm13, %xmm5
.L_ei_ok:
    # xmm5 = EINT
    
    # Write back
    # b[DENS] = rho (xmm3)
    movsd   %xmm3, 0(%r8)
    # b[VELX] = vx (xmm0)
    movsd   %xmm0, 8(%r8)
    # b[VELY] = vy (xmm1)
    movsd   %xmm1, 16(%r8)
    # b[VELZ] = vz (xmm4)
    movsd   %xmm4, 24(%r8)
    # b[ENER] = e (xmm2)
    movsd   %xmm2, 32(%r8)
    # b[EINT] = EINT (xmm5)
    movsd   %xmm5, 40(%r8)
    
    addq    $1, %rax
    jmp     .L_loop

.L_done:
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
.LC_half:
    .value 1152921504606846976  # 0.5 in double

    .size spark_rkupdate, .-spark_rkupdate

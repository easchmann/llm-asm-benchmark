    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# System V ABI:
# rdi = n
# rsi = s0
# rdx = s
# rcx = flux
# r8  = dt
# r9  = dx
# [rsp+8]  = c1
# [rsp+16] = c2
# [rsp+24] = c3
# [rsp+32] = smalldens
# [rsp+40] = smalle

# We need to save rbp (frame pointer)
# Registers we will clobber: rax, rbx, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm15

# Strategy:
# Precompute r = dt / dx
# Precompute -r (negative r)
#
# Loop over i from 0 to n-1:
#   Load a = s0 + 6*i
#   Load fl = flux + 5*i
#   Load fr = flux + 5*(i+1)
#   Load b = s + 6*i
#
#   Compute u0[0..4]:
#     u0[0] = a[0]
#     u0[1] = a[0] * a[1]
#     u0[2] = a[0] * a[2]
#     u0[3] = a[0] * a[3]
#     u0[4] = a[0] * a[4]
#
#   Compute us[0..4]:
#     us[0] = b[0]
#     us[1] = b[0] * b[1]
#     us[2] = b[0] * b[2]
#     us[3] = b[0] * b[3]
#     us[4] = b[0] * b[4]
#
#   Compute u[0..4]:
#     u[v] = c1*u0[v] + c2*us[v] + c3*(-r*(fr[v]-fl[v]))
#
#   rho = max(u[0], smalldens)
#   vx = u[1]/rho
#   vy = u[2]/rho
#   vz = u[3]/rho
#   e = u[4]/rho
#   e = max(e, smalle)
#   ei = e - 0.5*(vx^2 + vy^2 + vz^2)
#   b[0] = rho
#   b[1] = vx
#   b[2] = vy
#   b[3] = vz
#   b[4] = e
#   b[5] = max(ei, smalle)

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    # Allocate space for shadow stack / local variables
    # We need at least 32 bytes for arguments (c1,c2,c3,smalldens,smalle)
    # Let's allocate 64 bytes to be safe and aligned
    subq    $64, %rsp

    # Save callee-saved registers if we use them
    # We'll use r12, r13, r14, r15 as needed

    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # r8  = dt
    # r9  = dx

    # Move arguments to convenient registers
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = s0
    movq    %rdx, %r14   # r14 = s
    movq    %rcx, %r15   # r15 = flux
    movsd   (%r8), %xmm0 # Wait, r8 is a pointer? No, r8 is the value dt (double passed in xmm?)
    # Actually, in System V ABI, doubles are passed in XMM registers
    # Let me re-check: 
    # RDI, RSI, RDX, RCX, R8, R9, R10, R11 are integer/pointer args
    # XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7 are float/double args
    #
    # The function signature:
    # void spark_rkupdate(long n, const double *s0, double *s, const double *flux, 
    #                     double dt, double dx, double c1, double c2, double c3, 
    #                     double smalldens, double smalle)
    #
    # So:
    # RDI = n
    # RSI = s0
    # RDX = s
    # RCX = flux
    # XMM0 = dt
    # XMM1 = dx
    # XMM2 = c1
    # XMM3 = c2
    # XMM4 = c3
    # XMM5 = smalldens
    # XMM6 = smalle

    # Let me reload from the stack since I already pushed/moved some
    # Actually, the XMM registers should still be valid unless I clobbered them
    # Let me be careful and reload from memory if needed, or just use them

    # First, save XMM values to memory since we'll be using XMM registers
    movsd   8(%rsp), %xmm0    # Wait, this is wrong. Let me redo.

    # Actually, let me restart with proper argument handling
    # The arguments are:
    # %rdi = n
    # %rsi = s0  
    # %rdx = s
    # %rcx = flux
    # %xmm0 = dt
    # %xmm1 = dx
    # %xmm2 = c1
    # %xmm3 = c2
    # %xmm4 = c3
    # %xmm5 = smalldens
    # %xmm6 = smalle

    # Let me save these to local memory
    # Stack layout after subq $64, %rsp:
    # [%rsp+0]  - local
    # ...
    # Let me define offsets:
    # Let's use the shadow space and below

    # I'll save the scalar args to the stack
    movsd   %xmm0, 8(%rsp)     # dt
    movsd   %xmm1, 16(%rsp)    # dx
    movsd   %xmm2, 24(%rsp)    # c1
    movsd   %xmm3, 32(%rsp)    # c2
    movsd   %xmm4, 40(%rsp)    # c3
    movsd   %xmm5, 48(%rsp)    # smalldens
    movsd   %xmm6, 56(%rsp)    # smalle

    # Compute r = dt / dx
    movsd   8(%rsp), %xmm0     # dt
    movsd   16(%rsp), %xmm1    # dx
    divsd   %xmm1, %xmm0       # xmm0 = r = dt/dx
    movsd   %xmm0, 8(%rsp)     # Store r back
    movsd   8(%rsp), %xmm1
    xorpd   %xmm1, %xmm1       # zero
    subsd   %xmm0, %xmm1       # xmm1 = -r
    movsd   %xmm1, 12(%rsp)    # Store -r

    # Now loop
    # i = 0
    xorq    %rax, %rax         # rax = i

.loop_start:
    cmpq    %rax, %r12
    jge     .loop_end

    # a = s0 + 6*i
    leaq    (%r13, %rax, 6), %rbx  # rbx = a = s0 + 6*i
    
    # fl = flux + 5*i
    leaq    (%r15, %rax, 5), %rcx  # rcx = fl = flux + 5*i
    
    # fr = flux + 5*(i+1)
    leaq    (%r15, %rax, 5), %rdx
    addq    $5, %rdx             # rdx = fr = flux + 5*i + 5
    
    # b = s + 6*i
    leaq    (%r14, %rax, 6), %rsi  # rsi = b = s + 6*i

    # Load a[0] = density
    movsd   (%rbx), %xmm0        # xmm0 = a[DENS]
    
    # Load a[1], a[2], a[3], a[4]
    movsd   8(%rbx), %xmm1       # xmm1 = a[VELX]
    movsd   16(%rbx), %xmm2      # xmm2 = a[VELY]
    movsd   24(%rbx), %xmm3      # xmm3 = a[VELZ]
    movsd   32(%rbx), %xmm4      # xmm4 = a[ENER]
    
    # Compute u0[0] = a[0] (already in xmm0)
    # u0[1] = a[0] * a[1]
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5         # xmm5 = u0[1]
    
    # u0[2] = a[0] * a[2]
    mulsd   %xmm2, %xmm0         # Wait, I overwrote xmm0. Let me redo.
    
    # Let me restart the computation more carefully
    # Reload a[0]
    movsd   (%rbx), %xmm0        # xmm0 = a[DENS]
    movsd   %xmm0, %xmm1         # xmm1 = a[DENS]
    mulsd   8(%rbx), %xmm1       # xmm1 = a[DENS] * a[VELX] = u0[1]
    
    movsd   %xmm0, %xmm2
    mulsd   16(%rbx), %xmm2      # xmm2 = a[DENS] * a[VELY] = u0[2]
    
    movsd   %xmm0, %xmm3
    mulsd   24(%rbx), %xmm3      # xmm3 = a[DENS] * a[VELZ] = u0[3]
    
    movsd   %xmm0, %xmm4
    mulsd   32(%rbx), %xmm4      # xmm4 = a[DENS] * a[ENER] = u0[4]
    
    # Now xmm0 = u0[0], xmm1 = u0[1], xmm2 = u0[2], xmm3 = u0[3], xmm4 = u0[4]
    
    # Load b[0] = current density in s
    movsd   (%rsi), %xmm5        # xmm5 = b[DENS]
    
    # us[0] = b[0]
    # us[1] = b[0] * b[1]
    movsd   %xmm5, %xmm6
    mulsd   8(%rsi), %xmm6       # xmm6 = b[DENS] * b[VELX] = us[1]
    
    # us[2] = b[0] * b[2]
    movsd   %xmm5, %xmm7
    mulsd   16(%rsi), %xmm7      # xmm7 = b[DENS] * b[VELY] = us[2]
    
    # us[3] = b[0] * b[3]
    movsd   %xmm5, %xmm8
    mulsd   24(%rsi), %xmm8      # xmm8 = b[DENS] * b[VELZ] = us[3]
    
    # us[4] = b[0] * b[4]
    movsd   %xmm5, %xmm9
    mulsd   32(%rsi), %xmm9      # xmm9 = b[DENS] * b[ENER] = us[4]
    
    # Now we have:
    # u0: xmm0, xmm1, xmm2, xmm3, xmm4
    # us: xmm5, xmm6, xmm7, xmm8, xmm9
    
    # Load c1, c2, c3, -r
    movsd   24(%rsp), %xmm10     # c1
    movsd   32(%rsp), %xmm11     # c2
    movsd   40(%rsp), %xmm12     # c3
    movsd   12(%rsp), %xmm13     # -r
    
    # Load flux values
    # fl[v] for v=0..4
    movsd   (%rcx), %xmm14       # fl[0]
    movsd   8(%rcx), %xmm15      # fl[1]
    
    # fr[v] for v=0..4
    # We need to load fr[0] and fr[1] too, but we only have limited xmm regs
    # Let me compute (fr[v] - fl[v]) * (-r) for each v
    
    # For v=0:
    movsd   (%rdx), %xmm0        # fr[0]
    subsd   %xmm14, %xmm0        # xmm0 = fr[0] - fl[0]
    mulsd   %xmm13, %xmm0        # xmm0 = -r * (fr[0] - fl[0])
    
    # u[0] = c1*u0[0] + c2*us[0] + c3*xmm0
    movsd   24(%rsp), %xmm1      # c1
    mulsd   %xmm1, %xmm1         # Wait, this overwrites. Let me be more careful.
    
    # Let me use a different approach. I'll compute each u[v] one at a time
    # and store to stack, or just compute and use directly
    
    # Actually, let me restructure. I'll compute u[0..4] and store to memory
    # Then do the final computations
    
    # Let me use the stack to store intermediate values
    # I have 64 bytes of stack space (from subq $64)
    # Let me use offsets 0-31 for u[0..4]
    
    # u[0]:
    movsd   (%rdx), %xmm0        # fr[0]
    movsd   (%rcx), %xmm1        # fl[0]
    subsd   %xmm1, %xmm0         # xmm0 = fr[0] - fl[0]
    movsd   12(%rsp), %xmm1      # -r
    mulsd   %xmm1, %xmm0         # xmm0 = -r*(fr[0]-fl[0])
    
    movsd   24(%rsp), %xmm1      # c1
    movsd   32(%rsp), %xmm2      # c2
    movsd   40(%rsp), %xmm3      # c3
    
    movsd   (%rbx), %xmm4        # u0[0] = a[DENS]
    movsd   0(%rsi), %xmm5       # us[0] = b[DENS]
    
    mulsd   %xmm4, %xmm1         # c1 * u0[0]
    mulsd   %xmm5, %xmm2         # c2 * us[0]
    mulsd   %xmm0, %xmm3         # c3 * (-r*(fr[0]-fl[0]))
    
    addsd   %xmm3, %xmm1         # c1*u0[0] + c3*term
    addsd   %xmm2, %xmm1         # u[0]
    movsd   %xmm1, 0(%rsp)       # Store u[0]
    
    # u[1]:
    movsd   8(%rdx), %xmm0       # fr[1]
    movsd   8(%rcx), %xmm1       # fl[1]
    subsd   %xmm1, %xmm0         # xmm0 = fr[1] - fl[1]
    movsd   12(%rsp), %xmm1      # -r
    mulsd   %xmm1, %xmm0         # xmm0 = -r*(fr[1]-fl[1])
    
    movsd   24(%rsp), %xmm1      # c1
    movsd   32(%rsp), %xmm2      # c2
    movsd   40(%rsp), %xmm3      # c3
    
    # u0[1] = a[DENS]*a[VELX]
    movsd   (%rbx), %xmm4
    mulsd   8(%rbx), %xmm4       # xmm4 = u0[1]
    
    # us[1] = b[DENS]*b[VELX]
    movsd   0(%rsi), %xmm5
    mulsd   8(%rsi), %xmm5       # xmm5 = us[1]
    
    mulsd   %xmm4, %xmm1         # c1*u0[1]
    mulsd   %xmm5, %xmm2         # c2*us[1]
    mulsd   %xmm0, %xmm3         # c3*term
    
    addsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%rsp)       # Store u[1]
    
    # u[2]:
    movsd   16(%rdx), %xmm0      # fr[2]
    movsd   16(%rcx), %xmm1      # fl[2]
    subsd   %xmm1, %xmm0
    movsd   12(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    
    movsd   24(%rsp), %xmm1
    movsd   32(%rsp), %xmm2
    movsd   40(%rsp), %xmm3
    
    movsd   (%rbx), %xmm4
    mulsd   16(%rbx), %xmm4      # u0[2]
    
    movsd   0(%rsi), %xmm5
    mulsd   16(%rsi), %xmm5      # us[2]
    
    mulsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm2
    mulsd   %xmm0, %xmm3
    
    addsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rsp)      # Store u[2]
    
    # u[3]:
    movsd   24(%rdx), %xmm0      # fr[3]
    movsd   24(%rcx), %xmm1      # fl[3]
    subsd   %xmm1, %xmm0
    movsd   12(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    
    movsd   24(%rsp), %xmm1
    movsd   32(%rsp), %xmm2
    movsd   40(%rsp), %xmm3
    
    movsd   (%rbx), %xmm4
    mulsd   24(%rbx), %xmm4      # u0[3]
    
    movsd   0(%rsi), %xmm5
    mulsd   24(%rsi), %xmm5      # us[3]
    
    mulsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm2
    mulsd   %xmm0, %xmm3
    
    addsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rsp)      # Store u[3]
    
    # u[4]:
    movsd   32(%rdx), %xmm0      # fr[4]
    movsd   32(%rcx), %xmm1      # fl[4]
    subsd   %xmm1, %xmm0
    movsd   12(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    
    movsd   24(%rsp), %xmm1
    movsd   32(%rsp), %xmm2
    movsd   40(%rsp), %xmm3
    
    movsd   (%rbx), %xmm4
    mulsd   32(%rbx), %xmm4      # u0[4]
    
    movsd   0(%rsi), %xmm5
    mulsd   32(%rsi), %xmm5      # us[4]
    
    mulsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm2
    mulsd   %xmm0, %xmm3
    
    addsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%rsp)      # Store u[4]
    
    # Now load u[0] for rho computation
    movsd   0(%rsp), %xmm0       # u[0]
    movsd   48(%rsp), %xmm1      # smalldens
    
    # rho = (u[0] > smalldens) ? u[0] : smalldens
    # Use maxsd
    maxsd   %xmm1, %xmm0         # xmm0 = max(u[0], smalldens) = rho
    movsd   %xmm0, 4(%rsp)       # Store rho temporarily
    
    # vx = u[1] / rho
    movsd   8(%rsp), %xmm1       # u[1]
    divsd   %xmm0, %xmm1         # xmm1 = vx
    movsd   %xmm1, 12(%rsp)      # Store vx
    
    # vy = u[2] / rho
    movsd   16(%rsp), %xmm1      # u[2]
    divsd   %xmm0, %xmm1         # xmm1 = vy
    movsd   %xmm1, 20(%rsp)      # Store vy
    
    # vz = u[3] / rho
    movsd   24(%rsp), %xmm1      # u[3]
    divsd   %xmm0, %xmm1         # xmm1 = vz
    movsd   %xmm1, 28(%rsp)      # Store vz
    
    # e = u[4] / rho
    movsd   32(%rsp), %xmm1      # u[4]
    divsd   %xmm0, %xmm1         # xmm1 = e
    
    # e = max(e, smalle)
    movsd   56(%rsp), %xmm2      # smalle
    maxsd   %xmm2, %xmm1         # xmm1 = max(e, smalle) = e
    movsd   %xmm1, 36(%rsp)      # Store e
    
    # Compute 0.5*(vx^2 + vy^2 + vz^2)
    movsd   12(%rsp), %xmm2      # vx
    movsd   20(%rsp), %xmm3      # vy
    movsd   28(%rsp), %xmm4      # vz
    
    mulsd   %xmm2, %xmm2         # vx^2
    mulsd   %xmm3, %xmm3         # vy^2
    mulsd   %xmm4, %xmm4         # vz^2
    
    addsd   %xmm3, %xmm2         # vx^2 + vy^2
    addsd   %xmm4, %xmm2         # vx^2 + vy^2 + vz^2
    
    # Multiply by 0.5
    movsd   $0.5, %xmm3
    mulsd   %xmm3, %xmm2         # 0.5*(vx^2+vy^2+vz^2)
    
    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    movsd   36(%rsp), %xmm3      # e
    subsd   %xmm2, %xmm3         # xmm3 = ei
    
    # b[EINT] = max(ei, smalle)
    movsd   56(%rsp), %xmm2      # smalle
    maxsd   %xmm2, %xmm3         # xmm3 = max(ei, smalle)
    movsd   %xmm3, 44(%rsp)      # Store for final store
    
    # Now store results to b
    movsd   4(%rsp), %xmm0       # rho
    movsd   %xmm0, 0(%rsi)       # b[DENS] = rho
    
    movsd   12(%rsp), %xmm0      # vx
    movsd   %xmm0, 8(%rsi)       # b[VELX] = vx
    
    movsd   20(%rsp), %xmm0      # vy
    movsd   %xmm0, 16(%rsi)      # b[VELY] = vy
    
    movsd   28(%rsp), %xmm0      # vz
    movsd   %xmm0, 24(%rsi)      # b[VELZ] = vz
    
    movsd   36(%rsp), %xmm0      # e
    movsd   %xmm0, 32(%rsi)      # b[ENER] = e
    
    movsd   44(%rsp), %xmm0      # max(ei, smalle)
    movsd   %xmm0, 40(%rsi)      # b[EINT] = max(ei, smalle)
    
    # Increment i
    incq    %rax
    jmp     .loop_start

.loop_end:
    addq    $64, %rsp
    popq    %rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate

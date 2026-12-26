.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n (long)
    #   rsi = s0 (const double *)
    #   rdx = s (double *)
    #   rcx = flux (const double *)
    #   xmm0 = dt (double)
    #   xmm1 = dx (double)
    #   xmm2 = c1 (double)
    #   xmm3 = c2 (double)
    #   xmm4 = c3 (double)
    #   xmm5 = smalldens (double)
    #   xmm6 = smalle (double)

    # Compute r = dt / dx
    divsd   %xmm1, %xmm0          # xmm0 = dt/dx
    movapd  %xmm0, %xmm7          # xmm7 = r

    # Load constant 0.5 into xmm0
    movq    $0x3fe0000000000000, %rax
    movq    %rax, %xmm0           # xmm0 = 0.5

    # Initialize flux pointers: fl = flux, fr = flux + 40
    mov     %rcx, %r8             # r8 = fl
    lea     40(%rcx), %r9         # r9 = fr

    # Allocate stack space for u[5] (40 bytes) + padding to keep 16-byte alignment
    sub     $48, %rsp

    # Check if n <= 0 (though n >= 1 per spec)
    test    %rdi, %rdi
    jle     .Lend

.Lloop:
    # Load a0..a3 from s0 (6 doubles per cell, we need indices 0..3)
    movsd   (%rsi), %xmm8         # a0 = density
    movsd   8(%rsi), %xmm9        # a1 = velx
    movsd   16(%rsi), %xmm10      # a2 = vely
    movsd   24(%rsi), %xmm11      # a3 = velz
    # Load b0..b3 from s
    movsd   (%rdx), %xmm12        # b0 = density
    movsd   8(%rdx), %xmm13       # b1 = velx
    movsd   16(%rdx), %xmm14      # b2 = vely
    movsd   24(%rdx), %xmm15      # b3 = velz

    # We'll keep a0 in xmm8, b0 in xmm12.
    # Use xmm1 as free temporary (xmm1 is caller-saved and not used for constants).
    # Constants: xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle, xmm7=r, xmm0=0.5

    # --- Component 0 (density) ---
    movsd   (%r8), %xmm1          # fl0
    movsd   (%r9), %xmm3          # fr0  (xmm3 is c2, but we'll restore c2 later? No, we must not overwrite constants!)
    # We cannot overwrite xmm3 (c2). We need to use different registers for fl/fr.
    # Let's reorganize register usage to avoid clobbering constants.
    # We have xmm1, xmm3, xmm4, xmm5, xmm6, xmm7, xmm0 as constants? Actually xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle, xmm7=r, xmm0=0.5.
    # We have only xmm1 free among the low 8. We need temporaries for fl, fr, and intermediate results.
    # We'll use xmm1 for fl, and we can use xmm3? No, xmm3 is c2. We must preserve constants.
    # We can use the high registers (xmm8-xmm15) for temporaries, but they hold a and b.
    # We'll load fl and fr into xmm1 and a high register that we can spare.
    # For component 0, we don't need a1..a3, b1..b3 yet. We can use xmm9, xmm10, xmm11, xmm13, xmm14, xmm15 as temporaries.
    # Let's use xmm9 for fr0.

    # Re-do component 0 with available registers:
    # xmm8 = a0, xmm12 = b0.
    movsd   (%r8), %xmm1          # fl0
    movsd   (%r9), %xmm9          # fr0
    subsd   %xmm9, %xmm1          # xmm1 = fl0 - fr0
    mulsd   %xmm7, %xmm1          # xmm1 = r*(fl0-fr0)
    mulsd   %xmm4, %xmm1          # xmm1 = c3 * r*(fl0-fr0)   (c3 in xmm4)
    movapd  %xmm8, %xmm10         # u0 = a0
    movapd  %xmm12, %xmm11        # us = b0
    mulsd   %xmm2, %xmm10         # c1*u0
    mulsd   %xmm3, %xmm11         # c2*us
    addsd   %xmm11, %xmm10        # c1*u0 + c2*us
    addsd   %xmm1, %xmm10         # + c3_term
    movsd   %xmm10, (%rsp)        # u[0]

    # --- Component 1 (x-momentum) ---
    movsd   8(%rsi), %xmm9        # a1 (reload, but we have a1 in xmm9? We used xmm9 for fr0, so it's gone. We need to reload a1.)
    # Actually we saved a1 in xmm9 initially, but we overwrote it with fr0. We must reload a1 from memory.
    movsd   8(%rsi), %xmm9        # a1
    movsd   8(%rdx), %xmm11       # b1
    movsd   8(%r8), %xmm1         # fl1
    movsd   8(%r9), %xmm10        # fr1
    subsd   %xmm10, %xmm1         # fl1 - fr1
    mulsd   %xmm7, %xmm1
    mulsd   %xmm4, %xmm1          # c3_term
    mulsd   %xmm8, %xmm9          # u0 = a0*a1
    mulsd   %xmm12, %xmm11        # us = b0*b1
    mulsd   %xmm2, %xmm9          # c1*u0
    mulsd   %xmm3, %xmm11         # c2*us
    addsd   %xmm11, %xmm9
    addsd   %xmm1, %xmm9
    movsd   %xmm9, 8(%rsp)        # u[1]

    # --- Component 2 (y-momentum) ---
    movsd   16(%rsi), %xmm9       # a2
    movsd   16(%rdx), %xmm11      # b2
    movsd   16(%r8), %xmm1        # fl2
    movsd   16(%r9), %xmm10       # fr2
    subsd   %xmm10, %xmm1
    mulsd   %xmm7, %xmm1
    mulsd   %xmm4, %xmm1
    mulsd   %xmm8, %xmm9          # u0 = a0*a2
    mulsd   %xmm12, %xmm11        # us = b0*b2
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    addsd   %xmm1, %xmm9
    movsd   %xmm9, 16(%rsp)       # u[2]

    # --- Component 3 (z-momentum) ---
    movsd   24(%rsi), %xmm9       # a3
    movsd   24(%rdx), %xmm11      # b3
    movsd   24(%r8), %xmm1        # fl3
    movsd   24(%r9), %xmm10       # fr3
    subsd   %xmm10, %xmm1
    mulsd   %xmm7, %xmm1
    mulsd   %xmm4, %xmm1
    mulsd   %xmm8, %xmm9          # u0 = a0*a3
    mulsd   %xmm12, %xmm11        # us = b0*b3
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    addsd   %xmm1, %xmm9
    movsd   %xmm9, 24(%rsp)       # u[3]

    # --- Component 4 (energy) ---
    movsd   32(%rsi), %xmm9       # a4
    movsd   32(%rdx), %xmm11      # b4
    movsd   32(%r8), %xmm1        # fl4
    movsd   32(%r9), %xmm10       # fr4
    subsd   %xmm10, %xmm1
    mulsd   %xmm7, %xmm1
    mulsd   %xmm4, %xmm1
    mulsd   %xmm8, %xmm9          # u0 = a0*a4
    mulsd   %xmm12, %xmm11        # us = b0*b4
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    addsd   %xmm1, %xmm9
    movsd   %xmm9, 32(%rsp)       # u[4]

    # Now u[0..4] are on stack. Load them back for further computation.
    movsd   (%rsp), %xmm10        # u0
    movsd   8(%rsp), %xmm11       # u1
    movsd   16(%rsp), %xmm13      # u2
    movsd   24(%rsp), %xmm14      # u3
    movsd   32(%rsp), %xmm15      # u4

    # rho = max(u0, smalldens)
    movapd  %xmm10, %xmm8         # rho = u0
    maxsd   %xmm5, %xmm8          # rho = max(rho, smalldens)

    # vx = u1/rho, vy = u2/rho, vz = u3/rho, e = u4/rho
    divsd   %xmm8, %xmm11         # vx
    divsd   %xmm8, %xmm13         # vy
    divsd   %xmm8, %xmm14         # vz
    divsd   %xmm8, %xmm15         # e

    # e = max(e, smalle)
    maxsd   %xmm6, %xmm15         # e = max(e, smalle)

    # Compute ei = e - 0.5*(vx^2+vy^2+vz^2)
    # Save vx,vy,vz,e in registers that we can spare.
    # We have xmm9, xmm10, xmm12 free? xmm9 used for a4, xmm10 used for u0, xmm12 used for b0.
    # Let's use xmm9, xmm10, xmm12 for vx,vy,vz. xmm1 is free (was used for fl/fr).
    movapd  %xmm11, %xmm9         # vx
    movapd  %xmm13, %xmm10        # vy
    movapd  %xmm14, %xmm12        # vz
    movapd  %xmm15, %xmm1         # e (save e)

    # Square velocities
    mulsd   %xmm9, %xmm9          # vx^2
    mulsd   %xmm10, %xmm10        # vy^2
    mulsd   %xmm12, %xmm12        # vz^2
    addsd   %xmm10, %xmm9
    addsd   %xmm12, %xmm9         # vx^2+vy^2+vz^2
    mulsd   %xmm0, %xmm9          # 0.5 * sum

    # ei = e - 0.5*sum
    subsd   %xmm9, %xmm1          # ei = e - 0.5*sum
    maxsd   %xmm6, %xmm1          # ei = max(ei, smalle)

    # Now store results to s (rdx):
    # b[DENS]=rho, b[VELX]=vx, b[VELY]=vy, b[VELZ]=vz, b[ENER]=e, b[EINT]=ei
    movsd   %xmm8, (%rdx)         # rho
    movsd   %xmm11, 8(%rdx)       # vx (still in xmm11)
    movsd   %xmm13, 16(%rdx)      # vy
    movsd   %xmm14, 24(%rdx)      # vz
    movsd   %xmm15, 32(%rdx)      # e (still in xmm15)
    movsd   %xmm1, 40(%rdx)       # ei

    # Advance pointers
    add     $48, %rsi             # s0 += 6*8
    add     $48, %rdx             # s  += 6*8
    add     $40, %r8              # fl += 5*8
    add     $40, %r9              # fr += 5*8

    dec     %rdi
    jnz     .Lloop

.Lend:
    add     $48, %rsp
    ret

.size spark_rkupdate, .-spark_rkupdate

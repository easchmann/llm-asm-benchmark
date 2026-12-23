.section .rodata
.align 16
half:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
.align 16
spark_rkupdate:
    # ------------------------------------------------------------
    # Argument registers (System V AMD64 ABI):
    #   RDI = n (long)
    #   RSI = s0 (const double*)
    #   RDX = s  (double*)
    #   RCX = flux (const double*)
    #   XMM0 = dt, XMM1 = dx, XMM2 = c1, XMM3 = c2,
    #   XMM4 = c3, XMM5 = smalldens, XMM6 = smalle
    # ------------------------------------------------------------

    # Compute constants: r = dt/dx, cr = c3*r
    vdivsd  %xmm1, %xmm0, %xmm0          # xmm0 = r = dt/dx
    vmulsd  %xmm0, %xmm4, %xmm4          # xmm4 = cr = c3 * r

    # Broadcast constants to XMM0..XMM5 for vector use
    vmovddup %xmm2, %xmm0                # xmm0 = c1
    vmovddup %xmm3, %xmm1                # xmm1 = c2
    vmovddup %xmm4, %xmm2                # xmm2 = cr
    vmovddup %xmm5, %xmm3                # xmm3 = smalldens
    vmovddup %xmm6, %xmm4                # xmm4 = smalle
    vmovddup half(%rip), %xmm5           # xmm5 = 0.5

    # Initialize pointers
    mov     %rsi, %r8                    # r8 = s0_ptr
    mov     %rdx, %r9                    # r9 = s_ptr
    mov     %rcx, %r10                   # r10 = fl_ptr (flux + 40*i)
    lea     40(%rcx), %r11               # r11 = fr_ptr (flux + 40*(i+1))
    xor     %eax, %eax                   # i = 0

.align 16
.Lloop:
    # ---- Load s0 (a) -------------------------------------------------
    vmovupd (%r8), %xmm6                 # a_pair0: dens, velx
    vmovupd 16(%r8), %xmm7               # a_pair1: vely, velz
    vmovsd  32(%r8), %xmm8               # a_scal:  ener

    # ---- Compute u0 from a -------------------------------------------
    # u0_pair0 = (dens, dens*velx)
    vmovddup %xmm6, %xmm9                # (dens, dens)
    vmulpd  %xmm6, %xmm9, %xmm9          # (dens^2, dens*velx)
    vblendpd $2, %xmm6, %xmm9, %xmm10    # xmm10 = u0_pair0 = (dens, dens*velx)

    # u0_pair1 = (dens*vely, dens*velz)
    vmovddup %xmm6, %xmm9                # (dens, dens)
    vmulpd  %xmm7, %xmm9, %xmm11         # xmm11 = u0_pair1

    # u0_scal = dens*ener
    vmulsd  %xmm6, %xmm8, %xmm8          # xmm8 = u0_scal

    # ---- Load s (b) --------------------------------------------------
    vmovupd (%r9), %xmm6                 # b_pair0: dens, velx
    vmovupd 16(%r9), %xmm7               # b_pair1: vely, velz
    vmovsd  32(%r9), %xmm12              # b_scal:  ener

    # ---- Compute us from b -------------------------------------------
    # us_pair0 = (b_dens, b_dens*b_velx)
    vmovddup %xmm6, %xmm9                # (b_dens, b_dens)
    vmulpd  %xmm6, %xmm9, %xmm9          # (b_dens^2, b_dens*b_velx)
    vblendpd $2, %xmm6, %xmm9, %xmm13    # xmm13 = us_pair0

    # us_pair1 = (b_dens*b_vely, b_dens*b_velz)
    vmovddup %xmm6, %xmm9                # (b_dens, b_dens)
    vmulpd  %xmm7, %xmm9, %xmm14         # xmm14 = us_pair1

    # us_scal = b_dens*b_ener
    vmulsd  %xmm6, %xmm12, %xmm12        # xmm12 = us_scal

    # ---- Load flux and compute flux_diff = fl - fr -------------------
    vmovupd (%r10), %xmm6                # fl_pair0
    vmovupd 16(%r10), %xmm7              # fl_pair1
    vmovsd  32(%r10), %xmm15             # fl_scal

    vmovupd (%r11), %xmm9                # fr_pair0
    vsubpd  %xmm9, %xmm6, %xmm6          # flux_diff_pair0 = fl - fr
    vmovupd 16(%r11), %xmm9              # fr_pair1
    vsubpd  %xmm9, %xmm7, %xmm7          # flux_diff_pair1
    vmovsd  32(%r11), %xmm9              # fr_scal
    vsubsd  %xmm9, %xmm15, %xmm15        # flux_diff_scal

    # ---- term = cr * flux_diff ---------------------------------------
    vmulpd  %xmm2, %xmm6, %xmm6          # term_pair0
    vmulpd  %xmm2, %xmm7, %xmm7          # term_pair1
    vmulsd  %xmm2, %xmm15, %xmm15        # term_scal

    # ---- u = c1*u0 + c2*us + term ------------------------------------
    vmulpd  %xmm0, %xmm10, %xmm10        # c1*u0_pair0
    vmulpd  %xmm1, %xmm13, %xmm13        # c2*us_pair0
    vaddpd  %xmm13, %xmm10, %xmm10
    vaddpd  %xmm6, %xmm10, %xmm10        # u_pair0 = (rho, x-mom)

    vmulpd  %xmm0, %xmm11, %xmm11        # c1*u0_pair1
    vmulpd  %xmm1, %xmm14, %xmm14        # c2*us_pair1
    vaddpd  %xmm14, %xmm11, %xmm11
    vaddpd  %xmm7, %xmm11, %xmm11        # u_pair1 = (y-mom, z-mom)

    vmulsd  %xmm0, %xmm8, %xmm8          # c1*u0_scal
    vmulsd  %xmm1, %xmm12, %xmm12        # c2*us_scal
    vaddsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm15, %xmm8, %xmm8         # u_scal = energy

    # ---- rho = max(u[0], smalldens) ------------------------------------
    vmaxsd  %xmm3, %xmm10, %xmm10        # xmm10[0]=rho, xmm10[1]=x-mom

    # ---- Broadcast rho and divide ------------------------------------
    vmovddup %xmm10, %xmm9               # xmm9 = (rho, rho)
    vdivpd  %xmm9, %xmm10, %xmm10        # xmm10 = (1, vx)
    vdivpd  %xmm9, %xmm11, %xmm11        # xmm11 = (vy, vz)
    vdivsd  %xmm9, %xmm8, %xmm8          # xmm8 = e

    # ---- e = max(e, smalle) ------------------------------------------
    vmaxsd  %xmm4, %xmm8, %xmm8
    vmovapd %xmm8, %xmm14                # save e in xmm14 (was vmovsd, fixed)

    # ---- Prepare rho, vx for store: xmm10=(1,vx), xmm9=(rho,rho) -> blend to (rho,vx) ----
    vblendpd $1, %xmm10, %xmm9, %xmm10   # xmm10 = (rho, vx)

    # ---- ei = e - 0.5*(vx^2+vy^2+vz^2) -------------------------------
    # vx in xmm10[1] (high), vy in xmm11[0] (low), vz in xmm11[1] (high)
    vmovhlps %xmm10, %xmm10, %xmm12      # xmm12 = (vx, vx)
    vmovddup %xmm11, %xmm13              # xmm13 = (vy, vy)
    vmovhlps %xmm11, %xmm11, %xmm15      # xmm15 = (vz, vz)

    vmulsd  %xmm12, %xmm12, %xmm12       # vx^2
    vmulsd  %xmm13, %xmm13, %xmm13       # vy^2
    vmulsd  %xmm15, %xmm15, %xmm15       # vz^2
    vaddsd  %xmm13, %xmm12, %xmm12       # vx^2+vy^2
    vaddsd  %xmm15, %xmm12, %xmm12       # sum_sq
    vmulsd  %xmm5, %xmm12, %xmm12        # 0.5*sum_sq
    vsubsd  %xmm12, %xmm14, %xmm8        # ei = e - 0.5*sum_sq
    vmaxsd  %xmm4, %xmm8, %xmm8          # ei = max(ei, smalle)

    # ---- Store results to s ------------------------------------------
    vmovupd %xmm10, (%r9)                # rho, vx
    vmovupd %xmm11, 16(%r9)              # vy, vz
    vmovsd  %xmm14, 32(%r9)              # e
    vmovsd  %xmm8, 40(%r9)               # ei

    # ---- Next iteration ----------------------------------------------
    add     $48, %r8                     # s0 += 6*8
    add     $48, %r9                     # s  += 6*8
    add     $40, %r10                    # fl += 5*8
    add     $40, %r11                    # fr += 5*8
    inc     %rax
    cmp     %rdi, %rax
    jne     .Lloop

    ret

.size spark_rkupdate, .-spark_rkupdate

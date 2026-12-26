        .text
        .globl  spark_faceflux

# spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                double tiny, double smalldens, double smallpres, double cvisc,
#                double *flux)
# SysV: n=%rdi, q=%rsi, shock=%rdx, hybrid=%rcx, tiny=%xmm0, smalldens=%xmm1,
#       smallpres=%xmm2, cvisc=%xmm3, flux=%r8

spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        movq    %rdi, %r12          # n
        movq    %rsi, %r13          # q
        movq    %rdx, %r14          # shock
        movq    %rcx, %r15          # hybrid
        movsd   %xmm0, -8(%rbp)     # tiny
        movsd   %xmm1, -16(%rbp)    # smalldens
        movsd   %xmm2, -24(%rbp)    # smallpres
        movsd   %xmm3, -32(%rbp)    # cvisc
        movq    %r8, %rbx           # flux

        subq    $2048, %rsp

        xorl    %r11d, %r11d        # f = 0
.Lface_loop:
        cmpq    %r12, %r11
        jg      .Ldone

        # ---- Step 1 & 2: Reconstruction for left cell c = f-1 ----
        movq    %r11, %rax
        decq    %rax                # c = f-1
        movq    %rax, %rdi
        call    compute_coef_flat
        movsd   %xmm0, 160(%rsp)    # coef_left

        # Reconstruct right state (for Riemann left state)
        movq    %r11, %rax
        decq    %rax
        leaq    64(%rsp), %rdi      # dest right
        movq    %rax, %rsi          # c
        movsd   160(%rsp), %xmm0    # pass coefficient
        call    reconstruction_right
        # Now rsp+64..119 = right face of cell f-1 = left state for Riemann

        # ---- Reconstruction for right cell c = f ----
        movq    %r11, %rax
        movq    %rax, %rdi
        call    compute_coef_flat
        movsd   %xmm0, 168(%rsp)    # coef_right

        # Reconstruct left state (for Riemann right state)
        movq    %r11, %rax
        leaq    0(%rsp), %rdi       # dest left
        movq    %rax, %rsi          # c
        movsd   168(%rsp), %xmm0
        call    reconstruction_left
        # Now rsp+0..55 = left face of cell f = right state for Riemann

        # ---- Step 3: Riemann solver ----
        movsd   64(%rsp), %xmm0     # rhoL
        movsd   -8(%rbp), %xmm1     # tiny
        ucomisd %xmm1, %xmm0
        jbe     .Lzero_flux_face
        movsd   0(%rsp), %xmm0      # rhoR
        ucomisd %xmm1, %xmm0
        jbe     .Lzero_flux_face
        movsd   96(%rsp), %xmm0     # pL (index 4)
        ucomisd %xmm1, %xmm0
        jbe     .Lzero_flux_face
        movsd   32(%rsp), %xmm0     # pR (index 4)
        ucomisd %xmm1, %xmm0
        jbe     .Lzero_flux_face

        # Left side
        movsd   64(%rsp), %xmm0     # rhoL
        movsd   72(%rsp), %xmm1     # uL
        movsd   80(%rsp), %xmm2     # vL
        movsd   88(%rsp), %xmm3     # wL
        movsd   96(%rsp), %xmm4     # pL
        movsd   104(%rsp), %xmm5    # gamL
        movsd   112(%rsp), %xmm6    # eL

        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7        # csL
        movsd   %xmm7, 208(%rsp)

        movsd   %xmm0, 288(%rsp)    # rho
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 296(%rsp)    # rho*u
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 304(%rsp)    # rho*v
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 312(%rsp)    # rho*w
        movapd  %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm8, %xmm9
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm9, %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   .Lhalf(%rip), %xmm8
        addsd   %xmm6, %xmm8
        movsd   %xmm8, 320(%rsp)    # E

        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 368(%rsp)    # rho*u
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 376(%rsp)    # rho*u^2+p
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 384(%rsp)    # rho*u*v
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 392(%rsp)    # rho*u*w
        movsd   320(%rsp), %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 400(%rsp)    # (E+p)*u

        # Right side
        movsd   0(%rsp), %xmm0      # rhoR
        movsd   8(%rsp), %xmm1      # uR
        movsd   16(%rsp), %xmm2     # vR
        movsd   24(%rsp), %xmm3     # wR
        movsd   32(%rsp), %xmm4     # pR
        movsd   40(%rsp), %xmm5     # gamR
        movsd   48(%rsp), %xmm6     # eR

        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7        # csR
        movsd   %xmm7, 216(%rsp)

        movsd   %xmm0, 328(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 336(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 344(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 352(%rsp)
        movapd  %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm8, %xmm9
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm9, %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   .Lhalf(%rip), %xmm8
        addsd   %xmm6, %xmm8
        movsd   %xmm8, 360(%rsp)

        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 408(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 416(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 424(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 432(%rsp)
        movsd   360(%rsp), %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm1, %xmm8
        movsd   %xmm8, 440(%rsp)

        # Davis wave speeds
        movsd   72(%rsp), %xmm0     # uL
        subsd   208(%rsp), %xmm0    # uL-csL
        movsd   8(%rsp), %xmm1      # uR
        subsd   216(%rsp), %xmm1    # uR-csR
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 176(%rsp)    # SL

        movsd   72(%rsp), %xmm0
        addsd   208(%rsp), %xmm0
        movsd   8(%rsp), %xmm1
        addsd   216(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 184(%rsp)    # SR

        # Check hybrid + shock flag
        cmpq    $0, %r15
        je      .Lnonhybrid_path

        movq    %r11, %rax
        decq    %rax
        leaq    (%r14,%rax,8), %rax
        movq    (%rax), %rcx
        testq   %rcx, %rcx
        jne     .Lhybrid_path
        movq    %r11, %rax
        leaq    (%r14,%rax,8), %rax
        movq    (%rax), %rcx
        testq   %rcx, %rcx
        jne     .Lhybrid_path
        jmp     .Lnonhybrid_path

.Lhybrid_path:
        movsd   176(%rsp), %xmm0    # SL
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Luse_left_phys_flux
        movsd   184(%rsp), %xmm0    # SR
        ucomisd %xmm0, %xmm1
        ja      .Luse_right_phys_flux
        # HLL middle
        movsd   184(%rsp), %xmm0    # SR
        movsd   176(%rsp), %xmm1    # SL
        movapd  %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax
        movq    $0, %rcx
.Lhll_loop:
        movsd   368(%rsp,%rcx,8), %xmm3   # FL
        movsd   408(%rsp,%rcx,8), %xmm4   # FR
        movapd  %xmm0, %xmm5
        mulsd   %xmm3, %xmm5              # SR*FL
        movapd  %xmm1, %xmm6
        mulsd   %xmm4, %xmm6              # SL*FR
        subsd   %xmm6, %xmm5              # SR*FL - SL*FR
        movsd   328(%rsp,%rcx,8), %xmm6   # UR
        movsd   288(%rsp,%rcx,8), %xmm7   # UL
        subsd   %xmm7, %xmm6              # UR-UL
        movapd  %xmm0, %xmm7
        mulsd   %xmm1, %xmm7              # SL*SR
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, (%rax,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lhll_loop
        jmp     .Lviscosity

.Lnonhybrid_path:
        movsd   176(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Luse_left_phys_flux

        movsd   184(%rsp), %xmm0    # SR
        subsd   8(%rsp), %xmm0      # SR-uR
        mulsd   0(%rsp), %xmm0      # rhoR*(SR-uR)
        movsd   176(%rsp), %xmm1    # SL
        subsd   72(%rsp), %xmm1     # SL-uL
        mulsd   64(%rsp), %xmm1     # rhoL*(SL-uL)
        movapd  %xmm0, %xmm2
        subsd   %xmm1, %xmm2        # denominator
        movapd  %xmm0, %xmm3
        mulsd   8(%rsp), %xmm3      # rhoR*uR*(SR-uR)
        movapd  %xmm1, %xmm4
        mulsd   72(%rsp), %xmm4     # rhoL*uL*(SL-uL)
        subsd   %xmm4, %xmm3
        addsd   96(%rsp), %xmm3     # + pL
        subsd   32(%rsp), %xmm3     # - pR
        divsd   %xmm2, %xmm3
        movsd   %xmm3, 192(%rsp)    # qs

        movapd  %xmm1, %xmm4
        mulsd   %xmm3, %xmm4        # rhoL*(SL-uL)*qs
        subsd   72(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   96(%rsp), %xmm3
        movsd   %xmm3, 200(%rsp)    # ps

        movsd   192(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jae     .Luse_left_star

        movsd   184(%rsp), %xmm0
        ucomisd %xmm1, %xmm0
        jae     .Luse_right_star

        jmp     .Luse_right_phys_flux

.Luse_left_phys_flux:
        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax
        movsd   368(%rsp), %xmm0
        movsd   %xmm0, (%rax)
        movsd   376(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   384(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   400(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)
        jmp     .Lviscosity

.Luse_right_phys_flux:
        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax
        movsd   408(%rsp), %xmm0
        movsd   %xmm0, (%rax)
        movsd   416(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   424(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   432(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   440(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)
        jmp     .Lviscosity

.Luse_left_star:
        movsd   176(%rsp), %xmm0    # S = SL
        movsd   192(%rsp), %xmm1    # qs
        movapd  %xmm0, %xmm2
        subsd   72(%rsp), %xmm2     # S-uL
        movapd  %xmm0, %xmm3
        subsd   %xmm1, %xmm3        # S-qs
        divsd   %xmm3, %xmm2        # r

        movsd   64(%rsp), %xmm3     # rhoL
        mulsd   %xmm2, %xmm3        # rho*r
        movsd   %xmm3, 448(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 456(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   80(%rsp), %xmm4
        movsd   %xmm4, 464(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   88(%rsp), %xmm4
        movsd   %xmm4, 472(%rsp)
        movsd   320(%rsp), %xmm4    # EL
        mulsd   %xmm2, %xmm4
        movsd   200(%rsp), %xmm5    # ps
        mulsd   %xmm1, %xmm5        # ps*qs
        movsd   96(%rsp), %xmm6
        mulsd   72(%rsp), %xmm6     # pL*uL
        subsd   %xmm6, %xmm5
        movsd   176(%rsp), %xmm6
        subsd   192(%rsp), %xmm6
        divsd   %xmm6, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, 480(%rsp)

        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax
        movq    $0, %rcx
.Lleft_star_loop:
        movsd   368(%rsp,%rcx,8), %xmm0
        movsd   448(%rsp,%rcx,8), %xmm1
        subsd   288(%rsp,%rcx,8), %xmm1
        mulsd   176(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rax,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lleft_star_loop
        jmp     .Lviscosity

.Luse_right_star:
        movsd   184(%rsp), %xmm0    # S = SR
        movsd   192(%rsp), %xmm1    # qs
        movapd  %xmm0, %xmm2
        subsd   8(%rsp), %xmm2      # S-uR
        movapd  %xmm0, %xmm3
        subsd   %xmm1, %xmm3        # S-qs
        divsd   %xmm3, %xmm2        # r

        movsd   0(%rsp), %xmm3      # rhoR
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 448(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 456(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   16(%rsp), %xmm4
        movsd   %xmm4, 464(%rsp)
        movapd  %xmm3, %xmm4
        mulsd   24(%rsp), %xmm4
        movsd   %xmm4, 472(%rsp)
        movsd   360(%rsp), %xmm4    # ER
        mulsd   %xmm2, %xmm4
        movsd   200(%rsp), %xmm5    # ps
        mulsd   %xmm1, %xmm5
        movsd   32(%rsp), %xmm6
        mulsd   8(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        movsd   184(%rsp), %xmm6
        subsd   192(%rsp), %xmm6
        divsd   %xmm6, %xmm5
        addsd   %xmm5, %xmm4
        movsd   %xmm4, 480(%rsp)

        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax
        movq    $0, %rcx
.Lright_star_loop:
        movsd   408(%rsp,%rcx,8), %xmm0
        movsd   448(%rsp,%rcx,8), %xmm1
        subsd   328(%rsp,%rcx,8), %xmm1
        mulsd   184(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%rax,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jne     .Lright_star_loop
        jmp     .Lviscosity

.Lzero_flux_face:
        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%rax)
        movsd   %xmm0, 8(%rax)
        movsd   %xmm0, 16(%rax)
        movsd   %xmm0, 24(%rax)
        movsd   %xmm0, 32(%rax)
        jmp     .Lviscosity

.Lviscosity:
        # Step 4: viscosity using original cell values (from q)
        # A = cell f-1, B = cell f
        movq    %r11, %rax
        decq    %rax
        imulq   $7, %rax, %rax
        leaq    (%r13,%rax,8), %rax   # &q[7*(f-1)]
        movsd   (%rax), %xmm0         # rhoA
        movsd   8(%rax), %xmm1        # uA
        movsd   16(%rax), %xmm2       # vA
        movsd   24(%rax), %xmm3       # wA
        movsd   48(%rax), %xmm4       # eintA

        movq    %r11, %rax
        imulq   $7, %rax, %rax
        leaq    (%r13,%rax,8), %rax   # &q[7*f]
        movsd   (%rax), %xmm5         # rhoB
        movsd   8(%rax), %xmm6        # uB
        movsd   16(%rax), %xmm7       # vB
        movsd   24(%rax), %xmm8       # wB
        movsd   48(%rax), %xmm9       # eintB

        # nu = cvisc * max(uA - uB, 0)
        movapd  %xmm1, %xmm10
        subsd   %xmm6, %xmm10
        xorpd   %xmm11, %xmm11
        maxsd   %xmm11, %xmm10
        mulsd   -32(%rbp), %xmm10     # * cvisc
        movsd   %xmm10, 224(%rsp)     # nu

        movq    %r11, %rax
        imulq   $5, %rax, %rax
        leaq    (%rbx,%rax,8), %rax

        # mass: nu*(rhoA - rhoB)
        movapd  %xmm0, %xmm11
        subsd   %xmm5, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   (%rax), %xmm11
        movsd   %xmm11, (%rax)

        # x-mom: nu*(rhoA*uA - rhoB*uB)
        movapd  %xmm0, %xmm11
        mulsd   %xmm1, %xmm11
        movapd  %xmm5, %xmm12
        mulsd   %xmm6, %xmm12
        subsd   %xmm12, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   8(%rax), %xmm11
        movsd   %xmm11, 8(%rax)

        # y-mom: nu*(rhoA*vA - rhoB*vB)
        movapd  %xmm0, %xmm11
        mulsd   %xmm2, %xmm11
        movapd  %xmm5, %xmm12
        mulsd   %xmm7, %xmm12
        subsd   %xmm12, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   16(%rax), %xmm11
        movsd   %xmm11, 16(%rax)

        # z-mom: nu*(rhoA*wA - rhoB*wB)
        movapd  %xmm0, %xmm11
        mulsd   %xmm3, %xmm11
        movapd  %xmm5, %xmm12
        mulsd   %xmm8, %xmm12
        subsd   %xmm12, %xmm11
        mulsd   %xmm10, %xmm11
        addsd   24(%rax), %xmm11
        movsd   %xmm11, 24(%rax)

        # energy: nu*(rhoA*(uA^2+vA^2+wA^2)/2 + eA - (rhoB*(...)/2 + eB))
        movapd  %xmm1, %xmm11
        mulsd   %xmm1, %xmm11
        movapd  %xmm2, %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movapd  %xmm3, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm0, %xmm11
        mulsd   .Lhalf(%rip), %xmm11
        addsd   %xmm4, %xmm11

        movapd  %xmm6, %xmm12
        mulsd   %xmm6, %xmm12
        movapd  %xmm7, %xmm13
        mulsd   %xmm7, %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm8, %xmm13
        mulsd   %xmm8, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm5, %xmm12
        mulsd   .Lhalf(%rip), %xmm12
        addsd   %xmm9, %xmm12

        movapd  %xmm11, %xmm13
        subsd   %xmm12, %xmm13
        mulsd   %xmm10, %xmm13
        addsd   32(%rax), %xmm13
        movsd   %xmm13, 32(%rax)

        incq    %r11
        jmp     .Lface_loop

.Ldone:
        addq    $2048, %rsp
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

# ------------------------------------------------------------------
compute_coef_flat:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        subq    $8, %rsp

        movq    %rdi, %r12          # c
        movsd   .Lc1(%rip), %xmm15  # min = 1.0

        # j = c-1
        movq    %r12, %r13
        decq    %r13
        movq    %r13, %rdi
        call    flatten_val
        minsd   %xmm0, %xmm15

        # j = c
        movq    %r12, %r13
        movq    %r13, %rdi
        call    flatten_val
        minsd   %xmm0, %xmm15

        # j = c+1
        movq    %r12, %r13
        incq    %r13
        movq    %r13, %rdi
        call    flatten_val
        minsd   %xmm0, %xmm15

        movapd  %xmm15, %xmm0
        addq    $8, %rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

flatten_val:
        # rdi = j, uses q in r13
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        subq    $16, %rsp

        movq    %rdi, %r12          # j

        # d = |p(j+1) - p(j-1)|  (pressure is index 4)
        movq    %r12, %rax
        incq    %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm0   # p(j+1)
        movq    %r12, %rax
        decq    %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm1   # p(j-1)
        subsd   %xmm1, %xmm0
        movsd   .Labs_mask(%rip), %xmm1
        andpd   %xmm1, %xmm0           # d = |...|

        # denominator = |p(j+2) - p(j-2)|, min 1e-99
        movq    %r12, %rax
        addq    $2, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm1   # p(j+2)
        movq    %r12, %rax
        subq    $2, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm2   # p(j-2)
        subsd   %xmm2, %xmm1
        movsd   .Labs_mask(%rip), %xmm2
        andpd   %xmm2, %xmm1
        movsd   .L1e_99(%rip), %xmm2
        maxsd   %xmm2, %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, -8(%rbp)        # beta

        # z = d / (gamma * p(j))
        movq    %r12, %rax
        addq    $5, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm1   # gamma(j)  index 5
        movq    %r12, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm2   # p(j)
        mulsd   %xmm2, %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, -16(%rbp)       # z

        # Check x-velocity condition
        movq    %r12, %rax
        incq    %rax
        addq    $1, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm0   # u(j+1)
        movq    %r12, %rax
        decq    %rax
        addq    $1, %rax
        imulq   $7, %rax, %rax
        movsd   (%r13,%rax,8), %xmm1   # u(j-1)
        ucomisd %xmm1, %xmm0
        jae     .Lflatten_val_one

        # beta term: clamp((0.85 - beta)/(0.85-0.75), 0, 1)
        movsd   .Lc0_85(%rip), %xmm0
        subsd   -8(%rbp), %xmm0
        divsd   .Lc0_10(%rip), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        movsd   .Lc1(%rip), %xmm1
        minsd   %xmm1, %xmm0

        # z term: min((0.75 - z)/(0.75-0.25), 1)
        movsd   .Lc0_75(%rip), %xmm1
        subsd   -16(%rbp), %xmm1
        divsd   .Lc0_50(%rip), %xmm1
        movsd   .Lc1(%rip), %xmm2
        minsd   %xmm2, %xmm1

        # max of the two
        maxsd   %xmm1, %xmm0
        jmp     .Lflatten_done

.Lflatten_val_one:
        movsd   .Lc1(%rip), %xmm0

.Lflatten_done:
        addq    $16, %rsp
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

# ------------------------------------------------------------------
# reconstruction_right: computes right face of cell c
# rdi = dest, rsi = c, xmm0 = coefficient
reconstruction_right:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        subq    $8, %rsp

        movq    %rdi, %r12          # dest
        movq    %rsi, %r13          # c
        movsd   %xmm0, %xmm14       # coef

        movq    $0, %r14
.Lrecon_right_var:
        # load s0..s4 from q[7*(c-2+4)+v] ... i.e., q[7*(c+2)+v] for c-2 (with guard offset 4)
        # We need q_index = c + (offset-2) + 4 = c + offset + 2
        # s0: offset -2
        movq    %r13, %rax
        subq    $2, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm0   # s0

        movq    %r13, %rax
        subq    $1, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm1   # s1

        movq    %r13, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm2   # s2

        movq    %r13, %rax
        addq    $1, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm3   # s3

        movq    %r13, %rax
        addq    $2, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm4   # s4

        # Compute b1, b2, b3
        # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
        movapd  %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .Lc2(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc13_12(%rip), %xmm5
        movapd  %xmm0, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .Lc4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   .Lc3(%rip), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -8(%rbp)        # b1

        # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
        movapd  %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Lc2(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc13_12(%rip), %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -16(%rbp)       # b2

        # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
        movapd  %xmm2, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .Lc2(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc13_12(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Lc3(%rip), %xmm6
        movapd  %xmm3, %xmm7
        mulsd   .Lc4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -24(%rbp)       # b3

        # tau = |b1-b3|
        movsd   -8(%rbp), %xmm5
        subsd   -24(%rbp), %xmm5
        movsd   .Labs_mask(%rip), %xmm6
        andpd   %xmm6, %xmm5
        movsd   %xmm5, -32(%rbp)       # tau

        # c1 = 1 + tau/(b1+1e-36), c2, c3
        movsd   -8(%rbp), %xmm6
        addsd   .Lc1e_36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lc1(%rip), %xmm7
        movsd   %xmm7, -40(%rbp)       # c1

        movsd   -16(%rbp), %xmm6
        addsd   .Lc1e_36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lc1(%rip), %xmm7
        movsd   %xmm7, -48(%rbp)       # c2

        movsd   -24(%rbp), %xmm6
        addsd   .Lc1e_36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lc1(%rip), %xmm7
        movsd   %xmm7, -56(%rbp)       # c3

        # weighted sum for right: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3
        movsd   -40(%rbp), %xmm5
        mulsd   .Lc0_1(%rip), %xmm5
        movsd   -48(%rbp), %xmm6
        mulsd   .Lc0_6(%rip), %xmm6
        movsd   -56(%rbp), %xmm7
        mulsd   .Lc0_3(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8        # sum_w

        # sum1 = (2s0-7s1+11s2)/6
        movapd  %xmm0, %xmm9
        mulsd   .Lc2(%rip), %xmm9
        movapd  %xmm1, %xmm10
        mulsd   .Lc7(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   .Lc11(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   .Lc6(%rip), %xmm9

        # sum2 = (-s1+5s2+2s3)/6
        movapd  %xmm1, %xmm10
        mulsd   .Lc_1(%rip), %xmm10
        movapd  %xmm2, %xmm11
        mulsd   .Lc5(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm3, %xmm11
        mulsd   .Lc2(%rip), %xmm11
        addsd   %xmm11, %xmm10
        divsd   .Lc6(%rip), %xmm10

        # sum3 = (2s2+5s3-s4)/6
        movapd  %xmm2, %xmm11
        mulsd   .Lc2(%rip), %xmm11
        movapd  %xmm3, %xmm12
        mulsd   .Lc5(%rip), %xmm12
        addsd   %xmm12, %xmm11
        movapd  %xmm4, %xmm12
        mulsd   .Lc_1(%rip), %xmm12
        addsd   %xmm12, %xmm11
        divsd   .Lc6(%rip), %xmm11

        movapd  %xmm9, %xmm12
        mulsd   %xmm5, %xmm12
        movapd  %xmm10, %xmm13
        mulsd   %xmm6, %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm11, %xmm13
        mulsd   %xmm7, %xmm13
        addsd   %xmm13, %xmm12
        divsd   %xmm8, %xmm12       # right_unmixed

        # mix with s2: value = coef*val + (1-coef)*s2
        movapd  %xmm12, %xmm13
        mulsd   %xmm14, %xmm13
        movapd  %xmm2, %xmm15
        mulsd   %xmm14, %xmm15
        movapd  %xmm2, %xmm0
        subsd   %xmm15, %xmm0
        addsd   %xmm13, %xmm0       # final value

        movsd   %xmm0, (%r12,%r14,8)

        incq    %r14
        cmpq    $7, %r14
        jne     .Lrecon_right_var

        addq    $8, %rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

# ------------------------------------------------------------------
# reconstruction_left: computes left face of cell c
# rdi = dest, rsi = c, xmm0 = coefficient
reconstruction_left:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        subq    $8, %rsp

        movq    %rdi, %r12          # dest
        movq    %rsi, %r13          # c
        movsd   %xmm0, %xmm14       # coef

        movq    $0, %r14
.Lrecon_left_var:
        # load s0..s4
        movq    %r13, %rax
        subq    $2, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm0   # s0

        movq    %r13, %rax
        subq    $1, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm1   # s1

        movq    %r13, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm2   # s2

        movq    %r13, %rax
        addq    $1, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm3   # s3

        movq    %r13, %rax
        addq    $2, %rax
        addq    $4, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   (%r13,%rax,8), %xmm4   # s4

        # b1,b2,b3 same as before
        movapd  %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   .Lc2(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc13_12(%rip), %xmm5
        movapd  %xmm0, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .Lc4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   .Lc3(%rip), %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -8(%rbp)

        movapd  %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Lc2(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc13_12(%rip), %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -16(%rbp)

        movapd  %xmm2, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   .Lc2(%rip), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc13_12(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulsd   .Lc3(%rip), %xmm6
        movapd  %xmm3, %xmm7
        mulsd   .Lc4(%rip), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -24(%rbp)

        movsd   -8(%rbp), %xmm5
        subsd   -24(%rbp), %xmm5
        movsd   .Labs_mask(%rip), %xmm6
        andpd   %xmm6, %xmm5
        movsd   %xmm5, -32(%rbp)

        movsd   -8(%rbp), %xmm6
        addsd   .Lc1e_36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lc1(%rip), %xmm7
        movsd   %xmm7, -40(%rbp)

        movsd   -16(%rbp), %xmm6
        addsd   .Lc1e_36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lc1(%rip), %xmm7
        movsd   %xmm7, -48(%rbp)

        movsd   -24(%rbp), %xmm6
        addsd   .Lc1e_36(%rip), %xmm6
        movapd  %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .Lc1(%rip), %xmm7
        movsd   %xmm7, -56(%rbp)

        # weights for left: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
        movsd   -40(%rbp), %xmm5
        mulsd   .Lc0_3(%rip), %xmm5
        movsd   -48(%rbp), %xmm6
        mulsd   .Lc0_6(%rip), %xmm6
        movsd   -56(%rbp), %xmm7
        mulsd   .Lc0_1(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8        # sum_w

        # sum1 = (-s0+5s1+2s2)/6
        movapd  %xmm0, %xmm9
        mulsd   .Lc_1(%rip), %xmm9
        movapd  %xmm1, %xmm10
        mulsd   .Lc5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   .Lc2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   .Lc6(%rip), %xmm9

        # sum2 = (2s1+5s2-s3)/6
        movapd  %xmm1, %xmm10
        mulsd   .Lc2(%rip), %xmm10
        movapd  %xmm2, %xmm11
        mulsd   .Lc5(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm3, %xmm11
        mulsd   .Lc_1(%rip), %xmm11
        addsd   %xmm11, %xmm10
        divsd   .Lc6(%rip), %xmm10

        # sum3 = (11s2-7s3+2s4)/6
        movapd  %xmm2, %xmm11
        mulsd   .Lc11(%rip), %xmm11
        movapd  %xmm3, %xmm12
        mulsd   .Lc7(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movapd  %xmm4, %xmm12
        mulsd   .Lc2(%rip), %xmm12
        addsd   %xmm12, %xmm11
        divsd   .Lc6(%rip), %xmm11

        movapd  %xmm9, %xmm12
        mulsd   %xmm5, %xmm12
        movapd  %xmm10, %xmm13
        mulsd   %xmm6, %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm11, %xmm13
        mulsd   %xmm7, %xmm13
        addsd   %xmm13, %xmm12
        divsd   %xmm8, %xmm12

        # mix with s2
        movapd  %xmm12, %xmm13
        mulsd   %xmm14, %xmm13
        movapd  %xmm2, %xmm15
        mulsd   %xmm14, %xmm15
        movapd  %xmm2, %xmm0
        subsd   %xmm15, %xmm0
        addsd   %xmm13, %xmm0

        movsd   %xmm0, (%r12,%r14,8)

        incq    %r14
        cmpq    $7, %r14
        jne     .Lrecon_left_var

        addq    $8, %rsp
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .section .rodata
.Lhalf:     .double 0.5
.Lc1:       .double 1.0
.Lc0_85:    .double 0.85
.Lc0_75:    .double 0.75
.Lc0_25:    .double 0.25
.Lc0_10:    .double 0.10
.Lc0_50:    .double 0.50
.Lc1e_36:   .double 1e-36
.Lc13_12:   .double 1.0833333333333333
.Lc1_4:     .double 0.25
.Lc_1:      .double -1.0
.Lc2:       .double 2.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc0_1:     .double 0.1
.Lc0_3:     .double 0.3
.Lc0_6:     .double 0.6
.L1e_99:    .double 1e-99
.Labs_mask: .quad 0x7fffffffffffffff
        .text

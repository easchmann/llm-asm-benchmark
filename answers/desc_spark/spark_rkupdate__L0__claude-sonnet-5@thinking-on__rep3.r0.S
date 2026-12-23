    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Integer args:
    #   rdi = n
    #   rsi = s0
    #   rdx = s
    #   rcx = flux
    # FP args:
    #   xmm0 = dt
    #   xmm1 = dx
    #   xmm2 = c1
    #   xmm3 = c2
    #   xmm4 = c3
    #   xmm5 = smalldens
    #   xmm6 = smalle

    divsd   %xmm1, %xmm0        # xmm0 = r = dt/dx
    mulsd   %xmm0, %xmm4        # xmm4 = c3r = c3 * r

    movsd   .LC_half(%rip), %xmm1   # xmm1 = 0.5 (persistent)

    # Persistent registers for the whole loop:
    #   xmm1 = 0.5
    #   xmm2 = c1
    #   xmm3 = c2
    #   xmm4 = c3r
    #   xmm5 = smalldens
    #   xmm6 = smalle

    testq   %rdi, %rdi
    jz      .Ldone

.Lloop:
    movsd   (%rsi), %xmm7        # A0 = a[DENS]
    movsd   (%rdx), %xmm0        # B0 = b[DENS]

    # ---- v = 0 (DENS) ----
    movapd  %xmm7, %xmm13        # u0v = a0
    mulsd   %xmm2, %xmm13        # c1*u0v
    movapd  %xmm0, %xmm14        # usv = b0
    mulsd   %xmm3, %xmm14        # c2*usv
    addsd   %xmm14, %xmm13
    movsd   40(%rcx), %xmm15     # fr0
    subsd   (%rcx), %xmm15       # fdiff0 = fr0 - fl0
    mulsd   %xmm4, %xmm15        # c3r*fdiff0
    subsd   %xmm15, %xmm13       # u0
    movapd  %xmm13, %xmm8        # U0

    # ---- v = 1 (VELX) ----
    movsd   8(%rsi), %xmm13
    mulsd   %xmm7, %xmm13        # a0*a1
    mulsd   %xmm2, %xmm13        # c1*u0v
    movsd   8(%rdx), %xmm14
    mulsd   %xmm0, %xmm14        # b0*b1
    mulsd   %xmm3, %xmm14        # c2*usv
    addsd   %xmm14, %xmm13
    movsd   48(%rcx), %xmm15
    subsd   8(%rcx), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm9        # U1

    # ---- v = 2 (VELY) ----
    movsd   16(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   16(%rdx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   56(%rcx), %xmm15
    subsd   16(%rcx), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm10       # U2

    # ---- v = 3 (VELZ) ----
    movsd   24(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   24(%rdx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   64(%rcx), %xmm15
    subsd   24(%rcx), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm11       # U3

    # ---- v = 4 (ENER) ----
    movsd   32(%rsi), %xmm13
    mulsd   %xmm7, %xmm13
    mulsd   %xmm2, %xmm13
    movsd   32(%rdx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   72(%rcx), %xmm15
    subsd   32(%rcx), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm12       # U4

    # rho = max(u0, smalldens)
    maxsd   %xmm5, %xmm8

    # vx, vy, vz = u1/rho, u2/rho, u3/rho ; e = u4/rho
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11
    divsd   %xmm8, %xmm12

    # e = max(e, smalle)
    maxsd   %xmm6, %xmm12

    # sumsq = vx^2 + vy^2 + vz^2
    movapd  %xmm9, %xmm13
    mulsd   %xmm9, %xmm13
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13

    mulsd   %xmm1, %xmm13        # 0.5 * sumsq

    movapd  %xmm12, %xmm14       # copy of e
    subsd   %xmm13, %xmm14       # ei = e - 0.5*sumsq
    maxsd   %xmm6, %xmm14        # eint = max(ei, smalle)

    # store results
    movsd   %xmm8, (%rdx)
    movsd   %xmm9, 8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm14, 40(%rdx)

    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx

    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.LC_half:
    .double 0.5

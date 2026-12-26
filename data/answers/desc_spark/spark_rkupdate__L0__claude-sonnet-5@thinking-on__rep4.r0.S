    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle
    testq   %rdi, %rdi
    jz      .Ldone0

    divsd   %xmm1, %xmm0        # r = dt / dx
    movsd   %xmm0, %xmm8        # xmm8 = r
    movsd   %xmm2, %xmm9        # xmm9 = c1
    movsd   %xmm3, %xmm10       # xmm10 = c2
    movsd   %xmm4, %xmm11       # xmm11 = c3
    movsd   %xmm5, %xmm12       # xmm12 = smalldens
    movsd   %xmm6, %xmm13       # xmm13 = smalle

    movq    %rsi, %r8           # a pointer into s0
    movq    %rdx, %r9           # b pointer into s
    movq    %rcx, %r10          # fl pointer into flux
    movq    %rdi, %r11          # loop counter

    sub     $40, %rsp           # local u[5] array

.Lloop:
    # ---- v = 0 : DENS ----
    movsd   (%r8), %xmm0        # a.dens = u0[0]
    movsd   (%r9), %xmm1        # b.dens = us[0]
    mulsd   %xmm9, %xmm0        # c1*u0[0]
    mulsd   %xmm10, %xmm1       # c2*us[0]
    addsd   %xmm1, %xmm0
    movsd   40(%r10), %xmm1     # fr[0]
    subsd   (%r10), %xmm1       # diff = fr[0]-fl[0]
    mulsd   %xmm8, %xmm1        # r*diff
    mulsd   %xmm11, %xmm1       # c3*r*diff
    subsd   %xmm1, %xmm0        # u[0]
    movsd   %xmm0, (%rsp)

    # ---- v = 1 : VELX (x-momentum) ----
    movsd   (%r8), %xmm0
    mulsd   8(%r8), %xmm0       # a.dens*a.velx = u0[1]
    movsd   (%r9), %xmm1
    mulsd   8(%r9), %xmm1       # b.dens*b.velx = us[1]
    mulsd   %xmm9, %xmm0
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   48(%r10), %xmm1     # fr[1]
    subsd   8(%r10), %xmm1      # fl[1]
    mulsd   %xmm8, %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rsp)

    # ---- v = 2 : VELY (y-momentum) ----
    movsd   (%r8), %xmm0
    mulsd   16(%r8), %xmm0
    movsd   (%r9), %xmm1
    mulsd   16(%r9), %xmm1
    mulsd   %xmm9, %xmm0
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%r10), %xmm1     # fr[2]
    subsd   16(%r10), %xmm1     # fl[2]
    mulsd   %xmm8, %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rsp)

    # ---- v = 3 : VELZ (z-momentum) ----
    movsd   (%r8), %xmm0
    mulsd   24(%r8), %xmm0
    movsd   (%r9), %xmm1
    mulsd   24(%r9), %xmm1
    mulsd   %xmm9, %xmm0
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%r10), %xmm1     # fr[3]
    subsd   24(%r10), %xmm1     # fl[3]
    mulsd   %xmm8, %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rsp)

    # ---- v = 4 : ENER ----
    movsd   (%r8), %xmm0
    mulsd   32(%r8), %xmm0
    movsd   (%r9), %xmm1
    mulsd   32(%r9), %xmm1
    mulsd   %xmm9, %xmm0
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%r10), %xmm1     # fr[4]
    subsd   32(%r10), %xmm1     # fl[4]
    mulsd   %xmm8, %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rsp)

    # ---- finalize ----
    movsd   (%rsp), %xmm0
    maxsd   %xmm12, %xmm0       # rho = max(u[0], smalldens)

    movsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1        # vx = u[1]/rho

    movsd   16(%rsp), %xmm3
    divsd   %xmm0, %xmm3        # vy = u[2]/rho

    movsd   24(%rsp), %xmm4
    divsd   %xmm0, %xmm4        # vz = u[3]/rho

    movsd   32(%rsp), %xmm5
    divsd   %xmm0, %xmm5        # e = u[4]/rho
    maxsd   %xmm13, %xmm5       # e = max(e, smalle)

    movapd  %xmm1, %xmm6
    mulsd   %xmm6, %xmm6        # vx*vx
    movapd  %xmm3, %xmm7
    mulsd   %xmm7, %xmm7        # vy*vy
    addsd   %xmm7, %xmm6
    movapd  %xmm4, %xmm7
    mulsd   %xmm7, %xmm7        # vz*vz
    addsd   %xmm7, %xmm6        # sum of squares
    mulsd   .Lhalf(%rip), %xmm6 # 0.5*sum

    movapd  %xmm5, %xmm7
    subsd   %xmm6, %xmm7        # ei = e - 0.5*sum
    maxsd   %xmm13, %xmm7       # ei = max(ei, smalle)

    movsd   %xmm0, (%r9)        # dens
    movsd   %xmm1, 8(%r9)       # velx
    movsd   %xmm3, 16(%r9)      # vely
    movsd   %xmm4, 24(%r9)      # velz
    movsd   %xmm5, 32(%r9)      # ener
    movsd   %xmm7, 40(%r9)      # eint

    addq    $48, %r8
    addq    $48, %r9
    addq    $40, %r10
    decq    %r11
    jnz     .Lloop

    add     $40, %rsp
.Ldone0:
    ret

    .size spark_rkupdate, .-spark_rkupdate

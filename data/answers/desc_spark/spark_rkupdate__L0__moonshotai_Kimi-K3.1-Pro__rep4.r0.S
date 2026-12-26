.section .rodata
.p2align 4
.Lsign_mask:
    .quad 0x8000000000000000
    .quad 0
.Lhalf:
    .double 0.5

.text
.p2align 4
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # xmm0 = r = dt / dx
    divsd   %xmm1, %xmm0
    movapd  .Lsign_mask(%rip), %xmm7
    movsd   .Lhalf(%rip), %xmm1

    # xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

.Lcell_loop:
    # Preserve the old densities while constructing all five updated states.
    movsd   0(%rsi), %xmm13          # old s0 density
    movsd   0(%rdx), %xmm14          # old s density

    # u[0]: density
    movaps  %xmm13, %xmm8
    mulsd   %xmm2, %xmm8             # c1 * u0[0]
    movaps  %xmm14, %xmm9
    mulsd   %xmm3, %xmm9             # c2 * us[0]
    addsd   %xmm9, %xmm8

    movsd   40(%rcx), %xmm9          # fr[0]
    subsd   0(%rcx), %xmm9           # fr[0] - fl[0]
    mulsd   %xmm0, %xmm9
    xorpd   %xmm7, %xmm9             # -(r * (fr[0] - fl[0]))
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8

    # rho = u[0] > smalldens ? u[0] : smalldens
    maxsd   %xmm5, %xmm8
    movsd   %xmm8, 0(%rdx)

    # u[1] and vx = u[1] / rho
    movaps  %xmm13, %xmm9
    mulsd   8(%rsi), %xmm9           # u0[1] = a density * a VELX
    mulsd   %xmm2, %xmm9
    movaps  %xmm14, %xmm15
    mulsd   8(%rdx), %xmm15          # us[1] = b density * b VELX
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm9

    movsd   48(%rcx), %xmm15         # fr[1]
    subsd   8(%rcx), %xmm15          # fr[1] - fl[1]
    mulsd   %xmm0, %xmm15
    xorpd   %xmm7, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm9

    divsd   %xmm8, %xmm9
    movsd   %xmm9, 8(%rdx)

    # u[2] and vy = u[2] / rho
    movaps  %xmm13, %xmm10
    mulsd   16(%rsi), %xmm10
    mulsd   %xmm2, %xmm10
    movaps  %xmm14, %xmm15
    mulsd   16(%rdx), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm10

    movsd   56(%rcx), %xmm15         # fr[2]
    subsd   16(%rcx), %xmm15         # fr[2] - fl[2]
    mulsd   %xmm0, %xmm15
    xorpd   %xmm7, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm10

    divsd   %xmm8, %xmm10
    movsd   %xmm10, 16(%rdx)

    # u[3] and vz = u[3] / rho
    movaps  %xmm13, %xmm11
    mulsd   24(%rsi), %xmm11
    mulsd   %xmm2, %xmm11
    movaps  %xmm14, %xmm15
    mulsd   24(%rdx), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm11

    movsd   64(%rcx), %xmm15         # fr[3]
    subsd   24(%rcx), %xmm15         # fr[3] - fl[3]
    mulsd   %xmm0, %xmm15
    xorpd   %xmm7, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm11

    divsd   %xmm8, %xmm11
    movsd   %xmm11, 24(%rdx)

    # u[4] and e = u[4] / rho
    movaps  %xmm13, %xmm12
    mulsd   32(%rsi), %xmm12         # u0[4]
    mulsd   %xmm2, %xmm12
    movaps  %xmm14, %xmm15
    mulsd   32(%rdx), %xmm15         # us[4], before b[ENER] is overwritten
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm12

    movsd   72(%rcx), %xmm15         # fr[4]
    subsd   32(%rcx), %xmm15         # fr[4] - fl[4]
    mulsd   %xmm0, %xmm15
    xorpd   %xmm7, %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm12

    divsd   %xmm8, %xmm12

    # e = smalle > e ? smalle : e
    movaps  %xmm6, %xmm15
    maxsd   %xmm12, %xmm15
    movsd   %xmm15, 32(%rdx)

    # ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
    movaps  %xmm9, %xmm12
    mulsd   %xmm9, %xmm12            # vx*vx
    movaps  %xmm10, %xmm13
    mulsd   %xmm10, %xmm13           # vy*vy
    addsd   %xmm13, %xmm12
    movaps  %xmm11, %xmm13
    mulsd   %xmm11, %xmm13           # vz*vz
    addsd   %xmm13, %xmm12
    mulsd   %xmm1, %xmm12            # 0.5 * kinetic-energy sum

    movaps  %xmm15, %xmm13
    subsd   %xmm12, %xmm13           # ei

    # b[EINT] = smalle > ei ? smalle : ei
    movaps  %xmm6, %xmm12
    maxsd   %xmm13, %xmm12
    movsd   %xmm12, 40(%rdx)

    addq    $48, %rsi                # next six-double state cell
    addq    $48, %rdx
    addq    $40, %rcx                # next five-double flux face
    decq    %rdi
    jne     .Lcell_loop

    ret
.size spark_rkupdate, .-spark_rkupdate

.section .note.GNU-stack,"",@progbits

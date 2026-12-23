    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # xmm0 = r = dt / dx
    # xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle
    divsd   %xmm1, %xmm0

.Lspark_rkupdate_loop:
    # Load the old densities.  These are used to form all five conserved
    # variables for both s0 and the input state in s.
    movsd   0(%rsi), %xmm12          # s0 density
    movsd   0(%rdx), %xmm13          # s density

    # u[0]: density
    movapd  %xmm12, %xmm7
    mulsd   %xmm2, %xmm7             # c1 * u0[0]
    movapd  %xmm13, %xmm14
    mulsd   %xmm3, %xmm14            # c2 * us[0]
    addsd   %xmm14, %xmm7
    movsd   40(%rcx), %xmm14         # fr[0]
    subsd   0(%rcx), %xmm14          # fr[0] - fl[0]
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm7            # add c3 * -(r * difference)

    # u[1]: x-momentum
    movsd   8(%rsi), %xmm8
    mulsd   %xmm12, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   8(%rdx), %xmm14
    mulsd   %xmm13, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm8
    movsd   48(%rcx), %xmm14
    subsd   8(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm8

    # u[2]: y-momentum
    movsd   16(%rsi), %xmm9
    mulsd   %xmm12, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   16(%rdx), %xmm14
    mulsd   %xmm13, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm9
    movsd   56(%rcx), %xmm14
    subsd   16(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm9

    # u[3]: z-momentum
    movsd   24(%rsi), %xmm10
    mulsd   %xmm12, %xmm10
    mulsd   %xmm2, %xmm10
    movsd   24(%rdx), %xmm14
    mulsd   %xmm13, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm10
    movsd   64(%rcx), %xmm14
    subsd   24(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm10

    # u[4]: total energy
    movsd   32(%rsi), %xmm11
    mulsd   %xmm12, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   32(%rdx), %xmm14
    mulsd   %xmm13, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm11
    movsd   72(%rcx), %xmm14
    subsd   32(%rcx), %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm11

    # rho = u[0] > smalldens ? u[0] : smalldens
    maxsd   %xmm5, %xmm7

    # Velocities and total energy per unit mass.
    divsd   %xmm7, %xmm8             # vx
    divsd   %xmm7, %xmm9             # vy
    divsd   %xmm7, %xmm10            # vz
    divsd   %xmm7, %xmm11            # e before lower bound

    # e = smalle > e ? smalle : e
    # Keeping smalle as the first MAXSD operand also preserves the C
    # behavior for an unordered comparison: the original e is selected.
    movapd  %xmm6, %xmm12
    maxsd   %xmm11, %xmm12           # xmm12 = final e

    # Kinetic energy: vx*vx + vy*vy + vz*vz, followed by multiplication
    # by 0.5.
    movapd  %xmm8, %xmm13
    mulsd   %xmm8, %xmm13
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm10, %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   .Lspark_half(%rip), %xmm13

    # ei = e - 0.5 * kinetic energy
    movapd  %xmm12, %xmm14
    subsd   %xmm13, %xmm14

    # internal energy = smalle > ei ? smalle : ei
    movapd  %xmm6, %xmm15
    maxsd   %xmm14, %xmm15

    # Store all six output state values.  The input internal energy in s
    # was never read.
    movsd   %xmm7,  0(%rdx)
    movsd   %xmm8,  8(%rdx)
    movsd   %xmm9,  16(%rdx)
    movsd   %xmm10, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm15, 40(%rdx)

    addq    $48, %rsi                # next s0 cell
    addq    $48, %rdx                # next s cell
    addq    $40, %rcx                # next left face
    decq    %rdi
    jnz     .Lspark_rkupdate_loop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lspark_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

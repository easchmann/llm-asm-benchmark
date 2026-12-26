/* x86-64 assembly implementation of spark_rkupdate */
/* GNU assembler, AT&T syntax, System V AMD64 ABI */

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Arguments:
       %rdi = n (long)
       %rsi = s0 (const double*)
       %rdx = s (double*)
       %rcx = flux (const double*)
       %xmm0 = dt
       %xmm1 = dx
       %xmm2 = c1
       %xmm3 = c2
       %xmm4 = c3
       %xmm5 = smalldens
       %xmm6 = smalle
    */

    /* Move constants to preserved XMM registers */
    movsd   %xmm2, %xmm7            # a = c1
    movsd   %xmm3, %xmm8            # b = c2
    movsd   %xmm4, %xmm9            # c3
    mulsd   %xmm0, %xmm9            # theta = c3 * dt

    /* inv_dx = 1.0 / dx */
    movabs  $0x3FF0000000000000, %rax   # 1.0 as integer
    movq    %rax, %xmm10
    divsd   %xmm1, %xmm10           # inv_dx = 1.0 / dx

    movsd   %xmm5, %xmm11           # smalldens
    movsd   %xmm6, %xmm12           # smalle
    movabs  $0x3FE0000000000000, %rax   # 0.5 as integer
    movq    %rax, %xmm13            # 0.5

    /* Allocate stack space for 10 doubles (80 bytes) */
    subq    $80, %rsp

    /* Initialize loop counter and byte offsets */
    movq    %rdi, %r11              # loop counter = n
    xorq    %r8, %r8                # byte offset for s0/s = 0
    xorq    %r9, %r9                # byte offset for flux left face = 0
    movq    $40, %r10               # byte offset for flux right face = 40

.Loop:
    testq   %r11, %r11
    jz      .EndLoop

    /* Load base values from s0 and s into stack */
    /* s0: density, vx, vy, vz, q at offsets 0,8,16,24,32 */
    movsd   (%rsi, %r8), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   8(%rsi, %r8), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   16(%rsi, %r8), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   24(%rsi, %r8), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   32(%rsi, %r8), %xmm0
    movsd   %xmm0, 32(%rsp)

    /* s: density, vx, vy, vz, q at offsets 0,8,16,24,32 (stored at 40..72) */
    movsd   (%rdx, %r8), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   8(%rdx, %r8), %xmm0
    movsd   %xmm0, 48(%rsp)
    movsd   16(%rdx, %r8), %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   24(%rdx, %r8), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   32(%rdx, %r8), %xmm0
    movsd   %xmm0, 72(%rsp)

    /* Component 0: density */
    movsd   0(%rsp), %xmm0          # rho0
    movsd   40(%rsp), %xmm1         # rhos
    movsd   (%rcx, %r9), %xmm2      # massL
    movsd   (%rcx, %r10), %xmm3     # massR
    subsd   %xmm2, %xmm3            # massR - massL
    mulsd   %xmm10, %xmm3           # DF_0
    movsd   %xmm7, %xmm4            # a
    mulsd   %xmm0, %xmm4            # a*rho0
    movsd   %xmm8, %xmm5            # b
    mulsd   %xmm1, %xmm5            # b*rhos
    movsd   %xmm9, %xmm6            # theta
    mulsd   %xmm3, %xmm6            # theta*DF_0
    addsd   %xmm5, %xmm4
    subsd   %xmm6, %xmm4
    movsd   %xmm4, %xmm0            # rho_tilde in %xmm0

    /* Component 1: x-momentum */
    movsd   0(%rsp), %xmm1          # rho0
    movsd   8(%rsp), %xmm2          # vx0
    mulsd   %xmm2, %xmm1            # rho0*vx0
    movsd   40(%rsp), %xmm3         # rhos
    movsd   48(%rsp), %xmm4         # vxs
    mulsd   %xmm4, %xmm3            # rhos*vxs
    movsd   8(%rcx, %r9), %xmm5     # mxL
    movsd   8(%rcx, %r10), %xmm6    # mxR
    subsd   %xmm5, %xmm6            # mxR - mxL
    mulsd   %xmm10, %xmm6           # DF_1
    movsd   %xmm7, %xmm5            # a
    mulsd   %xmm1, %xmm5            # a*rho0*vx0
    movsd   %xmm8, %xmm4            # b
    mulsd   %xmm3, %xmm4            # b*rhos*vxs
    movsd   %xmm9, %xmm3            # theta
    mulsd   %xmm6, %xmm3            # theta*DF_1
    addsd   %xmm4, %xmm5
    subsd   %xmm3, %xmm5
    movsd   %xmm5, %xmm1            # mx_tilde in %xmm1

    /* Component 2: y-momentum */
    movsd   0(%rsp), %xmm2          # rho0
    movsd   16(%rsp), %xmm3         # vy0
    mulsd   %xmm3, %xmm2            # rho0*vy0
    movsd   40(%rsp), %xmm4         # rhos
    movsd   56(%rsp), %xmm5         # vys
    mulsd   %xmm5, %xmm4            # rhos*vys
    movsd   16(%rcx, %r9), %xmm6    # myL
    movsd   16(%rcx, %r10), %xmm3   # myR
    subsd   %xmm6, %xmm3            # myR - myL
    mulsd   %xmm10, %xmm3           # DF_2
    movsd   %xmm7, %xmm6            # a
    mulsd   %xmm2, %xmm6            # a*rho0*vy0
    movsd   %xmm8, %xmm2            # b
    mulsd   %xmm4, %xmm2            # b*rhos*vys
    movsd   %xmm9, %xmm4            # theta
    mulsd   %xmm3, %xmm4            # theta*DF_2
    addsd   %xmm2, %xmm6
    subsd   %xmm4, %xmm6
    movsd   %xmm6, %xmm2            # my_tilde in %xmm2

    /* Component 3: z-momentum */
    movsd   0(%rsp), %xmm3          # rho0
    movsd   24(%rsp), %xmm4         # vz0
    mulsd   %xmm4, %xmm3            # rho0*vz0
    movsd   40(%rsp), %xmm5         # rhos
    movsd   64(%rsp), %xmm6         # vzs
    mulsd   %xmm6, %xmm5            # rhos*vzs
    movsd   24(%rcx, %r9), %xmm6    # mzL
    movsd   24(%rcx, %r10), %xmm4   # mzR
    subsd   %xmm6, %xmm4            # mzR - mzL
    mulsd   %xmm10, %xmm4           # DF_3
    movsd   %xmm7, %xmm6            # a
    mulsd   %xmm3, %xmm6            # a*rho0*vz0
    movsd   %xmm8, %xmm3            # b
    mulsd   %xmm5, %xmm3            # b*rhos*vzs
    movsd   %xmm9, %xmm5            # theta
    mulsd   %xmm4, %xmm5            # theta*DF_3
    addsd   %xmm3, %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, %xmm3            # mz_tilde in %xmm3

    /* Component 4: energy */
    movsd   0(%rsp), %xmm4          # rho0
    movsd   32(%rsp), %xmm5         # q0
    mulsd   %xmm5, %xmm4            # rho0*q0
    movsd   40(%rsp), %xmm6         # rhos
    movsd   72(%rsp), %xmm5         # qs
    mulsd   %xmm5, %xmm6            # rhos*qs
    movsd   32(%rcx, %r9), %xmm5    # enL
    movsd   32(%rcx, %r10), %xmm3   # enR
    subsd   %xmm5, %xmm3            # enR - enL
    mulsd   %xmm10, %xmm3           # DF_4
    movsd   %xmm7, %xmm5            # a
    mulsd   %xmm4, %xmm5            # a*rho0*q0
    movsd   %xmm8, %xmm4            # b
    mulsd   %xmm6, %xmm4            # b*rhos*qs
    movsd   %xmm9, %xmm6            # theta
    mulsd   %xmm3, %xmm6            # theta*DF_4
    addsd   %xmm4, %xmm5
    subsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm4            # E_tilde in %xmm4

    /* Now %xmm0=rho_tilde, %xmm1=mx_tilde, %xmm2=my_tilde, %xmm3=mz_tilde, %xmm4=E_tilde */

    /* rho+ = max(rho_tilde, smalldens) */
    maxsd   %xmm11, %xmm0

    /* u+ = m~ / rho+ */
    divsd   %xmm0, %xmm1
    divsd   %xmm0, %xmm2
    divsd   %xmm0, %xmm3

    /* q+ = max(smalle, E_tilde / rho+) */
    divsd   %xmm0, %xmm4
    maxsd   %xmm12, %xmm4           # %xmm4 = q_plus

    /* k+ = 0.5 * (ux+^2 + uy+^2 + uz+^2) */
    movsd   %xmm1, %xmm5
    mulsd   %xmm5, %xmm5            # ux^2
    movsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6            # uy^2
    movsd   %xmm3, %xmm14
    mulsd   %xmm14, %xmm14          # uz^2
    addsd   %xmm6, %xmm5
    addsd   %xmm14, %xmm5           # sum of squares
    mulsd   %xmm13, %xmm5           # k_plus = 0.5 * sum

    /* e+ = max(smalle, q+ - k+) */
    movsd   %xmm4, %xmm6            # save q_plus
    subsd   %xmm5, %xmm4            # q_plus - k_plus
    maxsd   %xmm12, %xmm4           # e_plus

    /* Store results to s: density, vx, vy, vz, q, e */
    movsd   %xmm0, (%rdx, %r8)
    movsd   %xmm1, 8(%rdx, %r8)
    movsd   %xmm2, 16(%rdx, %r8)
    movsd   %xmm3, 24(%rdx, %r8)
    movsd   %xmm6, 32(%rdx, %r8)    # q_plus
    movsd   %xmm4, 40(%rdx, %r8)    # e_plus

    /* Advance offsets and loop counter */
    addq    $48, %r8
    addq    $40, %r9
    addq    $40, %r10
    decq    %r11
    jmp     .Loop

.EndLoop:
    addq    $80, %rsp
    ret

.size spark_rkupdate, .-spark_rkupdate

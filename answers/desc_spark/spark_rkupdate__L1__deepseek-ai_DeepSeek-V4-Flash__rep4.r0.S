.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
#
# Arguments:
#   rdi = n
#   rsi = s0
#   rdx = s
#   rcx = flux
#   xmm0 = dt
#   xmm1 = dx
#   xmm2 = c1
#   xmm3 = c2
#   xmm4 = c3
#   xmm5 = smalldens
#   xmm6 = smalle

spark_rkupdate:
    push   %rbp
    mov    %rsp, %rbp
    sub    $160, %rsp           # room for temporaries

    # Save constants we need across loop
    vmovsd %xmm6, -8(%rbp)      # smalle
    vmovsd %xmm5, -16(%rbp)     # smalldens
    vmovsd %xmm4, -24(%rbp)     # c3
    vmovsd %xmm3, -32(%rbp)     # c2
    vmovsd %xmm2, -40(%rbp)     # c1

    # Precompute dt/dx
    vdivsd %xmm1, %xmm0, %xmm15 # dt/dx

    xor    %rax, %rax           # i = 0

.Lloop:
    cmp    %rdi, %rax
    jge    .Ldone

    lea    (%rsi,%rax,8), %r8   # s0[i]
    lea    (%rdx,%rax,8), %r9   # s[i]
    lea    (%rcx,%rax,8), %r10  # flux[i]
    lea    40(%rcx,%rax,8), %r11 # flux[i+1]

    # Load s0 values
    vmovsd 0(%r8), %xmm10       # rho0
    vmovsd 8(%r8), %xmm11       # vx0
    vmovsd 16(%r8), %xmm12      # vy0
    vmovsd 24(%r8), %xmm13      # vz0
    vmovsd 32(%r8), %xmm14      # E0

    # Load s values
    vmovsd 0(%r9), %xmm7        # rho
    vmovsd 8(%r9), %xmm8        # vx
    vmovsd 16(%r9), %xmm9       # vy
    vmovsd 24(%r9), %xmm6       # vz
    vmovsd 32(%r9), %xmm5       # E

    # Save rho, vx, vy, vz, E for U computations
    vmovsd %xmm7, -48(%rbp)     # rho
    vmovsd %xmm8, -56(%rbp)     # vx
    vmovsd %xmm9, -64(%rbp)     # vy
    vmovsd %xmm6, -72(%rbp)     # vz
    vmovsd %xmm5, -80(%rbp)     # E

    # Compute rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0
    vmulsd %xmm11, %xmm10, %xmm0 # rho0*vx0
    vmulsd %xmm12, %xmm10, %xmm1 # rho0*vy0
    vmulsd %xmm13, %xmm10, %xmm2 # rho0*vz0
    vmulsd %xmm14, %xmm10, %xmm3 # rho0*E0

    # Compute rho*vx, rho*vy, rho*vz, rho*E
    vmulsd %xmm8, %xmm7, %xmm4  # rho*vx
    vmulsd %xmm9, %xmm7, %xmm5  # rho*vy
    vmulsd %xmm6, %xmm7, %xmm6  # rho*vz
    vmulsd %xmm5? (E) * rho -> compute separately

    # Actually compute:
    # rho*vx already done, rho*vy done, rho*vz done
    # rho*E:
    vmovsd -80(%rbp), %xmm5    # E
    vmulsd %xmm5, %xmm7, %xmm5 # rho*E

    # Now for each k=0..4:
    # W[k] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx)*(flux[i+1][k]-flux[i][k]))

    # Loop unrolled manually
    # k=0
    vmovsd (%r11), %xmm12       # flux[i+1][0]
    vmovsd (%r10), %xmm13       # flux[i][0]
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm15, %xmm12, %xmm12
    vxorpd %xmm13, %xmm13, %xmm13
    vsubsd %xmm12, %xmm13, %xmm12   # -(dt/dx)*diff
    # W0 = c1*rho0 + c2*rho + c3*this
    vmovsd -40(%rbp), %xmm14    # c1
    vmulsd %xmm10, %xmm14, %xmm14
    vmovsd -32(%rbp), %xmm13    # c2
    vmulsd -48(%rbp), %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14
    vmovsd -24(%rbp), %xmm13    # c3
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14
    # rho' = max(W0, smalldens)
    vmovsd -16(%rbp), %xmm13    # smalldens
    vmaxsd %xmm13, %xmm14, %xmm14
    vmovsd %xmm14, 0(%r9)       # store rho'
    vmovsd %xmm14, -88(%rbp)    # save rho' for later

    # k=1
    vmovsd 8(%r11), %xmm12
    vmovsd 8(%r10), %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm15, %xmm12, %xmm12
    vxorpd %xmm13, %xmm13, %xmm13
    vsubsd %xmm12, %xmm13, %xmm12
    # W1 = c1*(rho0*vx0) + c2*(rho*vx) + c3*this
    vmovsd -40(%rbp), %xmm14
    vmulsd %xmm0, %xmm14, %xmm14    # c1*(rho0*vx0)
    vmovsd -32(%rbp), %xmm13
    vmulsd %xmm4, %xmm13, %xmm13    # c2*(rho*vx)
    vaddsd %xmm13, %xmm14, %xmm14
    vmovsd -24(%rbp), %xmm13
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14
    # vx' = W1 / rho'
    vdivsd -88(%rbp), %xmm14, %xmm14
    vmovsd %xmm14, 8(%r9)       # store vx'

    # k=2
    vmovsd 16(%r11), %xmm12
    vmovsd 16(%r10), %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm15, %xmm12, %xmm12
    vxorpd %xmm13, %xmm13, %xmm13
    vsubsd %xmm12, %xmm13, %xmm12
    vmovsd -40(%rbp), %xmm14
    vmulsd %xmm1, %xmm14, %xmm14    # c1*(rho0*vy0)
    vmovsd -32(%rbp), %xmm13
    vmulsd %xmm5, %xmm13, %xmm13    # c2*(rho*vy)
    vaddsd %xmm13, %xmm14, %xmm14
    vmovsd -24(%rbp), %xmm13
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14
    # vy' = W2 / rho'
    vdivsd -88(%rbp), %xmm14, %xmm14
    vmovsd %xmm14, 16(%r9)      # store vy'

    # k=3
    vmovsd 24(%r11), %xmm12
    vmovsd 24(%r10), %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm15, %xmm12, %xmm12
    vxorpd %xmm13, %xmm13, %xmm13
    vsubsd %xmm12, %xmm13, %xmm12
    vmovsd -40(%rbp), %xmm14
    vmulsd %xmm2, %xmm14, %xmm14    # c1*(rho0*vz0)
    vmovsd -32(%rbp), %xmm13
    vmulsd %xmm6, %xmm13, %xmm13    # c2*(rho*vz)
    vaddsd %xmm13, %xmm14, %xmm14
    vmovsd -24(%rbp), %xmm13
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14
    # vz' = W3 / rho'
    vdivsd -88(%rbp), %xmm14, %xmm14
    vmovsd %xmm14, 24(%r9)      # store vz'

    # k=4
    vmovsd 32(%r11), %xmm12
    vmovsd 32(%r10), %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm15, %xmm12, %xmm12
    vxorpd %xmm13, %xmm13, %xmm13
    vsubsd %xmm12, %xmm13, %xmm12
    vmovsd -40(%rbp), %xmm14
    vmulsd %xmm3, %xmm14, %xmm14    # c1*(rho0*E0)
    vmovsd -32(%rbp), %xmm13
    vmulsd %xmm5, %xmm13, %xmm13    # c2*(rho*E)
    vaddsd %xmm13, %xmm14, %xmm14
    vmovsd -24(%rbp), %xmm13
    vmulsd %xmm12, %xmm13, %xmm13
    vaddsd %xmm13, %xmm14, %xmm14
    # E' = max(W4/rho', smalle)
    vdivsd -88(%rbp), %xmm14, %xmm14
    vmovsd -8(%rbp), %xmm13     # smalle
    vmaxsd %xmm13, %xmm14, %xmm14
    vmovsd %xmm14, 32(%r9)      # store E'

    # Compute e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    # Need vx', vy', vz' from s (just stored)
    vmovsd 8(%r9), %xmm0        # vx'
    vmulsd %xmm0, %xmm0, %xmm0  # vx'^2
    vmovsd 16(%r9), %xmm1       # vy'
    vmulsd %xmm1, %xmm1, %xmm1  # vy'^2
    vaddsd %xmm1, %xmm0, %xmm0  # vx'^2+vy'^2
    vmovsd 24(%r9), %xmm2       # vz'
    vmulsd %xmm2, %xmm2, %xmm2  # vz'^2
    vaddsd %xmm2, %xmm0, %xmm0  # sum of squares
    vmovsd .Lhalf(%rip), %xmm1  # 0.5
    vmulsd %xmm1, %xmm0, %xmm0  # 0.5*sum
    vmovsd 32(%r9), %xmm2       # E'
    vsubsd %xmm0, %xmm2, %xmm0  # E' - 0.5*sum
    vmovsd -8(%rbp), %xmm1      # smalle
    vmaxsd %xmm1, %xmm0, %xmm0  # max
    vmovsd %xmm0, 40(%r9)       # store e'

    inc    %rax
    jmp    .Lloop

.Ldone:
    leave
    ret

.section .rodata
.Lhalf: .double 0.5

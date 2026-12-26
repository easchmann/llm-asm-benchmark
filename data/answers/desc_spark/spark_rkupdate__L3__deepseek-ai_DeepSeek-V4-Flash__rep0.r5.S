.globl spark_rkupdate

.text
spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=n, rsi=s0, rdx=s, rcx=flux
    # xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

    movq    %rdi, %r15        # n
    movq    %rsi, %rbx        # s0
    movq    %rdx, %r12        # s
    movq    %rcx, %r13        # flux

    # factor = c3 * dt / dx
    vdivsd  %xmm1, %xmm0, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    subq    $16, %rsp
    movsd   %xmm7, 0(%rsp)    # store factor

    # constants
    movsd   %xmm2, %xmm8      # c1
    movsd   %xmm3, %xmm9      # c2
    movsd   %xmm5, %xmm10     # smalldens
    movsd   %xmm6, %xmm11     # smalle

    xorq    %rax, %rax        # i = 0

.Lloop:
    cmpq    %r15, %rax
    jge     .Ldone

    # pointers
    leaq    (%rbx,%rax,8), %rsi   # s0 + 6*i*8
    leaq    (%r12,%rax,8), %rdi   # s   + 6*i*8
    leaq    (%r13,%rax,8), %rcx   # flux + 5*i*8
    leaq    40(%rcx), %rdx        # flux + 5*(i+1)*8

    # Load s0
    movsd   0(%rsi), %xmm0   # rho0
    movsd   8(%rsi), %xmm1   # vx0
    movsd   16(%rsi), %xmm2  # vy0
    movsd   24(%rsi), %xmm3  # vz0
    movsd   32(%rsi), %xmm4  # e0

    # Load s
    movsd   0(%rdi), %xmm5   # rho
    movsd   8(%rdi), %xmm6   # vx
    movsd   16(%rdi), %xmm7  # vy
    movsd   24(%rdi), %xmm12 # vz
    movsd   32(%rdi), %xmm13 # e

    # Compute conserved (c1*s0 + c2*s) and store on stack (40 bytes)
    subq    $40, %rsp

    # mass
    movsd   %xmm8, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm5, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 0(%rsp)

    # mx
    movsd   %xmm8, %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm5, %xmm15
    mulsd   %xmm6, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 8(%rsp)

    # my
    movsd   %xmm8, %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm5, %xmm15
    mulsd   %xmm7, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 16(%rsp)

    # mz
    movsd   %xmm8, %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm5, %xmm15
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 24(%rsp)

    # energy
    movsd   %xmm8, %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   %xmm4, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm5, %xmm15
    mulsd   %xmm13, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm14, 32(%rsp)

    # Load flux left
    movsd   0(%rcx), %xmm0   # l_mass
    movsd   8(%rcx), %xmm1   # l_mx
    movsd   16(%rcx), %xmm2  # l_my
    movsd   24(%rcx), %xmm3  # l_mz
    movsd   32(%rcx), %xmm4  # l_e

    # Load flux right
    movsd   0(%rdx), %xmm5   # r_mass
    movsd   8(%rdx), %xmm6   # r_mx
    movsd   16(%rdx), %xmm7  # r_my
    movsd   24(%rdx), %xmm12 # r_mz
    movsd   32(%rdx), %xmm13 # r_e

    # diff = right - left
    subsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm6
    subsd   %xmm2, %xmm7
    subsd   %xmm3, %xmm12
    subsd   %xmm4, %xmm13

    # multiply by factor
    movsd   0(%rsp), %xmm0   # (we just used stack, factor is at 40(%rsp))
    # Actually factor is at 40(%rsp) now.  Use that.

    movsd   40(%rsp), %xmm0  # factor
    mulsd   %xmm0, %xmm5
    mulsd   %xmm0, %xmm6
    mulsd   %xmm0, %xmm7
    mulsd   %xmm0, %xmm12
    mulsd   %xmm0, %xmm13

    # subtract flux term from saved conserved values
    movsd   0(%rsp), %xmm14
    subsd   %xmm5, %xmm14   # mass_new
    movsd   %xmm14, 0(%rsp)

    movsd   8(%rsp), %xmm14
    subsd   %xmm6, %xmm14   # mx_new
    movsd   %xmm14, 8(%rsp)

    movsd   16(%rsp), %xmm14
    subsd   %xmm7, %xmm14   # my_new
    movsd   %xmm14, 16(%rsp)

    movsd   24(%rsp), %xmm14
    subsd   %xmm12, %xmm14  # mz_new
    movsd   %xmm14, 24(%rsp)

    movsd   32(%rsp), %xmm14
    subsd   %xmm13, %xmm14  # energy_new
    movsd   %xmm14, 32(%rsp)

    # Now we have mass_new, mx_new, my_new, mz_new, energy_new on stack

    # Compute new density = max(mass_new, smalldens)
    movsd   0(%rsp), %xmm0      # mass_new
    maxsd   %xmm10, %xmm0       # rho_new

    # compute reciprocal 1/rho_new for velocities and energy
    movsd   %xmm0, %xmm2        # rho_new
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm2, %xmm1        # inv_rho

    # new vx = mx_new * inv_rho
    movsd   8(%rsp), %xmm3
    mulsd   %xmm1, %xmm3        # vx_new

    # new vy = my_new * inv_rho
    movsd   16(%rsp), %xmm4
    mulsd   %xmm1, %xmm4        # vy_new

    # new vz = mz_new * inv_rho
    movsd   24(%rsp), %xmm5
    mulsd   %xmm1, %xmm5        # vz_new

    # new e_total = max(energy_new * inv_rho, smalle)
    movsd   32(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    maxsd   %xmm11, %xmm6       # e_total_new

    # new e_int = max(e_total_new - 0.5*(vx^2+vy^2+vz^2), smalle)
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm4, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm5, %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    movsd   .Lhalf(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    movsd   %xmm6, %xmm9
    subsd   %xmm7, %xmm9
    maxsd   %xmm11, %xmm9       # e_int_new

    # store results to s[i]
    movsd   %xmm0, 0(%rdi)      # rho
    movsd   %xmm3, 8(%rdi)      # vx
    movsd   %xmm4, 16(%rdi)     # vy
    movsd   %xmm5, 24(%rdi)     # vz
    movsd   %xmm6, 32(%rdi)     # e_total
    movsd   %xmm9, 40(%rdi)     # e_int

    addq    $40, %rsp           # remove stack frame for this cell

    incq    %rax
    jmp     .Lloop

.Ldone:
    addq    $16, %rsp           # remove factor stack
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.Lone:   .double 1.0
.Lhalf:  .double 0.5

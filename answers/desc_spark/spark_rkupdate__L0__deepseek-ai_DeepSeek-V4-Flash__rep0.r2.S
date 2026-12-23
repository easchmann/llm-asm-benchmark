    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp              # align stack after pushes (6*8=48 -> keep 16-byte alignment)

    # Load constants into XMM registers
    divsd  %xmm1, %xmm0          # r = dt/dx
    movsd  %xmm0, %xmm14         # r
    movsd  %xmm2, %xmm15         # c1
    movsd  %xmm3, %xmm11         # c2
    movsd  %xmm4, %xmm10         # c3
    movsd  %xmm5, %xmm12         # smalldens
    movsd  %xmm6, %xmm13         # smalle

    xor    %rax, %rax            # i = 0

.Lloop:
    cmp    %rdi, %rax
    jge    .Ldone

    # Compute pointers
    imul   $48, %rax, %r8        # 6 * i * 8 bytes
    lea    (%rsi,%r8), %r9       # a = s0 + 6*i
    lea    (%rdx,%r8), %r10      # b = s + 6*i
    imul   $40, %rax, %rbx       # 5 * i * 8 bytes
    lea    (%rcx,%rbx), %r11     # fl = flux + 5*i
    lea    40(%r11), %r12        # fr = flux + 5*(i+1)

    # Allocate stack space for u0, us, u, and temporaries
    sub    $160, %rsp            # 5 doubles * 3 arrays (u0, us, u) + temps

    # Build u0[5]
    movsd  0(%r9), %xmm0
    movsd  %xmm0, 0(%rsp)        # u0[0] = density
    movsd  0(%r9), %xmm0
    mulsd  8(%r9), %xmm0
    movsd  %xmm0, 8(%rsp)        # u0[1] = density * vx
    movsd  0(%r9), %xmm0
    mulsd  16(%r9), %xmm0
    movsd  %xmm0, 16(%rsp)       # u0[2] = density * vy
    movsd  0(%r9), %xmm0
    mulsd  24(%r9), %xmm0
    movsd  %xmm0, 24(%rsp)       # u0[3] = density * vz
    movsd  0(%r9), %xmm0
    mulsd  32(%r9), %xmm0
    movsd  %xmm0, 32(%rsp)       # u0[4] = density * energy

    # Build us[5]
    movsd  0(%r10), %xmm0
    movsd  %xmm0, 40(%rsp)       # us[0] = density
    movsd  0(%r10), %xmm0
    mulsd  8(%r10), %xmm0
    movsd  %xmm0, 48(%rsp)       # us[1] = density * vx
    movsd  0(%r10), %xmm0
    mulsd  16(%r10), %xmm0
    movsd  %xmm0, 56(%rsp)       # us[2] = density * vy
    movsd  0(%r10), %xmm0
    mulsd  24(%r10), %xmm0
    movsd  %xmm0, 64(%rsp)       # us[3] = density * vz
    movsd  0(%r10), %xmm0
    mulsd  32(%r10), %xmm0
    movsd  %xmm0, 72(%rsp)       # us[4] = density * energy

    # Compute u[v] for v=0..4
    xor    %r13, %r13
.Lvloop:
    cmp    $5, %r13
    jge    .Lvloop_done

    movsd  (%rsp,%r13,8), %xmm0      # u0[v]
    mulsd  %xmm15, %xmm0             # c1 * u0[v]
    movsd  40(%rsp,%r13,8), %xmm1    # us[v]
    mulsd  %xmm11, %xmm1             # c2 * us[v]
    addsd  %xmm1, %xmm0

    movsd  (%r12,%r13,8), %xmm7      # fr[v]
    movsd  (%r11,%r13,8), %xmm8      # fl[v]
    subsd  %xmm8, %xmm7              # fr[v] - fl[v]
    mulsd  %xmm14, %xmm7             # r * (fr[v] - fl[v])
    movsd  %xmm7, %xmm9
    mulsd  %xmm10, %xmm9             # c3 * r * (fr[v] - fl[v])
    subsd  %xmm9, %xmm0              # c1*u0 + c2*us - c3*r*(fr-fl)

    movsd  %xmm0, 80(%rsp,%r13,8)    # store u[v]
    inc    %r13
    jmp    .Lvloop
.Lvloop_done:

    # rho = max(u[0], smalldens)
    movsd  80(%rsp), %xmm0
    comisd %xmm12, %xmm0
    jbe    .Lsmalldens
    movsd  %xmm0, %xmm1
    jmp    .Lrho_ok
.Lsmalldens:
    movsd  %xmm12, %xmm1
.Lrho_ok:

    # vx = u[1] / rho
    movsd  88(%rsp), %xmm0
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 112(%rsp)      # store vx

    # vy = u[2] / rho
    movsd  96(%rsp), %xmm0
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 120(%rsp)      # store vy

    # vz = u[3] / rho
    movsd  104(%rsp), %xmm0
    divsd  %xmm1, %xmm0
    movsd  %xmm0, 128(%rsp)      # store vz

    # e = max(smalle, u[4] / rho)
    movsd  112(%rsp), %xmm0      # u[4] is at 80+32 = 112
    divsd  %xmm1, %xmm0
    comisd %xmm13, %xmm0
    ja     .Le_ok
    movsd  %xmm13, %xmm0
.Le_ok:
    movsd  %xmm0, 136(%rsp)      # store e

    # ei = e - 0.5 * (vx^2 + vy^2 + vz^2)
    movsd  112(%rsp), %xmm2      # vx
    mulsd  %xmm2, %xmm2
    movsd  120(%rsp), %xmm3      # vy
    mulsd  %xmm3, %xmm3
    addsd  %xmm2, %xmm3
    movsd  128(%rsp), %xmm2      # vz
    mulsd  %xmm2, %xmm2
    addsd  %xmm2, %xmm3
    mulsd  .Lhalf(%rip), %xmm3   # 0.5 * sum
    movsd  136(%rsp), %xmm0      # e
    subsd  %xmm3, %xmm0          # e - 0.5*sum
    comisd %xmm13, %xmm0
    ja     .Lei_ok
    movsd  %xmm13, %xmm0
.Lei_ok:

    # Store results to b
    movsd  %xmm1, 0(%r10)        # density
    movsd  112(%rsp), %xmm2
    movsd  %xmm2, 8(%r10)        # vx
    movsd  120(%rsp), %xmm2
    movsd  %xmm2, 16(%r10)       # vy
    movsd  128(%rsp), %xmm2
    movsd  %xmm2, 24(%r10)       # vz
    movsd  136(%rsp), %xmm2
    movsd  %xmm2, 32(%r10)       # energy
    movsd  %xmm0, 40(%r10)       # internal energy

    add    $160, %rsp
    inc    %rax
    jmp    .Lloop

.Ldone:
    add    $8, %rsp              # undo alignment padding
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.section .rodata
.Lhalf:
    .double 0.5

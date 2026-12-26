.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Arguments:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

    vdivsd  %xmm1, %xmm0, %xmm7      # dt/dx
    # Store constants on stack
    vmovsd  %xmm2, 0(%rsp)           # c1
    vmovsd  %xmm3, 8(%rsp)           # c2
    vmovsd  %xmm4, 16(%rsp)          # c3
    vmovsd  %xmm7, 24(%rsp)          # dt/dx
    vmovsd  %xmm5, 32(%rsp)          # smalldens
    vmovsd  %xmm6, 40(%rsp)          # smalle
    vmovsd  .Lhalf(%rip), %xmm8
    vmovsd  %xmm8, 48(%rsp)          # 0.5

    xorl    %ebx, %ebx               # i = 0

.Lloop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    # index calculations
    movq    %rbx, %rax
    imulq   $6, %rax                 # rax = i*6 (cell offset in s0/s)
    movq    %rbx, %r9
    imulq   $5, %r9                  # r9 = i*5 (left flux base)
    leaq    5(%r9), %r10             # right flux base = i*5+5

    # Load old s density into xmm15 (preserve across updates)
    movsd   (%rdx,%rax,8), %xmm15    # old s[0]

    # ---- Density (component 0) ----
    movsd   (%rsi,%rax,8), %xmm0     # s0 density
    mulsd   0(%rsp), %xmm0           # c1*s0_density
    movsd   %xmm15, %xmm1            # old s density
    mulsd   8(%rsp), %xmm1           # c2*old_s_density
    addsd   %xmm0, %xmm1

    movsd   (%rcx,%r9,8), %xmm0      # left flux mass
    movsd   (%rcx,%r10,8), %xmm2     # right flux mass
    subsd   %xmm0, %xmm2             # flux_r - flux_l
    mulsd   16(%rsp), %xmm2          # c3 *
    mulsd   24(%rsp), %xmm2          # dt/dx
    subsd   %xmm2, %xmm1             # density conserved

    maxsd   32(%rsp), %xmm1          # max with smalldens
    movsd   %xmm1, (%rdx,%rax,8)     # store new density

    # ---- X velocity (component 1) ----
    # s0 contribution: c1*(s0[0]*s0[1])
    movsd   (%rsi,%rax,8), %xmm0     # s0 density
    mulsd   8(%rsi,%rax,8), %xmm0    # * s0 vx
    mulsd   0(%rsp), %xmm0           # c1*

    # s contribution: c2*(old_s[0]*old_s[1])
    movsd   %xmm15, %xmm1            # old s density
    mulsd   8(%rdx,%rax,8), %xmm1    # * old s vx (not yet overwritten)
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1

    # flux difference for momentum x
    movsd   8(%rcx,%r9,8), %xmm0     # left flux1
    movsd   8(%rcx,%r10,8), %xmm2    # right flux1
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1             # momentum_x conserved

    divsd   (%rdx,%rax,8), %xmm1     # / new density
    movsd   %xmm1, 8(%rdx,%rax,8)    # store vx

    # ---- Y velocity (component 2) ----
    movsd   (%rsi,%rax,8), %xmm0     # s0 density
    mulsd   16(%rsi,%rax,8), %xmm0   # * s0 vy
    mulsd   0(%rsp), %xmm0           # c1*

    movsd   %xmm15, %xmm1            # old s density
    mulsd   16(%rdx,%rax,8), %xmm1   # * old s vy
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1

    movsd   16(%rcx,%r9,8), %xmm0
    movsd   16(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, 16(%rdx,%rax,8)

    # ---- Z velocity (component 3) ----
    movsd   (%rsi,%rax,8), %xmm0     # s0 density
    mulsd   24(%rsi,%rax,8), %xmm0   # * s0 vz
    mulsd   0(%rsp), %xmm0           # c1*

    movsd   %xmm15, %xmm1            # old s density
    mulsd   24(%rdx,%rax,8), %xmm1   # * old s vz
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1

    movsd   24(%rcx,%r9,8), %xmm0
    movsd   24(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, 24(%rdx,%rax,8)

    # ---- Total energy (component 4) ----
    movsd   (%rsi,%rax,8), %xmm0     # s0 density
    mulsd   32(%rsi,%rax,8), %xmm0   # * s0 totalE
    mulsd   0(%rsp), %xmm0           # c1*

    movsd   %xmm15, %xmm1            # old s density
    mulsd   32(%rdx,%rax,8), %xmm1   # * old s totalE
    mulsd   8(%rsp), %xmm1           # c2*
    addsd   %xmm0, %xmm1

    movsd   32(%rcx,%r9,8), %xmm0
    movsd   32(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%rax,8), %xmm1    # / new density
    maxsd   40(%rsp), %xmm1         # max with smalle
    movsd   %xmm1, 32(%rdx,%rax,8)

    # ---- Internal energy (component 5) = totalE - 0.5*(vx²+vy²+vz²) ----
    movsd   8(%rdx,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0            # vx²
    movsd   16(%rdx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1            # vy²
    addsd   %xmm1, %xmm0
    movsd   24(%rdx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1            # vz²
    addsd   %xmm1, %xmm0
    mulsd   48(%rsp), %xmm0         # *0.5
    movsd   32(%rdx,%rax,8), %xmm1  # new totalE
    subsd   %xmm0, %xmm1
    maxsd   40(%rsp), %xmm1
    movsd   %xmm1, 40(%rdx,%rax,8)

    incq    %rbx
    jmp     .Lloop

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5

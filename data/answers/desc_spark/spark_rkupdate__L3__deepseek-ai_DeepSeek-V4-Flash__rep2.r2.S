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

    # Arguments:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

    vdivsd  %xmm1, %xmm0, %xmm7      # dt/dx
    vmovsd  .Lhalf(%rip), %xmm8      # 0.5

    # Save constants in callee-saved registers (xmm6–xmm15 are caller-saved, so we use memory / stack)
    # We'll keep them in GPRs / memory for clarity.

    # Save doubles needed across loop in stack locations
    subq    $64, %rsp                # allocate 8 doubles
    vmovsd  %xmm2, 0(%rsp)           # c1
    vmovsd  %xmm3, 8(%rsp)           # c2
    vmovsd  %xmm4, 16(%rsp)          # c3
    vmovsd  %xmm7, 24(%rsp)          # dt/dx
    vmovsd  %xmm5, 32(%rsp)          # smalldens
    vmovsd  %xmm6, 40(%rsp)          # smalle
    vmovsd  %xmm8, 48(%rsp)          # 0.5

    xorl    %ebx, %ebx               # i = 0
.Lloop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    # index calculations
    movq    %rbx, %rax
    imulq   $6, %rax                 # rax = i*6
    movq    %rax, %r8                # r8 = i*6 (for s0/s)

    movq    %rbx, %r9
    imulq   $5, %r9                  # r9 = i*5 (flux left face)
    leaq    5(%r9), %r10             # right face index base = i*5 + 5

    # ---- component 0: density ----
    movsd   (%rsi,%r8,8), %xmm0      # s0[i][0]
    movsd   (%rdx,%r8,8), %xmm1      # s[i][0]
    mulsd   0(%rsp), %xmm0           # c1 * s0
    mulsd   8(%rsp), %xmm1           # c2 * s
    addsd   %xmm0, %xmm1

    # flux diff: right - left
    movsd   (%rcx,%r9,8), %xmm0      # left flux comp0
    movsd   (%rcx,%r10,8), %xmm2     # right flux comp0
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2          # c3 * (flux_r - flux_l)
    mulsd   24(%rsp), %xmm2          # * dt/dx
    subsd   %xmm2, %xmm1

    maxsd   32(%rsp), %xmm1          # max with smalldens
    movsd   %xmm1, (%rdx,%r8,8)      # store density

    # ---- component 1: x-momentum ----
    movsd   8(%rsi,%r8,8), %xmm0
    movsd   8(%rdx,%r8,8), %xmm1
    mulsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm1
    addsd   %xmm0, %xmm1

    movsd   8(%rcx,%r9,8), %xmm0     # left flux comp1
    movsd   8(%rcx,%r10,8), %xmm2    # right flux comp1
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%r8,8), %xmm1      # / density
    movsd   %xmm1, 8(%rdx,%r8,8)

    # ---- component 2: y-momentum ----
    movsd   16(%rsi,%r8,8), %xmm0
    movsd   16(%rdx,%r8,8), %xmm1
    mulsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm1
    addsd   %xmm0, %xmm1

    movsd   16(%rcx,%r9,8), %xmm0
    movsd   16(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%r8,8), %xmm1
    movsd   %xmm1, 16(%rdx,%r8,8)

    # ---- component 3: z-momentum ----
    movsd   24(%rsi,%r8,8), %xmm0
    movsd   24(%rdx,%r8,8), %xmm1
    mulsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm1
    addsd   %xmm0, %xmm1

    movsd   24(%rcx,%r9,8), %xmm0
    movsd   24(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%r8,8), %xmm1
    movsd   %xmm1, 24(%rdx,%r8,8)

    # ---- component 4: total energy ----
    movsd   32(%rsi,%r8,8), %xmm0
    movsd   32(%rdx,%r8,8), %xmm1
    mulsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm1
    addsd   %xmm0, %xmm1

    movsd   32(%rcx,%r9,8), %xmm0
    movsd   32(%rcx,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   (%rdx,%r8,8), %xmm1
    maxsd   40(%rsp), %xmm1          # max with smalle
    movsd   %xmm1, 32(%rdx,%r8,8)

    # ---- component 5: internal energy = totalE - 0.5*(vx²+vy²+vz²) ----
    movsd   8(%rdx,%r8,8), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdx,%r8,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdx,%r8,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   48(%rsp), %xmm0          # * 0.5
    movsd   32(%rdx,%r8,8), %xmm1
    subsd   %xmm0, %xmm1
    maxsd   40(%rsp), %xmm1
    movsd   %xmm1, 40(%rdx,%r8,8)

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

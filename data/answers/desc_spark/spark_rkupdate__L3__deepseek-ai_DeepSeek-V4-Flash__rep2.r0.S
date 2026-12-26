.text
.globl spark_rkupdate

# spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                double dt, double dx, double c1, double c2, double c3,
#                double smalldens, double smalle)
spark_rkupdate:
    pushq  %rbp
    movq   %rsp, %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Registers:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

    vdivsd %xmm1, %xmm0, %xmm7      # dt/dx
    vmovsd .Lhalf(%rip), %xmm8      # 0.5

    # Broadcast constants
    vbroadcastsd %xmm2, %ymm10      # c1
    vbroadcastsd %xmm3, %ymm11      # c2
    vbroadcastsd %xmm4, %ymm12      # c3
    vbroadcastsd %xmm7, %ymm13      # dt/dx
    vbroadcastsd %xmm5, %ymm14      # smalldens
    vbroadcastsd %xmm6, %ymm15      # smalle
    vbroadcastsd %xmm8, %ymm9       # 0.5

    xorl   %ebx, %ebx               # i = 0
.Lloop:
    cmpq   %rdi, %rbx
    jge    .Ldone

    # index calculations
    movq   %rbx, %rax
    imulq  $6, %rax                 # rax = i*6
    movq   %rax, %r8                # r8 = i*6 (for s0/s)
    movq   %rbx, %r9
    imulq  $5, %r9                  # r9 = i*5 (for flux left face)

    # ---- Load cells' data (first 5 components + we process separately) ----
    # We'll handle each scalar individually for clarity (but could vectorize later)

    # ---- density (component 0) ----
    movsd  (%rsi,%r8,8), %xmm0      # s0[0]
    movsd  (%rdx,%r8,8), %xmm1      # s[0]
    mulsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm1
    addsd  %xmm0, %xmm1

    # flux diff: right face i+1 comp0 - left face i comp0
    movq   %r9, %rax
    leaq   5(%r9), %r10             # base for face i+1
    movsd  (%rcx,%r9,8), %xmm0      # left flux comp0
    movsd  (%rcx,%r10,8), %xmm2     # right flux comp0
    subsd  %xmm0, %xmm2
    mulsd  %xmm4, %xmm2
    mulsd  %xmm7, %xmm2
    subsd  %xmm2, %xmm1

    # max with smalldens
    maxsd  %xmm5, %xmm1
    movsd  %xmm1, (%rdx,%r8,8)      # store density

    # ---- momentum x (comp1) ----
    movsd  8(%rsi,%r8,8), %xmm0
    movsd  8(%rdx,%r8,8), %xmm1
    mulsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm1
    addsd  %xmm0, %xmm1

    # flux diff comp1
    movsd  8(%rcx,%r9,8), %xmm0
    movsd  8(%rcx,%r10,8), %xmm2
    subsd  %xmm0, %xmm2
    mulsd  %xmm4, %xmm2
    mulsd  %xmm7, %xmm2
    subsd  %xmm2, %xmm1

    divsd  (%rdx,%r8,8), %xmm1      # / new density
    movsd  %xmm1, 8(%rdx,%r8,8)

    # ---- momentum y (comp2) ----
    movsd  16(%rsi,%r8,8), %xmm0
    movsd  16(%rdx,%r8,8), %xmm1
    mulsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm1
    addsd  %xmm0, %xmm1

    movsd  16(%rcx,%r9,8), %xmm0
    movsd  16(%rcx,%r10,8), %xmm2
    subsd  %xmm0, %xmm2
    mulsd  %xmm4, %xmm2
    mulsd  %xmm7, %xmm2
    subsd  %xmm2, %xmm1

    divsd  (%rdx,%r8,8), %xmm1
    movsd  %xmm1, 16(%rdx,%r8,8)

    # ---- momentum z (comp3) ----
    movsd  24(%rsi,%r8,8), %xmm0
    movsd  24(%rdx,%r8,8), %xmm1
    mulsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm1
    addsd  %xmm0, %xmm1

    movsd  24(%rcx,%r9,8), %xmm0
    movsd  24(%rcx,%r10,8), %xmm2
    subsd  %xmm0, %xmm2
    mulsd  %xmm4, %xmm2
    mulsd  %xmm7, %xmm2
    subsd  %xmm2, %xmm1

    divsd  (%rdx,%r8,8), %xmm1
    movsd  %xmm1, 24(%rdx,%r8,8)

    # ---- total energy (comp4) ----
    movsd  32(%rsi,%r8,8), %xmm0
    movsd  32(%rdx,%r8,8), %xmm1
    mulsd  %xmm2, %xmm0
    mulsd  %xmm3, %xmm1
    addsd  %xmm0, %xmm1

    movsd  32(%rcx,%r9,8), %xmm0
    movsd  32(%rcx,%r10,8), %xmm2
    subsd  %xmm0, %xmm2
    mulsd  %xmm4, %xmm2
    mulsd  %xmm7, %xmm2
    subsd  %xmm2, %xmm1

    divsd  (%rdx,%r8,8), %xmm1      # / density
    maxsd  %xmm6, %xmm1             # max with smalle
    movsd  %xmm1, 32(%rdx,%r8,8)

    # ---- internal energy (comp5) = totalE - 0.5*(vx^2+vy^2+vz^2) ----
    movsd  8(%rdx,%r8,8), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rdx,%r8,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rdx,%r8,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    mulsd  %xmm8, %xmm0             # 0.5 *
    movsd  32(%rdx,%r8,8), %xmm1    # total energy
    subsd  %xmm0, %xmm1
    maxsd  %xmm6, %xmm1             # smalle
    movsd  %xmm1, 40(%rdx,%r8,8)

    incq   %rbx
    jmp    .Lloop

.Ldone:
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5

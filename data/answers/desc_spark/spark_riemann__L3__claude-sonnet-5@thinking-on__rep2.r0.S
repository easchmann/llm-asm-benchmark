# spark_riemann: HLLC/HLLE Riemann solver, x86-64 SysV, AT&T syntax.
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# Args: n=%rdi, qm=%rsi, qp=%rdx, shock=%rcx, hybrid=%r8, tiny=%xmm0, flux=%r9

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann,@function
spark_riemann:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $224, %rsp

    # r12 = pointer into qp for left state of current face (face f -> qp cell f-1)
    mov  %rdx, %r12
    # r13 = pointer into qm for right state of current face (face f -> qm cell f)
    mov  %rsi, %r13
    add  $56, %r13
    # r14 = shockL pointer, rbp = shockR pointer
    mov  %rcx, %r14
    mov  %rcx, %rbp
    add  $8, %rbp
    # r15 = flux pointer
    mov  %r9, %r15
    # r11 = hybrid
    mov  %r8, %r11
    # r10 = loop count = n+1
    mov  %rdi, %r10
    inc  %r10
    # xmm15 = tiny
    movsd %xmm0, %xmm15

    test %r10, %r10
    jz   .Ldone

.Lloop:
    # ---- tiny check: rhoL, rhoR, pL, pR ----
    pxor  %xmm0, %xmm0
    movsd (%r12), %xmm1
    ucomisd %xmm0, %xmm1
    jbe  .Lchk2
    ucomisd %xmm15, %xmm1
    jae  .Lchk2
    jmp  .Lzeroflux
.Lchk2:
    movsd (%r13), %xmm1
    ucomisd %xmm0, %xmm1
    jbe  .Lchk3
    ucomisd %xmm15, %xmm1
    jae  .Lchk3
    jmp  .Lzeroflux
.Lchk3:
    movsd 32(%r12), %xmm1
    ucomisd %xmm0, %xmm1
    jbe  .Lchk4
    ucomisd %xmm15, %xmm1
    jae  .Lchk4
    jmp  .Lzeroflux
.Lchk4:
    movsd 32(%r13), %xmm1
    ucomisd %xmm0, %xmm1
    jbe  .Lmain
    ucomisd %xmm15, %xmm1
    jae  .Lmain
.Lzeroflux:
    pxor  %xmm0, %xmm0
    movsd %xmm0, (%r15)
    movsd %xmm0, 8(%r15)
    movsd %xmm0, 16(%r15)
    movsd %xmm0, 24(%r15)
    movsd %xmm0, 32(%r15)
    jmp  .Lnext

.Lmain:
    # ---- SL, SR (Davis wave speeds) ----
    movsd 40(%r12), %xmm0
    mulsd 32(%r12), %xmm0
    divsd (%r12), %xmm0
    sqrtsd %xmm0, %xmm0        # csL

    movsd 40(%r13), %xmm1
    mulsd 32(%r13), %xmm1
    divsd (%r13), %xmm1
    sqrtsd %xmm1, %xmm1        # csR

    movsd 8(%r12), %xmm2       # uL
    movsd 8(%r13), %xmm3       # uR

    movsd %xmm2, %xmm4
    subsd %xmm0, %xmm4          # uL-csL
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5          # uR-csR
    minsd %xmm5, %xmm4          # SL
    movsd %xmm4, 160(%rsp)

    addsd %xmm0, %xmm2          # uL+csL
    addsd %xmm1, %xmm3          # uR+csR
    maxsd %xmm3, %xmm2          # SR
    movsd %xmm2, 168(%rsp)

    # ---- EL ----
    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r12), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r12), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 48(%r12), %xmm0
    movsd %xmm0, 176(%rsp)

    # ---- ER ----
    movsd 8(%r13), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r13), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r13), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 48(%r13), %xmm0
    movsd %xmm0, 184(%rsp)

    # ---- UL, FL ----
    movsd (%r12), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r12), %xmm1
    movsd %xmm1, 8(%rsp)
    movsd %xmm0, %xmm2
    mulsd 16(%r12), %xmm2
    movsd %xmm2, 16(%rsp)
    movsd %xmm0, %xmm3
    mulsd 24(%r12), %xmm3
    movsd %xmm3, 24(%rsp)
    movsd 176(%rsp), %xmm4
    movsd %xmm4, 32(%rsp)

    movsd %xmm1, 40(%rsp)
    movsd %xmm1, %xmm5
    mulsd 8(%r12), %xmm5
    addsd 32(%r12), %xmm5
    movsd %xmm5, 48(%rsp)
    movsd %xmm2, %xmm6
    mulsd 8(%r12), %xmm6
    movsd %xmm6, 56(%rsp)
    movsd %xmm3, %xmm7
    mulsd 8(%r12), %xmm7
    movsd %xmm7, 64(%rsp)
    movsd 176(%rsp), %xmm0
    addsd 32(%r12), %xmm0
    mulsd 8(%r12), %xmm0
    movsd %xmm0, 72(%rsp)

    # ---- UR, FR ----
    movsd (%r13), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r13), %xmm1
    movsd %xmm1, 88(%rsp)
    movsd %xmm0, %xmm2
    mulsd 16(%r13), %xmm2
    movsd %xmm2, 96(%rsp)
    movsd %xmm0, %xmm3
    mulsd 24(%r13), %xmm3
    movsd %xmm3, 104(%rsp)
    movsd 184(%rsp), %xmm4
    movsd %xmm4, 112(%rsp)

    movsd %xmm1, 120(%rsp)
    movsd %xmm1, %xmm5
    mulsd 8(%r13), %xmm5
    addsd 32(%r13), %xmm5
    movsd %xmm5, 128(%rsp)
    movsd %xmm2, %xmm6
    mulsd 8(%r13), %xmm6
    movsd %xmm6, 136(%rsp)
    movsd %xmm3, %xmm7
    mulsd 8(%r13), %xmm7
    movsd %xmm7, 144(%rsp)
    movsd 184(%rsp), %xmm0
    addsd 32(%r13), %xmm0
    mulsd 8(%r13), %xmm0
    movsd %xmm0, 152(%rsp)

    # ---- choose HLLE or HLLC ----
    test %r11, %r11
    jz   .Lhllc_entry
    mov  (%r14), %rax
    or   (%rbp), %rax
    jz   .Lhllc_entry
    jmp  .Lhlle_entry

    # =========================== HLLE ===========================
.Lhlle_entry:
    movsd 160(%rsp), %xmm0
    pxor  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja   .Lhlle_left
    movsd 168(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb   .Lhlle_right

    movsd 168(%rsp), %xmm2        # SR
    movsd 160(%rsp), %xmm3        # SL
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4             # SR-SL
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5              # SR*SL
    mov  $0, %r9
.Lmix:
    movsd 40(%rsp,%r9,1), %xmm6     # FL
    mulsd %xmm2, %xmm6
    movsd 120(%rsp,%r9,1), %xmm7     # FR
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd 80(%rsp,%r9,1), %xmm8       # UR
    subsd 0(%rsp,%r9,1), %xmm8          # UR-UL
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, (%r15,%r9,1)
    add  $8, %r9
    cmp  $40, %r9
    jl   .Lmix
    jmp  .Lnext

.Lhlle_left:
    movsd 40(%rsp), %xmm0
    movsd %xmm0, (%r15)
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 8(%r15)
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 16(%r15)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 24(%r15)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 32(%r15)
    jmp  .Lnext

.Lhlle_right:
    movsd 120(%rsp), %xmm0
    movsd %xmm0, (%r15)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%r15)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%r15)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%r15)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%r15)
    jmp  .Lnext

    # =========================== HLLC ===========================
.Lhllc_entry:
    movsd 160(%rsp), %xmm0         # SL
    pxor  %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae  .Lhllc_left

    movsd 8(%r13), %xmm2            # uR
    movsd 168(%rsp), %xmm3           # SR
    subsd %xmm2, %xmm3                # SR-uR
    movsd (%r13), %xmm4                # rhoR
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6                   # A_R = rhoR*(SR-uR)
    movsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5                    # A_R*uR

    movsd 8(%r12), %xmm7                   # uL
    movsd %xmm0, %xmm8
    subsd %xmm7, %xmm8                       # SL-uL
    movsd (%r12), %xmm9                        # rhoL
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10                          # A_L = rhoL*(SL-uL)
    movsd %xmm10, %xmm11
    mulsd %xmm7, %xmm11                           # A_L*uL

    movsd %xmm5, %xmm12
    subsd %xmm11, %xmm12                           # A_R*uR - A_L*uL
    addsd 32(%r12), %xmm12                           # +pL
    subsd 32(%r13), %xmm12                            # -pR
    movsd %xmm6, %xmm13
    subsd %xmm10, %xmm13                               # A_R - A_L
    divsd %xmm13, %xmm12                                # qs
    movsd %xmm12, 192(%rsp)

    movsd %xmm12, %xmm14
    subsd %xmm7, %xmm14                                  # qs-uL
    mulsd %xmm10, %xmm14                                  # A_L*(qs-uL)
    addsd 32(%r12), %xmm14                                 # ps
    movsd %xmm14, 200(%rsp)

    pxor  %xmm1, %xmm1
    ucomisd %xmm1, %xmm12
    jae  .Lhllc_star_left

    movsd 168(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    jae  .Lhllc_star_right

    jmp  .Lhllc_right

.Lhllc_star_left:
    movsd %xmm0, %xmm2
    movsd %xmm2, %xmm3
    subsd 8(%r12), %xmm3          # S-uL
    movsd %xmm2, %xmm4
    subsd %xmm12, %xmm4            # S-qs
    movsd %xmm3, %xmm5
    divsd %xmm4, %xmm5              # r
    movsd (%r12), %xmm6
    mulsd %xmm5, %xmm6               # Ustar0
    movsd %xmm6, %xmm7
    mulsd %xmm12, %xmm7               # Ustar1
    movsd (%r12), %xmm8
    mulsd 16(%r12), %xmm8
    mulsd %xmm5, %xmm8                 # Ustar2
    movsd (%r12), %xmm9
    mulsd 24(%r12), %xmm9
    mulsd %xmm5, %xmm9                  # Ustar3
    movsd 200(%rsp), %xmm10
    mulsd %xmm12, %xmm10                  # ps*qs
    movsd 32(%r12), %xmm11
    mulsd 8(%r12), %xmm11                  # pL*uL
    subsd %xmm11, %xmm10
    divsd %xmm4, %xmm10
    movsd 176(%rsp), %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm10, %xmm13                    # Ustar4

    movsd %xmm6, %xmm14
    subsd 0(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 40(%rsp), %xmm14
    movsd %xmm14, (%r15)

    movsd %xmm7, %xmm14
    subsd 8(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 48(%rsp), %xmm14
    movsd %xmm14, 8(%r15)

    movsd %xmm8, %xmm14
    subsd 16(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 56(%rsp), %xmm14
    movsd %xmm14, 16(%r15)

    movsd %xmm9, %xmm14
    subsd 24(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 64(%rsp), %xmm14
    movsd %xmm14, 24(%r15)

    movsd %xmm13, %xmm14
    subsd 32(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 72(%rsp), %xmm14
    movsd %xmm14, 32(%r15)
    jmp  .Lnext

.Lhllc_star_right:
    movsd 168(%rsp), %xmm0
    movsd %xmm0, %xmm2
    movsd %xmm2, %xmm3
    subsd 8(%r13), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm12, %xmm4
    movsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd (%r13), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm12, %xmm7
    movsd (%r13), %xmm8
    mulsd 16(%r13), %xmm8
    mulsd %xmm5, %xmm8
    movsd (%r13), %xmm9
    mulsd 24(%r13), %xmm9
    mulsd %xmm5, %xmm9
    movsd 200(%rsp), %xmm10
    mulsd %xmm12, %xmm10
    movsd 32(%r13), %xmm11
    mulsd 8(%r13), %xmm11
    subsd %xmm11, %xmm10
    divsd %xmm4, %xmm10
    movsd 184(%rsp), %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm10, %xmm13

    movsd %xmm6, %xmm14
    subsd 80(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 120(%rsp), %xmm14
    movsd %xmm14, (%r15)

    movsd %xmm7, %xmm14
    subsd 88(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 128(%rsp), %xmm14
    movsd %xmm14, 8(%r15)

    movsd %xmm8, %xmm14
    subsd 96(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 136(%rsp), %xmm14
    movsd %xmm14, 16(%r15)

    movsd %xmm9, %xmm14
    subsd 104(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 144(%rsp), %xmm14
    movsd %xmm14, 24(%r15)

    movsd %xmm13, %xmm14
    subsd 112(%rsp), %xmm14
    mulsd %xmm2, %xmm14
    addsd 152(%rsp), %xmm14
    movsd %xmm14, 32(%r15)
    jmp  .Lnext

.Lhllc_left:
    movsd 40(%rsp), %xmm0
    movsd %xmm0, (%r15)
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 8(%r15)
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 16(%r15)
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 24(%r15)
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 32(%r15)
    jmp  .Lnext

.Lhllc_right:
    movsd 120(%rsp), %xmm0
    movsd %xmm0, (%r15)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%r15)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%r15)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%r15)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%r15)
    jmp  .Lnext

.Lnext:
    add  $56, %r12
    add  $56, %r13
    add  $8, %r14
    add  $8, %rbp
    add  $40, %r15
    dec  %r10
    jnz  .Lloop

.Ldone:
    add  $224, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    ret

    .size spark_riemann, .-spark_riemann

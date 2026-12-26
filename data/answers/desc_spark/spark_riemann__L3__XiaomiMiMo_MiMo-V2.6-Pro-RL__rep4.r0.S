# spark_riemann: HLLC / HLLE Riemann flux at all faces.
#   void spark_riemann(long n, const double *qm, const double *qp,
#                      const long *shock, long hybrid, double tiny, double *flux);
#
# System V args: rdi = n, rsi = qm, rdx = qp, rcx = shock,
#                r8 = hybrid, xmm0 = tiny, r9 = flux
#
# Working storage (relative to rsp):
#   +0x00 : left  block (128 bytes): U[0..4] +0x00..+0x20, F[0..4] +0x28..+0x48,
#                                    u +0x50, c +0x58, p +0x60
#   +0x80 : right block (128 bytes): same layout, so U right at +0x80.., F at +0xA8..,
#                                    u +0xD0, c +0xD8, p +0xE0
#   +0x100 SL, +0x108 SR, +0x110 qs, +0x118 ps

    .text
    .p2align 4
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $384, %rsp

    movapd  %xmm0, %xmm15              # xmm15 = tiny
    leaq    1(%rdi), %r14              # number of faces = n+1
    movq    %r8, %r15                  # hybrid
    movq    %rdx, %r10                 # left state  = qp + 56*f
    leaq    56(%rsi), %r11             # right state = qm + 56*(f+1)
    movq    %rcx, %r12                 # &shock[f]    (cell f-1)
    leaq    8(%rcx), %r13              # &shock[f+1]  (cell f)
                                       # r9 = flux + 40*f

    .p2align 4
.Lface:
    # ---- zero flux if some density/pressure lies in (0, tiny) ----
    xorpd   %xmm6, %xmm6
    movsd   (%r10), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     .Lc1
    ucomisd %xmm15, %xmm0
    jb      .Lzero
.Lc1:
    movsd   32(%r10), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     .Lc2
    ucomisd %xmm15, %xmm0
    jb      .Lzero
.Lc2:
    movsd   (%r11), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     .Lc3
    ucomisd %xmm15, %xmm0
    jb      .Lzero
.Lc3:
    movsd   32(%r11), %xmm0
    ucomisd %xmm6, %xmm0
    jbe     .Lstates
    ucomisd %xmm15, %xmm0
    jb      .Lzero

.Lstates:
    # ================= left state =================
    movsd   (%r10), %xmm0              # rho
    movsd   8(%r10), %xmm1             # u
    movsd   16(%r10), %xmm2            # v
    movsd   24(%r10), %xmm3            # w
    movsd   32(%r10), %xmm4            # p
    movsd   40(%r10), %xmm5            # gamma
    movsd   48(%r10), %xmm6            # internal energy / volume
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5              # c = sqrt(gamma*p/rho)
    movsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7              # u^2
    movsd   %xmm2, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7              # u^2+v^2+w^2
    mulsd   %xmm0, %xmm7
    mulsd   .Lhalf(%rip), %xmm7       # 0.5*rho*(...)
    addsd   %xmm6, %xmm7              # E
    movsd   %xmm0, 0x00(%rsp)         # U0
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8              # rho*u
    movsd   %xmm8, 0x08(%rsp)         # U1
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9              # rho*v
    movsd   %xmm9, 0x10(%rsp)         # U2
    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10             # rho*w
    movsd   %xmm10, 0x18(%rsp)        # U3
    movsd   %xmm7, 0x20(%rsp)         # U4 = E
    movsd   %xmm8, 0x28(%rsp)         # F0 = rho*u
    movapd  %xmm8, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm9, 0x30(%rsp)         # F1 = rho*u*u + p
    movapd  %xmm8, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 0x38(%rsp)         # F2 = rho*u*v
    movapd  %xmm8, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, 0x40(%rsp)         # F3 = rho*u*w
    movapd  %xmm7, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 0x48(%rsp)         # F4 = (E+p)*u
    movsd   %xmm1, 0x50(%rsp)         # u
    movsd   %xmm5, 0x58(%rsp)         # c
    movsd   %xmm4, 0x60(%rsp)         # p

    # ================= right state =================
    movsd   (%r11), %xmm0
    movsd   8(%r11), %xmm1
    movsd   16(%r11), %xmm2
    movsd   24(%r11), %xmm3
    movsd   32(%r11), %xmm4
    movsd   40(%r11), %xmm5
    movsd   48(%r11), %xmm6
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5
    movsd   %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm2, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .Lhalf(%rip), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm0, 0x80(%rsp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 0x88(%rsp)
    movapd  %xmm0, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 0x90(%rsp)
    movapd  %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    movsd   %xmm10, 0x98(%rsp)
    movsd   %xmm7, 0xA0(%rsp)
    movsd   %xmm8, 0xA8(%rsp)
    movapd  %xmm8, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm4, %xmm9
    movsd   %xmm9, 0xB0(%rsp)
    movapd  %xmm8, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, 0xB8(%rsp)
    movapd  %xmm8, %xmm9
    mulsd   %xmm3, %xmm9
    movsd   %xmm9, 0xC0(%rsp)
    movapd  %xmm7, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 0xC8(%rsp)
    movsd   %xmm1, 0xD0(%rsp)
    movsd   %xmm5, 0xD8(%rsp)
    movsd   %xmm4, 0xE0(%rsp)

    # ================= wave speeds (Davis) =================
    movsd   0x50(%rsp), %xmm0         # uL
    movsd   0x58(%rsp), %xmm1         # cL
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2              # uL-cL
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3              # uL+cL
    movsd   0xD0(%rsp), %xmm4         # uR
    movsd   0xD8(%rsp), %xmm5         # cR
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6              # uR-cR
    movapd  %xmm4, %xmm7
    addsd   %xmm5, %xmm7              # uR+cR
    movapd  %xmm2, %xmm8
    minsd   %xmm6, %xmm8
    movsd   %xmm8, 0x100(%rsp)        # SL
    movapd  %xmm3, %xmm9
    maxsd   %xmm7, %xmm9
    movsd   %xmm9, 0x108(%rsp)        # SR

    # ================= solver selection =================
    testq   %r15, %r15
    jz      .Lhllc
    movq    (%r12), %rax
    orq     (%r13), %rax
    jz      .Lhllc

    # ---- HLLE ----
    xorpd   %xmm3, %xmm3
    movsd   0x100(%rsp), %xmm0        # SL
    ucomisd %xmm3, %xmm0
    ja      .LfluxL                   # SL > 0
    movsd   0x108(%rsp), %xmm0        # SR
    ucomisd %xmm3, %xmm0
    jb      .LfluxR                   # SR < 0
    movsd   0x108(%rsp), %xmm12       # SR
    movsd   0x100(%rsp), %xmm11       # SL
    movapd  %xmm12, %xmm13
    mulsd   %xmm11, %xmm13            # SR*SL
    movapd  %xmm12, %xmm10
    subsd   %xmm11, %xmm10            # SR - SL

    movsd   0x28(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   0xA8(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   0x80(%rsp), %xmm1
    subsd   0x00(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 0(%r9)

    movsd   0x30(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   0xB0(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   0x88(%rsp), %xmm1
    subsd   0x08(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 8(%r9)

    movsd   0x38(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   0xB8(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   0x90(%rsp), %xmm1
    subsd   0x10(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 16(%r9)

    movsd   0x40(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   0xC0(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   0x98(%rsp), %xmm1
    subsd   0x18(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 24(%r9)

    movsd   0x48(%rsp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   0xC8(%rsp), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   0xA0(%rsp), %xmm1
    subsd   0x20(%rsp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

    # ---- HLLC ----
.Lhllc:
    xorpd   %xmm3, %xmm3
    movsd   0x100(%rsp), %xmm0        # SL
    ucomisd %xmm3, %xmm0
    jae     .LfluxL                   # SL >= 0 -> left physical flux

    movsd   0x100(%rsp), %xmm0
    subsd   0x50(%rsp), %xmm0         # SL - uL
    movsd   0x108(%rsp), %xmm1
    subsd   0xD0(%rsp), %xmm1         # SR - uR
    movsd   0x08(%rsp), %xmm2
    mulsd   %xmm0, %xmm2              # rhoL*uL*(SL-uL)
    movsd   0x88(%rsp), %xmm3
    mulsd   %xmm1, %xmm3              # rhoR*uR*(SR-uR)
    movsd   0x80(%rsp), %xmm4
    mulsd   %xmm1, %xmm4              # rhoR*(SR-uR)
    movsd   0x00(%rsp), %xmm5
    mulsd   %xmm0, %xmm5              # rhoL*(SL-uL)
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6              # denominator
    movapd  %xmm3, %xmm7
    subsd   %xmm2, %xmm7
    addsd   0x60(%rsp), %xmm7         # + pL
    subsd   0xE0(%rsp), %xmm7         # - pR
    divsd   %xmm6, %xmm7              # qs
    movsd   %xmm7, 0x110(%rsp)
    movapd  %xmm7, %xmm8
    subsd   0x50(%rsp), %xmm8         # qs - uL
    mulsd   %xmm5, %xmm8
    addsd   0x60(%rsp), %xmm8         # + pL
    movsd   %xmm8, 0x118(%rsp)        # ps

    xorpd   %xmm9, %xmm9
    ucomisd %xmm9, %xmm7
    jae     .LstarL                   # qs >= 0
    movsd   0x108(%rsp), %xmm0
    ucomisd %xmm9, %xmm0
    jae     .LstarR                   # SR >= 0
    jmp     .LfluxR

.LstarL:
    leaq    (%rsp), %rbx
    movsd   0x100(%rsp), %xmm9        # S = SL
    jmp     .Lstar
.LstarR:
    leaq    0x80(%rsp), %rbx
    movsd   0x108(%rsp), %xmm9        # S = SR

.Lstar:
    movapd  %xmm9, %xmm10
    subsd   0x110(%rsp), %xmm10       # S - qs
    movapd  %xmm9, %xmm11
    subsd   0x50(%rbx), %xmm11        # S - u
    divsd   %xmm10, %xmm11            # r
    movsd   0x118(%rsp), %xmm12       # ps
    mulsd   0x110(%rsp), %xmm12       # ps*qs
    movsd   0x60(%rbx), %xmm13        # p
    mulsd   0x50(%rbx), %xmm13        # p*u
    subsd   %xmm13, %xmm12
    divsd   %xmm10, %xmm12            # (ps*qs - p*u)/(S-qs)

    movsd   0x00(%rbx), %xmm0         # rho
    mulsd   %xmm11, %xmm0             # rho*r
    movapd  %xmm0, %xmm1
    mulsd   0x110(%rsp), %xmm1        # rho*r*qs
    movsd   0x10(%rbx), %xmm2         # rho*v
    mulsd   %xmm11, %xmm2
    movsd   0x18(%rbx), %xmm3         # rho*w
    mulsd   %xmm11, %xmm3
    movsd   0x20(%rbx), %xmm4         # E
    mulsd   %xmm11, %xmm4
    addsd   %xmm12, %xmm4

    movsd   %xmm0, %xmm5
    subsd   0x00(%rbx), %xmm5
    mulsd   %xmm9, %xmm5
    addsd   0x28(%rbx), %xmm5
    movsd   %xmm5, 0(%r9)
    movsd   %xmm1, %xmm5
    subsd   0x08(%rbx), %xmm5
    mulsd   %xmm9, %xmm5
    addsd   0x30(%rbx), %xmm5
    movsd   %xmm5, 8(%r9)
    movsd   %xmm2, %xmm5
    subsd   0x10(%rbx), %xmm5
    mulsd   %xmm9, %xmm5
    addsd   0x38(%rbx), %xmm5
    movsd   %xmm5, 16(%r9)
    movsd   %xmm3, %xmm5
    subsd   0x18(%rbx), %xmm5
    mulsd   %xmm9, %xmm5
    addsd   0x40(%rbx), %xmm5
    movsd   %xmm5, 24(%r9)
    movsd   %xmm4, %xmm5
    subsd   0x20(%rbx), %xmm5
    mulsd   %xmm9, %xmm5
    addsd   0x48(%rbx), %xmm5
    movsd   %xmm5, 32(%r9)
    jmp     .Lnext

.LfluxL:
    leaq    (%rsp), %rbx
    jmp     .LcopyF
.LfluxR:
    leaq    0x80(%rsp), %rbx
.LcopyF:
    movsd   0x28(%rbx), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   0x30(%rbx), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   0x38(%rbx), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   0x40(%rbx), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   0x48(%rbx), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext:
    addq    $40, %r9
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Lface

    addq    $384, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits

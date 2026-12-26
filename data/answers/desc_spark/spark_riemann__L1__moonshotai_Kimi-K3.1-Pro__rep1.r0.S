    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann, @function

    # Branch to the zero-flux path if 0 < value < tiny.
    .macro CHECK_SMALL addr
    movsd   \addr, %xmm0
    comisd  %xmm14, %xmm0
    jbe     .Lsmall_done\@
    comisd  %xmm15, %xmm0
    jb      .Lzero_face
.Lsmall_done\@:
    .endm

    # Construct E, U[5], and F[5] for one state.
    # Arguments: state pointer, E offset, U offset, F offset.
    .macro MAKE_SIDE ptr, eoff, uoff, foff
    movsd   0(\ptr), %xmm0             # rho
    movsd   8(\ptr), %xmm1             # u
    movsd   16(\ptr), %xmm2            # v
    movsd   24(\ptr), %xmm3            # w

    movsd   %xmm1, %xmm4
    mulsd   %xmm4, %xmm4               # u^2
    movsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4               # u^2 + v^2
    movsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4               # u^2 + v^2 + w^2
    mulsd   %xmm0, %xmm4
    mulsd   %xmm13, %xmm4
    addsd   48(\ptr), %xmm4            # E = kinetic energy + re
    movsd   %xmm4, \eoff(%rsp)

    leaq    \uoff(%rsp), %r10
    leaq    \foff(%rsp), %r11

    movsd   %xmm0, 0(%r10)             # U: rho
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 8(%r10)             # U: rho*u
    movsd   %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, 16(%r10)            # U: rho*v
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 24(%r10)            # U: rho*w
    movsd   %xmm4, 32(%r10)            # U: E

    movsd   8(%r10), %xmm5
    movsd   %xmm5, 0(%r11)             # F: rho*u
    mulsd   %xmm1, %xmm5
    addsd   32(\ptr), %xmm5
    movsd   %xmm5, 8(%r11)             # F: rho*u*u + p

    movsd   16(%r10), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 16(%r11)            # F: rho*u*v

    movsd   24(%r10), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 24(%r11)            # F: rho*u*w

    movsd   %xmm4, %xmm5
    addsd   32(\ptr), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 32(%r11)            # F: (E+p)*u
    .endm

    .p2align 4
spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp

    # Local stack layout:
    #   0: SL             8: SR
    #  16: E_L           24: E_R
    #  32: qs            40: ps
    #  48: selected S    56: denominator d
    #  64: U_L[5]       104: U_R[5]
    # 144: F_L[5]       184: F_R[5]
    # 224: Us[5]
    # 264: c_L          272: c_R
    # 280: rho_L*(SL-u_L)
    # 288: rho_R*(SR-u_R)
    # 296: S-u_K

    movq    %rdx, %r12                 # L = qp of cell -1
    leaq    56(%rsi), %r13             # R = qm of cell 0
    movq    %rcx, %r14                 # &shock[0]
    movq    %r9, %r15                  # current flux output
    leaq    1(%rdi), %rbx              # n+1 faces

    movsd   %xmm0, %xmm15              # tiny
    xorpd   %xmm14, %xmm14             # 0.0
    movsd   .LC_half(%rip), %xmm13     # 0.5

.Lface_loop:
    CHECK_SMALL 0(%r12)
    CHECK_SMALL 0(%r13)
    CHECK_SMALL 32(%r12)
    CHECK_SMALL 32(%r13)

    # Sound speeds.
    movsd   40(%r12), %xmm0
    mulsd   32(%r12), %xmm0
    divsd   0(%r12), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 264(%rsp)

    movsd   40(%r13), %xmm0
    mulsd   32(%r13), %xmm0
    divsd   0(%r13), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 272(%rsp)

    # SL = min(u_L-c_L, u_R-c_R).
    movsd   8(%r12), %xmm1
    subsd   264(%rsp), %xmm1
    movsd   8(%r13), %xmm2
    subsd   272(%rsp), %xmm2
    minsd   %xmm2, %xmm1
    movsd   %xmm1, 0(%rsp)

    # SR = max(u_L+c_L, u_R+c_R).
    movsd   8(%r12), %xmm1
    addsd   264(%rsp), %xmm1
    movsd   8(%r13), %xmm2
    addsd   272(%rsp), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%rsp)

    MAKE_SIDE %r12, 16, 64, 144
    MAKE_SIDE %r13, 24, 104, 184

    testq   %r8, %r8
    je      .Lhllc
    movq    0(%r14), %rax
    orq     8(%r14), %rax
    jne     .Lhlle
    jmp     .Lhllc

.Lhlle:
    movsd   0(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    ja      .Lcopy_fl                  # SL > 0

    movsd   8(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jb      .Lcopy_fr                  # SR < 0

    movsd   8(%rsp), %xmm3
    subsd   0(%rsp), %xmm3
    movsd   %xmm3, 56(%rsp)            # SR-SL

    xorl    %eax, %eax
.Lhlle_component_loop:
    movsd   8(%rsp), %xmm0
    mulsd   144(%rsp,%rax), %xmm0      # SR*F_L
    movsd   0(%rsp), %xmm1
    mulsd   184(%rsp,%rax), %xmm1      # SL*F_R
    subsd   %xmm1, %xmm0

    movsd   8(%rsp), %xmm1
    mulsd   0(%rsp), %xmm1             # SR*SL
    movsd   104(%rsp,%rax), %xmm2
    subsd   64(%rsp,%rax), %xmm2       # U_R-U_L
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   56(%rsp), %xmm0
    movsd   %xmm0, (%r15,%rax)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhlle_component_loop
    jmp     .Lnext_face

.Lhllc:
    movsd   0(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jae     .Lcopy_fl                  # SL >= 0

    # A_R = rho_R*(SR-u_R), and its contribution to the qs numerator.
    movsd   8(%rsp), %xmm0
    subsd   8(%r13), %xmm0             # SR-u_R
    movsd   0(%r13), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 288(%rsp)           # A_R
    movsd   112(%rsp), %xmm2           # rho_R*u_R
    mulsd   %xmm0, %xmm2

    # A_L = rho_L*(SL-u_L), and its contribution to the qs numerator.
    movsd   0(%rsp), %xmm3
    subsd   8(%r12), %xmm3             # SL-u_L
    movsd   0(%r12), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 280(%rsp)           # A_L
    movsd   72(%rsp), %xmm5            # rho_L*u_L
    mulsd   %xmm3, %xmm5

    subsd   %xmm5, %xmm2
    addsd   32(%r12), %xmm2            # + p_L
    subsd   32(%r13), %xmm2            # - p_R

    movsd   288(%rsp), %xmm0
    subsd   280(%rsp), %xmm0           # A_R-A_L
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 32(%rsp)            # qs

    # ps = A_L*(qs-u_L) + p_L.
    movsd   32(%rsp), %xmm0
    subsd   8(%r12), %xmm0
    mulsd   280(%rsp), %xmm0
    addsd   32(%r12), %xmm0
    movsd   %xmm0, 40(%rsp)

    movsd   32(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jae     .Lstar_left                # qs >= 0

    movsd   8(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jae     .Lstar_right               # SR >= 0
    jmp     .Lcopy_fr

.Lstar_left:
    movq    %r12, %r10                 # selected state
    leaq    64(%rsp), %r11             # selected U
    leaq    144(%rsp), %rdi            # selected F
    leaq    16(%rsp), %rsi             # selected E
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)            # S = SL
    jmp     .Lmake_star

.Lstar_right:
    movq    %r13, %r10
    leaq    104(%rsp), %r11
    leaq    184(%rsp), %rdi
    leaq    24(%rsp), %rsi
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)            # S = SR

.Lmake_star:
    movsd   48(%rsp), %xmm0
    subsd   32(%rsp), %xmm0
    movsd   %xmm0, 56(%rsp)            # d = S-qs

    movsd   48(%rsp), %xmm0
    subsd   8(%r10), %xmm0
    movsd   %xmm0, 296(%rsp)           # S-u_K

    # Us[0] and Us[1].
    movsd   0(%r10), %xmm1
    mulsd   296(%rsp), %xmm1
    divsd   56(%rsp), %xmm1
    movsd   %xmm1, 224(%rsp)
    mulsd   32(%rsp), %xmm1
    movsd   %xmm1, 232(%rsp)

    # Us[2] = rho*v*(S-u)/d.
    movsd   0(%r10), %xmm0
    mulsd   16(%r10), %xmm0
    mulsd   296(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)

    # Us[3] = rho*w*(S-u)/d.
    movsd   0(%r10), %xmm0
    mulsd   24(%r10), %xmm0
    mulsd   296(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)

    # Us[4] = E*(S-u)/d + (ps*qs-p*u)/d.
    movsd   (%rsi), %xmm0
    mulsd   296(%rsp), %xmm0
    divsd   56(%rsp), %xmm0

    movsd   40(%rsp), %xmm1
    mulsd   32(%rsp), %xmm1
    movsd   32(%r10), %xmm2
    mulsd   8(%r10), %xmm2
    subsd   %xmm2, %xmm1
    divsd   56(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 256(%rsp)

    # F = F_K + S*(Us-U_K).
    xorl    %eax, %eax
.Lhllc_component_loop:
    movsd   224(%rsp,%rax), %xmm0
    subsd   (%r11,%rax), %xmm0
    mulsd   48(%rsp), %xmm0
    addsd   (%rdi,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhllc_component_loop
    jmp     .Lnext_face

.Lcopy_fl:
    leaq    144(%rsp), %r10
    jmp     .Lcopy_vector
.Lcopy_fr:
    leaq    184(%rsp), %r10

.Lcopy_vector:
    xorl    %eax, %eax
.Lcopy_loop:
    movsd   (%r10,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lcopy_loop
    jmp     .Lnext_face

.Lzero_face:
    movq    $0, 0(%r15)
    movq    $0, 8(%r15)
    movq    $0, 16(%r15)
    movq    $0, 24(%r15)
    movq    $0, 32(%r15)

.Lnext_face:
    addq    $56, %r12
    addq    $56, %r13
    addq    $8, %r14
    addq    $40, %r15
    decq    %rbx
    jne     .Lface_loop

    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits

# spark_riemann - HLLE/HLLC Riemann flux (x86-64 SysV, AT&T syntax)
    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $384, %rsp

    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # qm
    movq    %rdx, %r13        # qp
    movq    %rcx, %r14        # shock
    movq    %r8,  %r15        # hybrid
    movsd   %xmm0, 0(%rsp)    # tiny
    movq    %r9,  %rbp        # flux

    xorq    %r10, %r10

.face_loop:
    cmpq    %rbx, %r10
    jg      .done

    movq    %r10, %rax
    imulq   $56, %rax, %rax
    leaq    (%r13, %rax), %r8
    leaq    1(%r10), %rax
    imulq   $56, %rax, %rax
    leaq    (%r12, %rax), %r9
    movq    %r10, %rax
    imulq   $40, %rax, %rax
    leaq    (%rbp, %rax), %r11

    # layout: 16 rhoL 24 uL 32 vL 40 wL 48 pL 56 gL 64 reL
    #         72 rhoR 80 uR 88 vR 96 wR 104 pR 112 gR 120 reR
    #         128 cL 136 cR 144 SL 152 SR 160 EL 168 ER
    #         176 qs 184 ps 192 flagK(0=L,1=R) 200 S
    #         208 rhoK 216 uK 224 vK 232 wK 240 pK_orig 248 EK
    #         256 Us0 264 Us1 272 Us2 280 Us3 288 Us4
    #         296 UK0 304 UK1 312 UK2 320 UK3
    movsd   0(%r8), %xmm0 ; movsd %xmm0, 16(%rsp)
    movsd   8(%r8), %xmm0 ; movsd %xmm0, 24(%rsp)
    movsd   16(%r8), %xmm0 ; movsd %xmm0, 32(%rsp)
    movsd   24(%r8), %xmm0 ; movsd %xmm0, 40(%rsp)
    movsd   32(%r8), %xmm0 ; movsd %xmm0, 48(%rsp)
    movsd   40(%r8), %xmm0 ; movsd %xmm0, 56(%rsp)
    movsd   48(%r8), %xmm0 ; movsd %xmm0, 64(%rsp)

    movsd   0(%r9), %xmm0 ; movsd %xmm0, 72(%rsp)
    movsd   8(%r9), %xmm0 ; movsd %xmm0, 80(%rsp)
    movsd   16(%r9), %xmm0 ; movsd %xmm0, 88(%rsp)
    movsd   24(%r9), %xmm0 ; movsd %xmm0, 96(%rsp)
    movsd   32(%r9), %xmm0 ; movsd %xmm0, 104(%rsp)
    movsd   40(%r9), %xmm0 ; movsd %xmm0, 112(%rsp)
    movsd   48(%r9), %xmm0 ; movsd %xmm0, 120(%rsp)

    movsd   0(%rsp), %xmm15
    pxor    %xmm14, %xmm14

    movsd   16(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .ck2
    comisd  %xmm0, %xmm15
    jbe     .ck2
    jmp     .zero_flux
.ck2:
    movsd   72(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .ck3
    comisd  %xmm0, %xmm15
    jbe     .ck3
    jmp     .zero_flux
.ck3:
    movsd   48(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .ck4
    comisd  %xmm0, %xmm15
    jbe     .ck4
    jmp     .zero_flux
.ck4:
    movsd   104(%rsp), %xmm0
    comisd  %xmm14, %xmm0
    jbe     .no_zero
    comisd  %xmm0, %xmm15
    jbe     .no_zero
    jmp     .zero_flux

.no_zero:
    movsd   56(%rsp), %xmm0
    mulsd   48(%rsp), %xmm0
    divsd   16(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 128(%rsp)

    movsd   112(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    divsd   72(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 136(%rsp)

    movsd   24(%rsp), %xmm0
    subsd   128(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    subsd   136(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   24(%rsp), %xmm0
    addsd   128(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    addsd   136(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)

    movsd   24(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   40(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   .half(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   64(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)

    movsd   80(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   .half(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   120(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)

    testq   %r15, %r15
    jz      .do_hllc
    movq    %r10, %rax
    movq    (%r14, %rax, 8), %rcx
    movq    8(%r14, %rax, 8), %rdx
    orq     %rdx, %rcx
    testq   %rcx, %rcx
    jnz     .do_hlle

.do_hllc:
    movsd   144(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .write_FL

    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   152(%rsp), %xmm1
    subsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0        # rhoR*uR*(SR-uR)

    movsd   16(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    movsd   144(%rsp), %xmm3
    subsd   24(%rsp), %xmm3
    mulsd   %xmm3, %xmm2         # rhoL*uL*(SL-uL)

    subsd   %xmm2, %xmm0
    addsd   48(%rsp), %xmm0
    subsd   104(%rsp), %xmm0     # numerator

    movsd   72(%rsp), %xmm4
    movsd   152(%rsp), %xmm5
    subsd   80(%rsp), %xmm5
    mulsd   %xmm5, %xmm4          # rhoR*(SR-uR)

    movsd   16(%rsp), %xmm6
    movsd   144(%rsp), %xmm7
    subsd   24(%rsp), %xmm7
    mulsd   %xmm7, %xmm6          # rhoL*(SL-uL)

    subsd   %xmm6, %xmm4          # denominator
    divsd   %xmm4, %xmm0          # qs
    movsd   %xmm0, 176(%rsp)

    movsd   %xmm0, %xmm1
    subsd   24(%rsp), %xmm1       # qs-uL
    movsd   16(%rsp), %xmm2
    movsd   144(%rsp), %xmm3
    subsd   24(%rsp), %xmm3       # SL-uL
    mulsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(%rsp), %xmm2       # ps
    movsd   %xmm2, 184(%rsp)

    pxor    %xmm1, %xmm1
    movsd   176(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .pick_L

    movsd   152(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .pick_R

    jmp     .write_FR

.pick_L:
    movq    $0, 192(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)
    jmp     .star_state

.pick_R:
    movq    $1, 192(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)
    jmp     .star_state

.star_state:
    movq    192(%rsp), %rax
    testq   %rax, %rax
    jnz     .star_useR

    movsd   16(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)     # rhoK
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)     # uK
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)     # vK
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)     # wK
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)     # pK
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)     # EK
    jmp     .star_compute

.star_useR:
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)

.star_compute:
    # d = S - qs
    movsd   200(%rsp), %xmm0      # S
    subsd   176(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)      # reuse 288 temporarily as d

    # S - uK
    movsd   200(%rsp), %xmm1
    subsd   216(%rsp), %xmm1      # S-uK

    # factor = rhoK*(S-uK)/d
    movsd   208(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   288(%rsp), %xmm2
    movsd   %xmm2, 256(%rsp)      # Us0 = factor

    # Us1 = factor*qs
    movsd   %xmm2, %xmm3
    mulsd   176(%rsp), %xmm3
    movsd   %xmm3, 264(%rsp)

    # Us2 = factor*vK
    movsd   %xmm2, %xmm4
    mulsd   224(%rsp), %xmm4
    movsd   %xmm4, 272(%rsp)

    # Us3 = factor*wK
    movsd   %xmm2, %xmm5
    mulsd   232(%rsp), %xmm5
    movsd   %xmm5, 280(%rsp)

    # Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d
    movsd   248(%rsp), %xmm6
    mulsd   %xmm1, %xmm6
    divsd   288(%rsp), %xmm6       # EK*(S-uK)/d

    movsd   184(%rsp), %xmm7
    mulsd   176(%rsp), %xmm7        # ps*qs
    movsd   240(%rsp), %xmm8
    mulsd   216(%rsp), %xmm8        # pK*uK
    subsd   %xmm8, %xmm7            # ps*qs - pK*uK
    divsd   288(%rsp), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 288(%rsp)        # Us4 (overwrite d slot, d no longer needed)

    # UK1 = rhoK*uK, UK2 = rhoK*vK, UK3 = rhoK*wK
    movsd   208(%rsp), %xmm0
    mulsd   216(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)        # UK1

    movsd   208(%rsp), %xmm1
    mulsd   224(%rsp), %xmm1
    movsd   %xmm1, 312(%rsp)        # UK2

    movsd   208(%rsp), %xmm2
    mulsd   232(%rsp), %xmm2
    movsd   %xmm2, 320(%rsp)        # UK3

    # F0 = UK1 + S*(Us0 - rhoK)
    movsd   256(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    mulsd   200(%rsp), %xmm0
    addsd   304(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)

    # FK1 = UK1*uK + pK ; F1 = FK1 + S*(Us1-UK1)
    movsd   304(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1
    addsd   240(%rsp), %xmm1        # FK1
    movsd   264(%rsp), %xmm2
    subsd   304(%rsp), %xmm2        # Us1-UK1
    mulsd   200(%rsp), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%r11)

    # FK2 = UK1*vK ; F2 = FK2 + S*(Us2-UK2)
    movsd   304(%rsp), %xmm3
    mulsd   224(%rsp), %xmm3        # FK2
    movsd   272(%rsp), %xmm4
    subsd   312(%rsp), %xmm4
    mulsd   200(%rsp), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 16(%r11)

    # FK3 = UK1*wK ; F3 = FK3 + S*(Us3-UK3)
    movsd   304(%rsp), %xmm5
    mulsd   232(%rsp), %xmm5        # FK3
    movsd   280(%rsp), %xmm6
    subsd   320(%rsp), %xmm6
    mulsd   200(%rsp), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 24(%r11)

    # FK4 = (EK+pK)*uK ; F4 = FK4 + S*(Us4-EK)
    movsd   248(%rsp), %xmm7
    addsd   240(%rsp), %xmm7
    mulsd   216(%rsp), %xmm7        # FK4
    movsd   288(%rsp), %xmm8
    subsd   248(%rsp), %xmm8        # Us4-EK
    mulsd   200(%rsp), %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, 32(%r11)

    jmp     .face_next

.do_hlle:
    movsd   144(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .write_FL

    movsd   152(%rsp), %xmm0
    comisd  %xmm0, %xmm1
    ja      .write_FR

    # F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd   152(%rsp), %xmm15     # SR
    movsd   144(%rsp), %xmm14     # SL
    movsd   %xmm15, %xmm13
    subsd   %xmm14, %xmm13         # SR-SL
    movsd   %xmm15, %xmm12
    mulsd   %xmm14, %xmm12         # SR*SL

    # comp0: FL0=rhoL*uL FR0=rhoR*uR UL0=rhoL UR0=rhoR
    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0        # FL0
    movsd   72(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1        # FR0
    movsd   %xmm15, %xmm2
    mulsd   %xmm0, %xmm2           # SR*FL0
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3           # SL*FR0
    subsd   %xmm3, %xmm2
    movsd   72(%rsp), %xmm4
    subsd   16(%rsp), %xmm4         # UR0-UL0
    mulsd   %xmm12, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm13, %xmm2
    movsd   %xmm2, 0(%r11)

    # comp1: UL1=rhoL*uL UR1=rhoR*uR FL1=UL1*uL+pL FR1=UR1*uR+pR
    movsd   16(%rsp), %xmm5
    mulsd   24(%rsp), %xmm5        # UL1
    movsd   %xmm5, %xmm0
    mulsd   24(%rsp), %xmm0
    addsd   48(%rsp), %xmm0        # FL1

    movsd   72(%rsp), %xmm6
    mulsd   80(%rsp), %xmm6        # UR1
    movsd   %xmm6, %xmm1
    mulsd   80(%rsp), %xmm1
    addsd   104(%rsp), %xmm1       # FR1

    movsd   %xmm15, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm6, %xmm4
    subsd   %xmm5, %xmm4
    mulsd   %xmm12, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm13, %xmm2
    movsd   %xmm2, 8(%r11)

    # comp2: UL2=rhoL*vL UR2=rhoR*vR FL2=UL1*vL FR2=UR1*vR
    movsd   16(%rsp), %xmm7
    mulsd   32(%rsp), %xmm7        # UL2
    movsd   %xmm5, %xmm0
    mulsd   32(%rsp), %xmm0        # FL2 = UL1*vL

    movsd   72(%rsp), %xmm8
    mulsd   88(%rsp), %xmm8        # UR2
    movsd   %xmm6, %xmm1
    mulsd   88(%rsp), %xmm1        # FR2

    movsd   %xmm15, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm8, %xmm4
    subsd   %xmm7, %xmm4
    mulsd   %xmm12, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm13, %xmm2
    movsd   %xmm2, 16(%r11)

    # comp3: UL3=rhoL*wL UR3=rhoR*wR FL3=UL1*wL FR3=UR1*wR
    movsd   16(%rsp), %xmm9
    mulsd   40(%rsp), %xmm9        # UL3
    movsd   %xmm5, %xmm0
    mulsd   40(%rsp), %xmm0        # FL3

    movsd   72(%rsp), %xmm10
    mulsd   96(%rsp), %xmm10       # UR3
    movsd   %xmm6, %xmm1
    mulsd   96(%rsp), %xmm1        # FR3

    movsd   %xmm15, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm10, %xmm4
    subsd   %xmm9, %xmm4
    mulsd   %xmm12, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm13, %xmm2
    movsd   %xmm2, 24(%r11)

    # comp4: UL4=EL UR4=ER FL4=(EL+pL)*uL FR4=(ER+pR)*uR
    movsd   160(%rsp), %xmm0
    addsd   48(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0         # FL4

    movsd   168(%rsp), %xmm1
    addsd   104(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1         # FR4

    movsd   %xmm15, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm14, %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   168(%rsp), %xmm4
    subsd   160(%rsp), %xmm4
    mulsd   %xmm12, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm13, %xmm2
    movsd   %xmm2, 32(%r11)

    jmp     .face_next

.write_FL:
    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)

    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)

    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)

    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    mulsd   40(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)

    movsd   160(%rsp), %xmm0
    addsd   48(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .face_next

.write_FR:
    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 0(%r11)

    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)

    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)

    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)

    movsd   168(%rsp), %xmm0
    addsd   104(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .face_next

.zero_flux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)

.face_next:
    incq    %r10
    jmp     .face_loop

.done:
    add     $384, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.half:
    .double 0.5

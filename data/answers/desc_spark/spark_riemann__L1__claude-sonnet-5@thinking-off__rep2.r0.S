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
    sub     $256, %rsp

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

    movsd   %xmm0, %xmm8
    subsd   24(%rsp), %xmm8       # qs-uL
    movsd   16(%rsp), %xmm9
    movsd   144(%rsp), %xmm10
    subsd   24(%rsp), %xmm10      # SL-uL
    mulsd   %xmm10, %xmm9
    mulsd   %xmm8, %xmm9
    addsd   48(%rsp), %xmm9       # ps
    movsd   %xmm9, 184(%rsp)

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

    movsd   16(%rsp), %xmm1   # rhoK
    movsd   24(%rsp), %xmm2   # uK
    movsd   32(%rsp), %xmm3   # vK
    movsd   40(%rsp), %xmm4   # wK
    movsd   48(%rsp), %xmm5   # pK
    movsd   160(%rsp), %xmm6  # EK
    jmp     .star_compute

.star_useR:
    movsd   72(%rsp), %xmm1
    movsd   80(%rsp), %xmm2
    movsd   88(%rsp), %xmm3
    movsd   96(%rsp), %xmm4
    movsd   104(%rsp), %xmm5
    movsd   168(%rsp), %xmm6

.star_compute:
    movsd   200(%rsp), %xmm7      # S
    movsd   %xmm7, %xmm8
    subsd   176(%rsp), %xmm8      # d = S - qs

    movsd   %xmm7, %xmm9
    subsd   %xmm2, %xmm9          # S-uK

    movsd   %xmm1, %xmm10
    mulsd   %xmm9, %xmm10
    divsd   %xmm8, %xmm10         # factor = rhoK*(S-uK)/d

    movsd   176(%rsp), %xmm11     # qs
    movsd   %xmm10, %xmm12
    mulsd   %xmm11, %xmm12        # Us1 = factor*qs
    movsd   %xmm10, %xmm13
    mulsd   %xmm3, %xmm13         # Us2 = factor*vK
    movsd   %xmm10, %xmm14
    mulsd   %xmm4, %xmm14         # Us3 = factor*wK

    movsd   %xmm6, %xmm0
    mulsd   %xmm9, %xmm0
    divsd   %xmm8, %xmm0          # EK*(S-uK)/d
    movsd   184(%rsp), %xmm15     # ps
    mulsd   %xmm11, %xmm15        # ps*qs
    movsd   %xmm5, %xmm1_scratch_unused_placeholder
    movsd   %xmm5, %xmm1b
    .ifdef NEVER
    .endif
    # compute pK*uK into a fresh reg without clobbering xmm1(rhoK) needed later? rhoK not needed further.
    mulsd   %xmm2, %xmm5           # pK*uK  (pK overwritten, fine, not needed later)
    subsd   %xmm5, %xmm15          # ps*qs - pK*uK
    divsd   %xmm8, %xmm15
    addsd   %xmm15, %xmm0          # Us4

    # Us0 = factor (xmm10)
    # UK0=rhoK(xmm1) UK1=rhoK*uK UK2=rhoK*vK UK3=rhoK*wK UK4=EK(xmm6 original, still intact)
    movsd   %xmm1, %xmm5b_placeholder
    movsd   %xmm1, %xmm1c
    mulsd   %xmm2, %xmm1c          # UK1 = rhoK*uK
    movsd   %xmm1, %xmm2c
    mulsd   %xmm3, %xmm2c          # UK2 = rhoK*vK
    movsd   %xmm1, %xmm3c
    mulsd   %xmm4, %xmm3c          # UK3 = rhoK*wK

    # FK components: FK0=rhoK*uK=UK1 ; FK1=rhoK*uK*uK+pK ; FK2=UK1*vK ; FK3=UK1*wK ; FK4=(EK+pKorig)*uK
    # need original pK (pK was overwritten above!) -> recompute pK fresh depending on side
    movq    192(%rsp), %rax
    testq   %rax, %rax
    jnz     .reload_pK_R
    movsd   48(%rsp), %xmm4c       # pK original
    jmp     .have_pK
.reload_pK_R:
    movsd   104(%rsp), %xmm4c
.have_pK:

    # F0 = FK0 + S*(Us0-UK0)
    movsd   %xmm10, %xmm0a
    subsd   %xmm1, %xmm0a          # Us0-UK0
    mulsd   %xmm7, %xmm0a          # S*(...)
    addsd   %xmm1c, %xmm0a         # FK0 + ...   (FK0 = UK1 = rhoK*uK)
    movsd   %xmm0a, 0(%r11)

    # F1 = FK1 + S*(Us1-UK1)
    movsd   %xmm1c, %xmm0b         # UK1
    movsd   %xmm0b, %xmm5c
    mulsd   %xmm2, %xmm5c          # rhoK*uK*uK
    addsd   %xmm4c, %xmm5c         # FK1
    movsd   %xmm12, %xmm6c
    subsd   %xmm1c, %xmm6c         # Us1-UK1
    mulsd   %xmm7, %xmm6c
    addsd   %xmm5c, %xmm6c
    movsd   %xmm6c, 8(%r11)

    # F2 = FK2 + S*(Us2-UK2)
    movsd   %xmm1c, %xmm5d
    mulsd   %xmm3, %xmm5d          # FK2 = UK1*vK
    movsd   %xmm13, %xmm6d
    subsd   %xmm2c, %xmm6d         # Us2-UK2
    mulsd   %xmm7, %xmm6d
    addsd   %xmm5d, %xmm6d
    movsd   %xmm6d, 16(%r11)

    # F3 = FK3 + S*(Us3-UK3)
    movsd   %xmm1c, %xmm5e
    mulsd   %xmm4, %xmm5e          # FK3 = UK1*wK
    movsd   %xmm14, %xmm6e
    subsd   %xmm3c, %xmm6e         # Us3-UK3
    mulsd   %xmm7, %xmm6e
    addsd   %xmm5e, %xmm6e
    movsd   %xmm6e, 24(%r11)

    # F4 = FK4 + S*(Us4-UK4)
    movsd   %xmm6, %xmm5f          # EK
    addsd   %xmm4c, %xmm5f         # EK+pK
    mulsd   %xmm2, %xmm5f          # FK4
    movsd   %xmm0, %xmm6f          # Us4
    subsd   %xmm6, %xmm6f          # Us4-UK4(EK)
    mulsd   %xmm7, %xmm6f
    addsd   %xmm5f, %xmm6f
    movsd   %xmm6f, 32(%r11)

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
    add     $256, %rsp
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

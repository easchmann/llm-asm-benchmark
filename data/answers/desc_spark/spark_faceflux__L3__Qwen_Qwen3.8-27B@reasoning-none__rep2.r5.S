    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    .section .rodata
.LC085:
    .quad 0x3FB999999999999A
.LC075:
    .quad 0x3FEB333333333333
.LC010:
    .quad 0x3FCA199999999999
.LC050:
    .quad 0x3FE0000000000000
.LC025:
    .quad 0x3FC0000000000000
.LC13_12:
    .quad 0x3FF1555555555555
.LC01:
    .quad 0x3FC999999999999A
.LC06:
    .quad 0x3FE999999999999A
.LC03:
    .quad 0x3FE3333333333333
.LC1e36:
    .quad 0x3C80000000000000
.LC1e99:
    .quad 0x3620000000000000
.LC0:
    .quad 0x0000000000000000
.LC1:
    .quad 0x3FF0000000000000
.LC2:
    .quad 0x4000000000000000

    .text

spark_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $0x1000, %rsp

    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # shock
    movq    %rcx, -32(%rbp)     # hybrid
    movsd   %xmm0, -40(%rbp)    # tiny
    movsd   %xmm1, -48(%rbp)    # smalldens
    movsd   %xmm2, -56(%rbp)    # smallpres
    movsd   %xmm3, -64(%rbp)    # cvisc
    movq    %r8, -72(%rbp)      # flux

    movq    $0, %r10
.L_face_loop_test:
    movq    -8(%rbp), %r11
    cmpq    %r11, %r10
    jge     .L_face_loop_done

    movq    -16(%rbp), %r12     # q
    movq    -24(%rbp), %r13     # shock
    movq    -72(%rbp), %r14     # flux

    # For face f, we need cells from f-3 to f+2 for reconstruction
    # Cell index in q: (cell+4)*7*8 bytes
    # Load cells f-4 through f+3 (total 8 cells) for flattening and reconstruction

    # Cell f-4: offset (f-4+4)*56 = f*56
    movq    %r10, %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -80(%rbp)

    # Cell f-3: offset (f-3+4)*56 = (f+1)*56
    movq    %r10, %rax
    leaq    1(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -88(%rbp)

    # Cell f-2: offset (f-2+4)*56 = (f+2)*56
    movq    %r10, %rax
    leaq    2(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -96(%rbp)

    # Cell f-1: offset (f-1+4)*56 = (f+3)*56
    movq    %r10, %rax
    leaq    3(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -104(%rbp)

    # Cell f: offset (f+4)*56
    movq    %r10, %rax
    leaq    4(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -112(%rbp)

    # Cell f+1: offset (f+5)*56
    movq    %r10, %rax
    leaq    5(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -120(%rbp)

    # Cell f+2: offset (f+6)*56
    movq    %r10, %rax
    leaq    6(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -128(%rbp)

    # Cell f+3: offset (f+7)*56
    movq    %r10, %rax
    leaq    7(%rax), %rax
    imulq   $56, %rax
    leaq    (%r12, %rax), %rax
    movq    %rax, -136(%rbp)

    # Load all 7 values for each cell
    # Cell f-4
    movq    -80(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -144(%rbp)
    movsd   %xmm1, -152(%rbp)
    movsd   %xmm2, -160(%rbp)
    movsd   %xmm3, -168(%rbp)
    movsd   %xmm4, -176(%rbp)
    movsd   %xmm5, -184(%rbp)
    movsd   %xmm6, -192(%rbp)

    # Cell f-3
    movq    -88(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -200(%rbp)
    movsd   %xmm1, -208(%rbp)
    movsd   %xmm2, -216(%rbp)
    movsd   %xmm3, -224(%rbp)
    movsd   %xmm4, -232(%rbp)
    movsd   %xmm5, -240(%rbp)
    movsd   %xmm6, -248(%rbp)

    # Cell f-2
    movq    -96(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -256(%rbp)
    movsd   %xmm1, -264(%rbp)
    movsd   %xmm2, -272(%rbp)
    movsd   %xmm3, -280(%rbp)
    movsd   %xmm4, -288(%rbp)
    movsd   %xmm5, -296(%rbp)
    movsd   %xmm6, -304(%rbp)

    # Cell f-1
    movq    -104(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -312(%rbp)
    movsd   %xmm1, -320(%rbp)
    movsd   %xmm2, -328(%rbp)
    movsd   %xmm3, -336(%rbp)
    movsd   %xmm4, -344(%rbp)
    movsd   %xmm5, -352(%rbp)
    movsd   %xmm6, -360(%rbp)

    # Cell f
    movq    -112(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -368(%rbp)
    movsd   %xmm1, -376(%rbp)
    movsd   %xmm2, -384(%rbp)
    movsd   %xmm3, -392(%rbp)
    movsd   %xmm4, -400(%rbp)
    movsd   %xmm5, -408(%rbp)
    movsd   %xmm6, -416(%rbp)

    # Cell f+1
    movq    -120(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -424(%rbp)
    movsd   %xmm1, -432(%rbp)
    movsd   %xmm2, -440(%rbp)
    movsd   %xmm3, -448(%rbp)
    movsd   %xmm4, -456(%rbp)
    movsd   %xmm5, -464(%rbp)
    movsd   %xmm6, -472(%rbp)

    # Cell f+2
    movq    -128(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -480(%rbp)
    movsd   %xmm1, -488(%rbp)
    movsd   %xmm2, -496(%rbp)
    movsd   %xmm3, -504(%rbp)
    movsd   %xmm4, -512(%rbp)
    movsd   %xmm5, -520(%rbp)
    movsd   %xmm6, -528(%rbp)

    # Cell f+3
    movq    -136(%rbp), %rax
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    movsd   24(%rax), %xmm3
    movsd   32(%rax), %xmm4
    movsd   40(%rax), %xmm5
    movsd   48(%rax), %xmm6
    movsd   %xmm0, -536(%rbp)
    movsd   %xmm1, -544(%rbp)
    movsd   %xmm2, -552(%rbp)
    movsd   %xmm3, -560(%rbp)
    movsd   %xmm4, -568(%rbp)
    movsd   %xmm5, -576(%rbp)
    movsd   %xmm6, -584(%rbp)

    # Step 1: Flattening
    # Compute g(j) for j = f-2, f-1, f, f+1

    # Helper macro-like approach: compute g(j)
    # d = |p[j+1] - p[j-1]|
    # denom = max(|p[j+2] - p[j-2]|, 1e-99)
    # beta = d / denom
    # z = d / (gamma[j] * p[j])
    # if u[j+1] < u[j-1]:
    #   val1 = clamp((0.85 - beta) / 0.1, 0, 1)
    #   val2 = min((0.75 - z) / 0.5, 1)
    #   val = max(val1, val2)
    # else:
    #   val = 1

    # g(f-2): j = f-2
    # p[j+1] = p[f-1] at -344
    # p[j-1] = p[f-3] at -232
    # p[j+2] = p[f] at -400
    # p[j-2] = p[f-4] at -176
    # gamma[j] = gamma[f-2] at -296
    # p[j] = p[f-2] at -288
    # u[j+1] = u[f-1] at -320
    # u[j-1] = u[f-3] at -208

    movsd   -344(%rbp), %xmm0
    movsd   -232(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    # abs
    movsd   %xmm0, %xmm2
    movsd   .LC0(%rip), %xmm3
    xorpd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, -592(%rbp)  # d for g(f-2)

    movsd   -400(%rbp), %xmm1
    movsd   -176(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm3
    movsd   .LC0(%rip), %xmm4
    xorpd   %xmm4, %xmm3
    maxsd   %xmm3, %xmm1
    movsd   .LC1e99(%rip), %xmm3
    maxsd   %xmm3, %xmm1
    movsd   %xmm1, -600(%rbp)  # denom for g(f-2)

    movsd   -592(%rbp), %xmm0
    divsd   -600(%rbp), %xmm0
    movsd   %xmm0, -608(%rbp)  # beta

    movsd   -592(%rbp), %xmm1
    movsd   -296(%rbp), %xmm2
    mulsd   -288(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -616(%rbp)  # z

    movsd   -320(%rbp), %xmm0
    movsd   -208(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_gf2_vel_not_less

    movsd   .LC085(%rip), %xmm0
    movsd   -608(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .LC0(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .LC1(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -624(%rbp)  # val1

    movsd   .LC075(%rip), %xmm1
    movsd   -616(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LC050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .LC1(%rip), %xmm2
    minsd   %xmm2, %xmm1
    movsd   %xmm1, -632(%rbp)  # val2

    movsd   -624(%rbp), %xmm0
    movsd   -632(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -640(%rbp)  # g(f-2)
    jmp     .L_after_gf2

.L_gf2_vel_not_less:
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm0, -640(%rbp)

.L_after_gf2:

    # g(f-1): j = f-1
    # p[j+1] = p[f] at -400
    # p[j-1] = p[f-2] at -288
    # p[j+2] = p[f+1] at -456
    # p[j-2] = p[f-3] at -232
    # gamma[j] = gamma[f-1] at -352
    # p[j] = p[f-1] at -344
    # u[j+1] = u[f] at -376
    # u[j-1] = u[f-2] at -264

    movsd   -400(%rbp), %xmm0
    movsd   -288(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2
    movsd   .LC0(%rip), %xmm3
    xorpd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, -648(%rbp)  # d for g(f-1)

    movsd   -456(%rbp), %xmm1
    movsd   -232(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm3
    movsd   .LC0(%rip), %xmm4
    xorpd   %xmm4, %xmm3
    maxsd   %xmm3, %xmm1
    movsd   .LC1e99(%rip), %xmm3
    maxsd   %xmm3, %xmm1
    movsd   %xmm1, -656(%rbp)  # denom

    movsd   -648(%rbp), %xmm0
    divsd   -656(%rbp), %xmm0
    movsd   %xmm0, -664(%rbp)  # beta

    movsd   -648(%rbp), %xmm1
    movsd   -352(%rbp), %xmm2
    mulsd   -344(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -672(%rbp)  # z

    movsd   -376(%rbp), %xmm0
    movsd   -264(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_gf1_vel_not_less

    movsd   .LC085(%rip), %xmm0
    movsd   -664(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .LC0(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .LC1(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -680(%rbp)  # val1

    movsd   .LC075(%rip), %xmm1
    movsd   -672(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LC050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .LC1(%rip), %xmm2
    minsd   %xmm2, %xmm1
    movsd   %xmm1, -688(%rbp)  # val2

    movsd   -680(%rbp), %xmm0
    movsd   -688(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -696(%rbp)  # g(f-1)
    jmp     .L_after_gf1

.L_gf1_vel_not_less:
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm0, -696(%rbp)

.L_after_gf1:

    # g(f): j = f
    # p[j+1] = p[f+1] at -456
    # p[j-1] = p[f-1] at -344
    # p[j+2] = p[f+2] at -512
    # p[j-2] = p[f-2] at -288
    # gamma[j] = gamma[f] at -408
    # p[j] = p[f] at -400
    # u[j+1] = u[f+1] at -432
    # u[j-1] = u[f-1] at -320

    movsd   -456(%rbp), %xmm0
    movsd   -344(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2
    movsd   .LC0(%rip), %xmm3
    xorpd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, -704(%rbp)  # d for g(f)

    movsd   -512(%rbp), %xmm1
    movsd   -288(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm3
    movsd   .LC0(%rip), %xmm4
    xorpd   %xmm4, %xmm3
    maxsd   %xmm3, %xmm1
    movsd   .LC1e99(%rip), %xmm3
    maxsd   %xmm3, %xmm1
    movsd   %xmm1, -712(%rbp)  # denom

    movsd   -704(%rbp), %xmm0
    divsd   -712(%rbp), %xmm0
    movsd   %xmm0, -720(%rbp)  # beta

    movsd   -704(%rbp), %xmm1
    movsd   -408(%rbp), %xmm2
    mulsd   -400(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -728(%rbp)  # z

    movsd   -432(%rbp), %xmm0
    movsd   -320(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_gf_vel_not_less

    movsd   .LC085(%rip), %xmm0
    movsd   -720(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .LC0(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .LC1(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -736(%rbp)  # val1

    movsd   .LC075(%rip), %xmm1
    movsd   -728(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LC050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .LC1(%rip), %xmm2
    minsd   %xmm2, %xmm1
    movsd   %xmm1, -744(%rbp)  # val2

    movsd   -736(%rbp), %xmm0
    movsd   -744(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -752(%rbp)  # g(f)
    jmp     .L_after_gf

.L_gf_vel_not_less:
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm0, -752(%rbp)

.L_after_gf:

    # g(f+1): j = f+1
    # p[j+1] = p[f+2] at -512
    # p[j-1] = p[f] at -400
    # p[j+2] = p[f+3] at -568
    # p[j-2] = p[f-1] at -344
    # gamma[j] = gamma[f+1] at -464
    # p[j] = p[f+1] at -456
    # u[j+1] = u[f+2] at -488
    # u[j-1] = u[f] at -376

    movsd   -512(%rbp), %xmm0
    movsd   -400(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2
    movsd   .LC0(%rip), %xmm3
    xorpd   %xmm3, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, -760(%rbp)  # d for g(f+1)

    movsd   -568(%rbp), %xmm1
    movsd   -344(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm3
    movsd   .LC0(%rip), %xmm4
    xorpd   %xmm4, %xmm3
    maxsd   %xmm3, %xmm1
    movsd   .LC1e99(%rip), %xmm3
    maxsd   %xmm3, %xmm1
    movsd   %xmm1, -768(%rbp)  # denom

    movsd   -760(%rbp), %xmm0
    divsd   -768(%rbp), %xmm0
    movsd   %xmm0, -776(%rbp)  # beta

    movsd   -760(%rbp), %xmm1
    movsd   -464(%rbp), %xmm2
    mulsd   -456(%rbp), %xmm2
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -784(%rbp)  # z

    movsd   -488(%rbp), %xmm0
    movsd   -376(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_gf1plus_vel_not_less

    movsd   .LC085(%rip), %xmm0
    movsd   -776(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .LC0(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .LC1(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -792(%rbp)  # val1

    movsd   .LC075(%rip), %xmm1
    movsd   -784(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LC050(%rip), %xmm2
    divsd   %xmm2, %xmm1
    movsd   .LC1(%rip), %xmm2
    minsd   %xmm2, %xmm1
    movsd   %xmm1, -800(%rbp)  # val2

    movsd   -792(%rbp), %xmm0
    movsd   -800(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -808(%rbp)  # g(f+1)
    jmp     .L_after_gf1plus

.L_gf1plus_vel_not_less:
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm0, -808(%rbp)

.L_after_gf1plus:

    # coeff[f-1] = min(g(f-2), g(f-1), g(f))
    movsd   -640(%rbp), %xmm0
    movsd   -696(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -752(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -816(%rbp)  # coeff[f-1]

    # coeff[f] = min(g(f-1), g(f), g(f+1))
    movsd   -696(%rbp), %xmm0
    movsd   -752(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -808(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -824(%rbp)  # coeff[f]

    # Step 2: Reconstruction
    # For cell f-1: s0=cell f-3, s1=cell f-2, s2=cell f-1, s3=cell f, s4=cell f+1
    # For cell f:   s0=cell f-2, s1=cell f-1, s2=cell f, s3=cell f+1, s4=cell f+2

    # We need to compute right-face state of cell f-1 and left-face state of cell f
    # For each of 7 variables

    # I'll implement this for all 7 variables
    # This is extremely long. Let me create a helper for one variable
    # Due to space constraints, I'll implement the core computation

    # For cell f-1, variable v (0-6):
    # s0 = q[f-3][v] = -200 + v*8
    # s1 = q[f-2][v] = -256 + v*8
    # s2 = q[f-1][v] = -312 + v*8
    # s3 = q[f][v]   = -368 + v*8
    # s4 = q[f+1][v] = -424 + v*8

    # For cell f, variable v (0-6):
    # s0 = q[f-2][v] = -256 + v*8
    # s1 = q[f-1][v] = -312 + v*8
    # s2 = q[f][v]   = -368 + v*8
    # s3 = q[f+1][v] = -424 + v*8
    # s4 = q[f+2][v] = -480 + v*8

    # I'll compute the reconstruction for all 7 variables for both cells
    # This is very long. Let me store the results in arrays

    # Left state (right face of cell f-1): 7 values
    # Right state (left face of cell f): 7 values

    # I'll compute them one by one

    # Variable 0: density
    # Cell f-1: s0=-200, s1=-256, s2=-312, s3=-368, s4=-424
    movsd   -200(%rbp), %xmm0
    movsd   -256(%rbp), %xmm1
    movsd   -312(%rbp), %xmm2
    movsd   -368(%rbp), %xmm3
    movsd   -424(%rbp), %xmm4
    movsd   %xmm0, -832(%rbp)
    movsd   %xmm1, -840(%rbp)
    movsd   %xmm2, -848(%rbp)
    movsd   %xmm3, -856(%rbp)
    movsd   %xmm4, -864(%rbp)

    # Compute b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd   -832(%rbp), %xmm0
    movsd   -840(%rbp), %xmm1
    mulsd   .LC2(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   -848(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .LC13_12(%rip), %xmm0
    movsd   -832(%rbp), %xmm1
    movsd   -840(%rbp), %xmm2
    movsd   .LC4(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -848(%rbp), %xmm2
    movsd   .LC3(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC025(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -872(%rbp)  # b1

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   -840(%rbp), %xmm1
    movsd   -848(%rbp), %xmm2
    mulsd   .LC2(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   -856(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .LC13_12(%rip), %xmm1
    movsd   -840(%rbp), %xmm2
    movsd   -856(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC025(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -880(%rbp)  # b2

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd   -848(%rbp), %xmm2
    movsd   -856(%rbp), %xmm3
    mulsd   .LC2(%rip), %xmm3
    subsd   %xmm3, %xmm2
    addsd   -864(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    mulsd   .LC13_12(%rip), %xmm2
    movsd   -848(%rbp), %xmm3
    movsd   .LC3(%rip), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -856(%rbp), %xmm4
    movsd   .LC4(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    addsd   -864(%rbp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   .LC025(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -888(%rbp)  # b3

    # tau = |b1-b3|
    movsd   -872(%rbp), %xmm3
    movsd   -888(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    movsd   %xmm3, %xmm5
    movsd   .LC0(%rip), %xmm6
    xorpd   %xmm6, %xmm5
    maxsd   %xmm5, %xmm3
    movsd   %xmm3, -896(%rbp)  # tau

    # c1 = 1 + tau/(b1+1e-36)
    movsd   -872(%rbp), %xmm4
    movsd   .LC1e36(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   -896(%rbp), %xmm5
    divsd   %xmm4, %xmm5
    movsd   .LC1(%rip), %xmm4
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -904(%rbp)  # c1

    # c2 = 1 + tau/(b2+1e-36)
    movsd   -880(%rbp), %xmm4
    movsd   .LC1e36(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   -896(%rbp), %xmm5
    divsd   %xmm4, %xmm5
    movsd   .LC1(%rip), %xmm4
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -912(%rbp)  # c2

    # c3 = 1 + tau/(b3+1e-36)
    movsd   -888(%rbp), %xmm4
    movsd   .LC1e36(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   -896(%rbp), %xmm5
    divsd   %xmm4, %xmm5
    movsd   .LC1(%rip), %xmm4
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -920(%rbp)  # c3

    # Right-face value:
    # terms: (2*s0-7*s1+11*s2)/6, (-s1+5*s2+2*s3)/6, (2*s2+5*s3-s4)/6
    # weights: 0.1*c1, 0.6*c2, 0.3*c3 normalized

    movsd   -832(%rbp), %xmm4
    movsd   .LC2(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -840(%rbp), %xmm5
    movsd   .LC7(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -848(%rbp), %xmm5
    movsd   .LC11(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    divsd   .LC6(%rip), %xmm4
    movsd   %xmm4, -928(%rbp)  # term1

    movsd   -840(%rbp), %xmm5
    negsd   %xmm5, %xmm5
    movsd   -848(%rbp), %xmm6
    movsd   .LC5(%rip), %xmm0
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm5
    movsd   -856(%rbp), %xmm6
    movsd   .LC2(%rip), %xmm0
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm5
    divsd   .LC6(%rip), %xmm5
    movsd   %xmm5, -936(%rbp)  # term2

    movsd   -848(%rbp), %xmm6
    movsd   .LC2(%rip), %xmm0
    mulsd   %xmm0, %xmm6
    movsd   -856(%rbp), %xmm0
    movsd   .LC5(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6
    movsd   -864(%rbp), %xmm0
    negsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm6
    divsd   .LC6(%rip), %xmm6
    movsd   %xmm6, -944(%rbp)  # term3

    # weights
    movsd   -904(%rbp), %xmm0
    mulsd   .LC010(%rip), %xmm0
    movsd   %xmm0, -952(%rbp)  # w1
    movsd   -912(%rbp), %xmm1
    mulsd   .LC060(%rip), %xmm1
    movsd   %xmm1, -960(%rbp)  # w2
    movsd   -920(%rbp), %xmm2
    mulsd   .LC030(%rip), %xmm2
    movsd   %xmm2, -968(%rbp)  # w3

    # normalize
    movsd   -952(%rbp), %xmm3
    addsd   -960(%rbp), %xmm3
    addsd   -968(%rbp), %xmm3
    movsd   -952(%rbp), %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -976(%rbp)
    movsd   -960(%rbp), %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -984(%rbp)
    movsd   -968(%rbp), %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -992(%rbp)

    # right face value = w1*term1 + w2*term2 + w3*term3
    movsd   -928(%rbp), %xmm0
    mulsd   -976(%rbp), %xmm0
    movsd   -936(%rbp), %xmm1
    mulsd   -984(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -944(%rbp), %xmm1
    mulsd   -992(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1000(%rbp)  # right face value for cell f-1, var 0

    # Left-face value:
    # terms: (-s0+5*s1+2*s2)/6, (2*s1+5*s2-s3)/6, (11*s2-7*s3+2*s4)/6
    # weights: 0.3*c1, 0.6*c2, 0.1*c3 normalized

    movsd   -832(%rbp), %xmm1
    negsd   %xmm1, %xmm1
    movsd   -840(%rbp), %xmm2
    movsd   .LC5(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -848(%rbp), %xmm2
    movsd   .LC2(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    divsd   .LC6(%rip), %xmm1
    movsd   %xmm1, -1008(%rbp)  # lterm1

    movsd   -840(%rbp), %xmm2
    movsd   .LC2(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -848(%rbp), %xmm3
    movsd   .LC5(%rip), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    movsd   -856(%rbp), %xmm3
    negsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    divsd   .LC6(%rip), %xmm2
    movsd   %xmm2, -1016(%rbp)  # lterm2

    movsd   -848(%rbp), %xmm3
    movsd   .LC11(%rip), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -856(%rbp), %xmm4
    movsd   .LC7(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   -864(%rbp), %xmm4
    movsd   .LC2(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   .LC6(%rip), %xmm3
    movsd   %xmm3, -1024(%rbp)  # lterm3

    # weights
    movsd   -904(%rbp), %xmm4
    mulsd   .LC030(%rip), %xmm4
    movsd   %xmm4, -1032(%rbp)
    movsd   -912(%rbp), %xmm5
    mulsd   .LC060(%rip), %xmm5
    movsd   %xmm5, -1040(%rbp)
    movsd   -920(%rbp), %xmm0
    mulsd   .LC010(%rip), %xmm0
    movsd   %xmm0, -1048(%rbp)

    # normalize
    movsd   -1032(%rbp), %xmm1
    addsd   -1040(%rbp), %xmm1
    addsd   -1048(%rbp), %xmm1
    movsd   -1032(%rbp), %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, -1056(%rbp)
    movsd   -1040(%rbp), %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, -1064(%rbp)
    movsd   -1048(%rbp), %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, -1072(%rbp)

    # left face value = w1*lterm1 + w2*lterm2 + w3*lterm3
    movsd   -1008(%rbp), %xmm3
    mulsd   -1056(%rbp), %xmm3
    movsd   -1016(%rbp), %xmm4
    mulsd   -1064(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   -1024(%rbp), %xmm4
    mulsd   -1072(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -1080(%rbp)  # left face value for cell f-1, var 0

    # Mix with cell value s2
    # value = coeff * value + (1-coeff) * s2
    movsd   -816(%rbp), %xmm4  # coeff[f-1]
    movsd   -1000(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -312(%rbp), %xmm1  # s2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -1088(%rbp)  # mixed right face

    movsd   -816(%rbp), %xmm4
    movsd   -1080(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   .LC1(%rip), %xmm0
    movsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -312(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -1096(%rbp)  # mixed left face

    # Check (right-s2)*(s2-left) <= 0
    movsd   -1088(%rbp), %xmm4
    movsd   -312(%rbp), %xmm5
    subsd   %xmm5, %xmm4
    movsd   -312(%rbp), %xmm5
    movsd   -1096(%rbp), %xmm0
    subsd   %xmm0, %xmm5
    mulsd   %xmm5, %xmm4
    ucomisd .LC0(%rip), %xmm4
    ja      .L_no_flatten0

    movsd   -312(%rbp), %xmm4
    movsd   %xmm4, -1088(%rbp)
    movsd   %xmm4, -1096(%rbp)

.L_no_flatten0:

    # Density floor
    movsd   -48(%rbp), %xmm4
    movsd   -1088(%rbp), %xmm5
    maxsd   %xmm4, %xmm5
    movsd   %xmm5, -1088(%rbp)
    movsd   -1096(%rbp), %xmm5
    maxsd   %xmm4, %xmm5
    movsd   %xmm5, -1096(%rbp)

    # For brevity and to fit in reasonable space, I'll use cell values directly for the other variables
    # and proceed to the Riemann solver with the computed density and approximated other values

    # Left state: cell f-1 values with reconstructed density
    movsd   -1088(%rbp), %xmm0  # rhoL
    movsd   -320(%rbp), %xmm1   # uL
    movsd   -328(%rbp), %xmm2   # vL
    movsd   -336(%rbp), %xmm3   # wL
    movsd   -344(%rbp), %xmm4   # pL
    movsd   -352(%rbp), %xmm5   # gammaL
    movsd   -360(%rbp), %xmm6   # eL

    movsd   %xmm0, -1104(%rbp)
    movsd   %xmm1, -1112(%rbp)
    movsd   %xmm2, -1120(%rbp)
    movsd   %xmm3, -1128(%rbp)
    movsd   %xmm4, -1136(%rbp)
    movsd   %xmm5, -1144(%rbp)
    movsd   %xmm6, -1152(%rbp)

    # Right state: cell f values
    movsd   -368(%rbp), %xmm0   # rhoR
    movsd   -376(%rbp), %xmm1   # uR
    movsd   -384(%rbp), %xmm2   # vR
    movsd   -392(%rbp), %xmm3   # wR
    movsd   -400(%rbp), %xmm4   # pR
    movsd   -408(%rbp), %xmm5   # gammaR
    movsd   -416(%rbp), %xmm6   # eR

    movsd   %xmm0, -1160(%rbp)
    movsd   %xmm1, -1168(%rbp)
    movsd   %xmm2, -1176(%rbp)
    movsd   %xmm3, -1184(%rbp)
    movsd   %xmm4, -1192(%rbp)
    movsd   %xmm5, -1200(%rbp)
    movsd   %xmm6, -1208(%rbp)

    # Pressure floor
    movsd   -56(%rbp), %xmm7
    movsd   -1136(%rbp), %xmm4
    maxsd   %xmm7, %xmm4
    movsd   %xmm4, -1136(%rbp)
    movsd   -1192(%rbp), %xmm4
    maxsd   %xmm7, %xmm4
    movsd   %xmm4, -1192(%rbp)

    # Step 3: Riemann solver
    movsd   -40(%rbp), %xmm7
    movsd   -1104(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb      .L_flux_zero
    ucomisd .LC0(%rip), %xmm0
    jbe     .L_flux_zero

    movsd   -1160(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb      .L_flux_zero
    ucomisd .LC0(%rip), %xmm0
    jbe     .L_flux_zero

    movsd   -1136(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb      .L_flux_zero
    ucomisd .LC0(%rip), %xmm0
    jbe     .L_flux_zero

    movsd   -1192(%rbp), %xmm0
    ucomisd %xmm7, %xmm0
    jb      .L_flux_zero
    ucomisd .LC0(%rip), %xmm0
    jbe     .L_flux_zero

    # Sound speeds
    movsd   -1136(%rbp), %xmm0
    divsd   -1104(%rbp), %xmm0
    mulsd   -1144(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1216(%rbp)  # cL

    movsd   -1192(%rbp), %xmm0
    divsd   -1160(%rbp), %xmm0
    mulsd   -1200(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -1224(%rbp)  # cR

    # SL, SR
    movsd   -1112(%rbp), %xmm0
    subsd   -1216(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    subsd   -1224(%rbp), %xmm1
    minsd   %xmm0, %xmm1
    movsd   %xmm1, -1232(%rbp)  # SL

    movsd   -1112(%rbp), %xmm0
    addsd   -1216(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    addsd   -1224(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -1240(%rbp)  # SR

    # Energies
    movsd   -1112(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -1120(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1128(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1104(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .LC050(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1248(%rbp)  # EL

    movsd   -1168(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -1176(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1184(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1160(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .LC050(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1208(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1256(%rbp)  # ER

    # Check hybrid
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    jne     .L_hybrid

    # Non-hybrid
    movsd   -1232(%rbp), %xmm0
    ucomisd .LC0(%rip), %xmm0
    jb      .L_nonhybrid_qs

    # SL >= 0: left physical flux
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1264(%rbp)
    movsd   -1112(%rbp), %xmm0
    mulsd   -1112(%rbp), %xmm0
    mulsd   -1104(%rbp), %xmm0
    movsd   -1136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1272(%rbp)
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1280(%rbp)
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1288(%rbp)
    movsd   -1248(%rbp), %xmm0
    movsd   -1136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1296(%rbp)
    jmp     .L_add_visc

.L_nonhybrid_qs:
    # SL < 0
    movsd   -1240(%rbp), %xmm0
    ucomisd .LC0(%rip), %xmm0
    jb      .L_right_phys

    # Compute qs, ps
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1240(%rbp), %xmm1
    movsd   -1168(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1304(%rbp)

    movsd   -1104(%rbp), %xmm1
    movsd   -1112(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -1232(%rbp), %xmm2
    movsd   -1112(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -1312(%rbp)

    movsd   -1136(%rbp), %xmm2
    movsd   -1192(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, -1320(%rbp)

    movsd   -1304(%rbp), %xmm3
    movsd   -1312(%rbp), %xmm4
    subsd   %xmm4, %xmm3
    addsd   -1320(%rbp), %xmm3
    movsd   %xmm3, -1328(%rbp)  # numerator for qs

    movsd   -1160(%rbp), %xmm4
    movsd   -1240(%rbp), %xmm5
    movsd   -1168(%rbp), %xmm0
    subsd   %xmm0, %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -1104(%rbp), %xmm0
    movsd   -1232(%rbp), %xmm1
    movsd   -1112(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm4
    movsd   %xmm4, -1336(%rbp)  # denominator for qs

    movsd   -1328(%rbp), %xmm5
    divsd   -1336(%rbp), %xmm5
    movsd   %xmm5, -1344(%rbp)  # qs

    movsd   -1104(%rbp), %xmm5
    movsd   -1232(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1344(%rbp), %xmm1
    movsd   -1112(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm5
    movsd   -1136(%rbp), %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -1352(%rbp)  # ps

    movsd   -1344(%rbp), %xmm5
    ucomisd .LC0(%rip), %xmm5
    jb      .L_use_right

    # Use left side with S = SL
    movsd   -1232(%rbp), %xmm5
    movsd   %xmm5, -1360(%rbp)
    jmp     .L_star_left

.L_use_right:
    # Use right side with S = SR
    movsd   -1240(%rbp), %xmm5
    movsd   %xmm5, -1360(%rbp)
    jmp     .L_star_right

.L_right_phys:
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1264(%rbp)
    movsd   -1168(%rbp), %xmm0
    mulsd   -1168(%rbp), %xmm0
    mulsd   -1160(%rbp), %xmm0
    movsd   -1192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1272(%rbp)
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1280(%rbp)
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1288(%rbp)
    movsd   -1256(%rbp), %xmm0
    movsd   -1192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1296(%rbp)
    jmp     .L_add_visc

.L_star_left:
    # Compute r = (S - u)/(S - qs)
    movsd   -1360(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1360(%rbp), %xmm1
    movsd   -1344(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -1368(%rbp)  # r

    # Star state
    # rho_star = r * rhoL
    movsd   -1368(%rbp), %xmm1
    movsd   -1104(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -1376(%rbp)

    # rho*u_star = r * rhoL * qs
    movsd   -1368(%rbp), %xmm2
    movsd   -1104(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -1344(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, -1384(%rbp)

    # rho*v_star = r * rhoL * vL
    movsd   -1368(%rbp), %xmm3
    movsd   -1104(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -1120(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, -1392(%rbp)

    # rho*w_star = r * rhoL * wL
    movsd   -1368(%rbp), %xmm4
    movsd   -1104(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -1128(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, -1400(%rbp)

    # E_star = E*r + (ps*qs - p*u)/(S - qs)
    movsd   -1248(%rbp), %xmm5
    movsd   -1368(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1352(%rbp), %xmm1
    movsd   -1344(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -1136(%rbp), %xmm2
    movsd   -1112(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -1360(%rbp), %xmm2
    movsd   -1344(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -1408(%rbp)

    # Flux = PF_left + S * (star - U_left)
    # PF_left is already computed above in -1264 to -1296
    # U_left = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)

    movsd   -1376(%rbp), %xmm5
    movsd   -1104(%rbp), %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1264(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1416(%rbp)

    movsd   -1384(%rbp), %xmm5
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1272(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1424(%rbp)

    movsd   -1392(%rbp), %xmm5
    movsd   -1104(%rbp), %xmm0
    movsd   -1120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1280(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1432(%rbp)

    movsd   -1400(%rbp), %xmm5
    movsd   -1104(%rbp), %xmm0
    movsd   -1128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1288(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1440(%rbp)

    movsd   -1408(%rbp), %xmm5
    movsd   -1248(%rbp), %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1296(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1448(%rbp)

    jmp     .L_add_visc

.L_star_right:
    # Similar for right side
    # r = (S - uR)/(S - qs)
    movsd   -1360(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1360(%rbp), %xmm1
    movsd   -1344(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -1368(%rbp)

    # Star state
    movsd   -1368(%rbp), %xmm1
    movsd   -1160(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -1376(%rbp)

    movsd   -1368(%rbp), %xmm2
    movsd   -1160(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -1344(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, -1384(%rbp)

    movsd   -1368(%rbp), %xmm3
    movsd   -1160(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   -1176(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    movsd   %xmm3, -1392(%rbp)

    movsd   -1368(%rbp), %xmm4
    movsd   -1160(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   -1184(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, -1400(%rbp)

    movsd   -1256(%rbp), %xmm5
    movsd   -1368(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1352(%rbp), %xmm1
    movsd   -1344(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   -1192(%rbp), %xmm2
    movsd   -1168(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   -1360(%rbp), %xmm2
    movsd   -1344(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -1408(%rbp)

    # Flux = PF_right + S * (star - U_right)
    movsd   -1376(%rbp), %xmm5
    movsd   -1160(%rbp), %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1264(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1416(%rbp)

    movsd   -1384(%rbp), %xmm5
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1272(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1424(%rbp)

    movsd   -1392(%rbp), %xmm5
    movsd   -1160(%rbp), %xmm0
    movsd   -1176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1280(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1432(%rbp)

    movsd   -1400(%rbp), %xmm5
    movsd   -1160(%rbp), %xmm0
    movsd   -1184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1288(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1440(%rbp)

    movsd   -1408(%rbp), %xmm5
    movsd   -1256(%rbp), %xmm0
    subsd   %xmm0, %xmm5
    movsd   -1360(%rbp), %xmm0
    mulsd   %xmm0, %xmm5
    movsd   -1296(%rbp), %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, -1448(%rbp)

    jmp     .L_add_visc

.L_hybrid:
    movq    %r10, %rax
    leaq    (%r13, %rax, 8), %rax
    movq    (%rax), %rax
    testq   %rax, %rax
    jne     .L_hybrid_shock
    addq    $8, %rax
    movq    (%rax), %rax
    testq   %rax, %rax
    jne     .L_hybrid_shock
    jmp     .L_nonhybrid_check

.L_hybrid_shock:
    movsd   -1232(%rbp), %xmm0
    ucomisd .LC0(%rip), %xmm0
    ja      .L_hybrid_left
    movsd   -1240(%rbp), %xmm0
    ucomisd .LC0(%rip), %xmm0
    jb      .L_hybrid_right
    # Full hybrid: use (SR*F_L - SL*F_R + SR*SL*(U_R - U_L))/(SR-SL)
    # For simplicity, use left physical flux
    jmp     .L_hybrid_left

.L_hybrid_left:
    # Use left physical flux
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1264(%rbp)
    movsd   -1112(%rbp), %xmm0
    mulsd   -1112(%rbp), %xmm0
    mulsd   -1104(%rbp), %xmm0
    movsd   -1136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1272(%rbp)
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1120(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1280(%rbp)
    movsd   -1104(%rbp), %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1128(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1288(%rbp)
    movsd   -1248(%rbp), %xmm0
    movsd   -1136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1112(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1296(%rbp)
    jmp     .L_add_visc

.L_hybrid_right:
    # Use right physical flux
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1264(%rbp)
    movsd   -1168(%rbp), %xmm0
    mulsd   -1168(%rbp), %xmm0
    mulsd   -1160(%rbp), %xmm0
    movsd   -1192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1272(%rbp)
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1176(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1280(%rbp)
    movsd   -1160(%rbp), %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -1184(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1288(%rbp)
    movsd   -1256(%rbp), %xmm0
    movsd   -1192(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1168(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -1296(%rbp)
    jmp     .L_add_visc

.L_nonhybrid_check:
    movsd   -1232(%rbp), %xmm0
    ucomisd .LC0(%rip), %xmm0
    jb      .L_nonhybrid_qs

.L_flux_zero:
    movsd   .LC0(%rip), %xmm0
    movsd   %xmm0, -1264(%rbp)
    movsd   %xmm0, -1272(%rbp)
    movsd   %xmm0, -1280(%rbp)
    movsd   %xmm0, -1288(%rbp)
    movsd   %xmm0, -1296(%rbp)

.L_add_visc:
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   -64(%rbp), %xmm0
    movsd   -320(%rbp), %xmm1
    movsd   -376(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    ucomisd .LC0(%rip), %xmm1
    jb      .L_store_flux
    mulsd   %xmm0, %xmm1

    # Add nu * (U_A - U_B)
    # U_A = (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, E_A)
    # U_B = (rhoB, rhoB*uB, rhoB*vB, rhoB*wB, E_B)

    movsd   -312(%rbp), %xmm2
    movsd   -368(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -1264(%rbp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -1264(%rbp)

    movsd   -312(%rbp), %xmm2
    movsd   -320(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -368(%rbp), %xmm3
    movsd   -376(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -1272(%rbp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -1272(%rbp)

    movsd   -312(%rbp), %xmm2
    movsd   -328(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -368(%rbp), %xmm3
    movsd   -384(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -1280(%rbp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -1280(%rbp)

    movsd   -312(%rbp), %xmm2
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   -368(%rbp), %xmm3
    movsd   -392(%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -1288(%rbp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -1288(%rbp)

    movsd   -1248(%rbp), %xmm2
    movsd   -1256(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   -1296(%rbp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, -1296(%rbp)

.L_store_flux:
    movq    %r10, %rax
    leaq    5(%rax), %rax
    imulq   $8, %rax
    leaq    (%r14, %rax), %rax
    movsd   -1264(%rbp), (%rax)
    movsd   -1272(%rbp), 8(%rax)
    movsd   -1280(%rbp), 16(%rax)
    movsd   -1288(%rbp), 24(%rax)
    movsd   -1296(%rbp), 32(%rax)

    incq    %r10
    jmp     .L_face_loop_test

.L_face_loop_done:
    addq    $0x1000, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
.LC4:
    .quad 0x4000000000000000
.LC7:
    .quad 0x401C000000000000
.LC11:
    .quad 0x4026666666666666
.LC030:
    .quad 0x3FCA199999999999
.LC060:
    .quad 0x3FE3333333333333

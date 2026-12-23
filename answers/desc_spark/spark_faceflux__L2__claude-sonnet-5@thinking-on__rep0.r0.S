/* call-id: 467990 */
.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.align 8
.Lc_zero:   .double 0.0
.Lc_one:    .double 1.0
.Lc_two:    .double 2.0
.Lc_three:  .double 3.0
.Lc_four:   .double 4.0
.Lc_half:   .double 0.5
.Lc_ten:    .double 10.0
.Lc_p1:     .double 0.1
.Lc_p6:     .double 0.6
.Lc_p3:     .double 0.3
.Lc_p85:    .double 0.85
.Lc_p75:    .double 0.75
.Lc_p25:    .double 0.25
.Lc_eta:    .double 1e-99
.Lc_wbar:   .double 1e-36
.Lc_1_3:    .double 0.3333333333333333
.Lc_7_6:    .double 1.1666666666666667
.Lc_11_6:   .double 1.8333333333333333
.Lc_1_6:    .double 0.16666666666666666
.Lc_5_6:    .double 0.8333333333333334
.Lc_13_12:  .double 1.0833333333333333

.equ OFF_TINY,0
.equ OFF_SMALLDENS,8
.equ OFF_SMALLPRES,16
.equ OFF_CVISC,24
.equ OFF_N,32
.equ OFF_Q,40
.equ OFF_SHOCK,48
.equ OFF_FLUX,56
.equ OFF_HYBRID,64
.equ OFF_FC,72
.equ OFF_FL,80
.equ OFF_FR,120
.equ OFF_UL,160
.equ OFF_UR,200
.equ OFF_USL,240
.equ OFF_USR,280
.equ OFF_FOUT,320
.equ OFF_WA,360
.equ OFF_WB,400
.equ OFF_VL,440
.equ OFF_VR,496
.equ OFF_RP1,552
.equ OFF_RP2,560
.equ OFF_RP3,568
.equ OFF_RM1,576
.equ OFF_RM2,584
.equ OFF_RM3,592
.equ OFF_RB1,600
.equ OFF_RB2,608
.equ OFF_RB3,616
.equ OFF_RTAU5,624
.equ OFF_RA1P,632
.equ OFF_RA2P,640
.equ OFF_RA3P,648
.equ OFF_RSUMP,656
.equ OFF_RA1M,664
.equ OFF_RA2M,672
.equ OFF_RA3M,680
.equ OFF_RSUMM,688
.equ OFF_RAWP,696
.equ OFF_RAWM,704
.equ OFF_RQ0,712
.equ OFF_CL,720
.equ OFF_CR,728
.equ OFF_SL,736
.equ OFF_SR,744
.equ OFF_EL,752
.equ OFF_ER,760
.equ OFF_QSTAR,768
.equ OFF_PSTAR,776
.equ OFF_NL,784
.equ OFF_NR,792
.equ OFF_DL,800
.equ OFF_DR,808
.equ OFF_NU,816
.equ OFF_EVA,824
.equ OFF_EVB,832
.equ FIXED_SIZE,848

.text
.globl spark_faceflux
.type spark_faceflux,@function
spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    sub $FIXED_SIZE, %rsp
    mov %rsp, %rbp

    movsd %xmm0, OFF_TINY(%rbp)
    movsd %xmm1, OFF_SMALLDENS(%rbp)
    movsd %xmm2, OFF_SMALLPRES(%rbp)
    movsd %xmm3, OFF_CVISC(%rbp)
    mov %rdi, OFF_N(%rbp)
    mov %rsi, OFF_Q(%rbp)
    mov %rdx, OFF_SHOCK(%rbp)
    mov %r8, OFF_FLUX(%rbp)
    mov %rcx, OFF_HYBRID(%rbp)

    mov %rdi, %r8
    add $4, %r8
    shl $3, %r8

    mov %rdi, %rax
    add $2, %rax
    imul $56, %rax, %rax

    mov %r8, %rdx
    add %rax, %rdx
    add %rax, %rdx
    add $15, %rdx
    and $-16, %rdx
    sub %rdx, %rsp

    mov %rsp, %r9
    lea (%r9,%r8), %r10
    lea (%r10,%rax), %r11

    /* ---------------- Phase 1: flattening ftilde_j, j=-2..n+1 ---------------- */
    mov OFF_Q(%rbp), %r12
    mov OFF_N(%rbp), %r13

    mov %r12, %rsi
    add $144, %rsi
    mov %r9, %rdi
    mov %r13, %rcx
    add $4, %rcx

.Lflat_loop:
    test %rcx, %rcx
    jz .Lflat_done

    movsd -112(%rsi), %xmm4
    movsd -56(%rsi), %xmm5
    movsd (%rsi), %xmm6
    movsd 56(%rsi), %xmm7
    movsd 112(%rsi), %xmm8
    movsd 8(%rsi), %xmm9
    movsd -80(%rsi), %xmm10
    movsd 32(%rsi), %xmm11

    movsd %xmm7, %xmm12
    subsd %xmm5, %xmm12
    andpd .Labsmask(%rip), %xmm12

    movsd %xmm8, %xmm13
    subsd %xmm4, %xmm13
    andpd .Labsmask(%rip), %xmm13

    movsd .Lc_eta(%rip), %xmm14
    maxsd %xmm13, %xmm14

    movsd %xmm12, %xmm15
    divsd %xmm14, %xmm15

    movsd %xmm9, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm12, %xmm1
    divsd %xmm0, %xmm1

    movsd .Lc_p85(%rip), %xmm2
    subsd %xmm15, %xmm2
    mulsd .Lc_ten(%rip), %xmm2
    maxsd .Lc_zero(%rip), %xmm2
    minsd .Lc_one(%rip), %xmm2

    movsd .Lc_p75(%rip), %xmm3
    subsd %xmm1, %xmm3
    mulsd .Lc_two(%rip), %xmm3
    minsd .Lc_one(%rip), %xmm3
    maxsd %xmm2, %xmm3

    comisd %xmm10, %xmm11
    jb .Luse_ft
    movsd .Lc_one(%rip), %xmm3
.Luse_ft:
    movsd %xmm3, (%rdi)

    add $56, %rsi
    add $8, %rdi
    dec %rcx
    jmp .Lflat_loop
.Lflat_done:

    /* ---------------- Phase 2: reconstruction Q+/Q-, C=-1..n ---------------- */
    mov OFF_Q(%rbp), %r12
    mov %r12, %rsi
    add $168, %rsi
    mov %r9, %rdi
    mov OFF_N(%rbp), %r13
    mov %r13, %r8
    add $2, %r8
    mov %r10, %rbx
    mov %r11, %r14

.Lrecon_outer:
    test %r8, %r8
    jz .Lrecon_done

    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    minsd %xmm1, %xmm0
    movsd 16(%rdi), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_FC(%rbp)

    mov %rsi, %rdx
    mov %rbx, %r15
    mov %r14, %r9
    mov $7, %rcx

.Lrecon_inner:
    test %rcx, %rcx
    jz .Lrecon_inner_done

    movsd .Lc_1_3(%rip), %xmm0
    mulsd -112(%rdx), %xmm0
    movsd .Lc_7_6(%rip), %xmm1
    mulsd -56(%rdx), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lc_11_6(%rip), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_RP1(%rbp)

    movsd .Lc_1_6(%rip), %xmm0
    mulsd -56(%rdx), %xmm0
    movsd .Lc_5_6(%rip), %xmm1
    mulsd (%rdx), %xmm1
    subsd %xmm0, %xmm1
    movsd .Lc_1_3(%rip), %xmm0
    mulsd 56(%rdx), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, OFF_RP2(%rbp)

    movsd .Lc_1_3(%rip), %xmm0
    mulsd (%rdx), %xmm0
    movsd .Lc_5_6(%rip), %xmm1
    mulsd 56(%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd .Lc_1_6(%rip), %xmm1
    mulsd 112(%rdx), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, OFF_RP3(%rbp)

    movsd .Lc_1_6(%rip), %xmm0
    mulsd -112(%rdx), %xmm0
    movsd .Lc_5_6(%rip), %xmm1
    mulsd -56(%rdx), %xmm1
    subsd %xmm0, %xmm1
    movsd .Lc_1_3(%rip), %xmm0
    mulsd (%rdx), %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, OFF_RM1(%rbp)

    movsd .Lc_1_3(%rip), %xmm0
    mulsd -56(%rdx), %xmm0
    movsd .Lc_5_6(%rip), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd .Lc_1_6(%rip), %xmm1
    mulsd 56(%rdx), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, OFF_RM2(%rbp)

    movsd .Lc_11_6(%rip), %xmm0
    mulsd (%rdx), %xmm0
    movsd .Lc_7_6(%rip), %xmm1
    mulsd 56(%rdx), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lc_1_3(%rip), %xmm1
    mulsd 112(%rdx), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_RM3(%rbp)

    movsd -112(%rdx), %xmm0
    movsd -56(%rdx), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd (%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd .Lc_13_12(%rip), %xmm1
    mulsd %xmm0, %xmm1

    movsd -112(%rdx), %xmm0
    movsd .Lc_four(%rip), %xmm2
    mulsd -56(%rdx), %xmm2
    subsd %xmm2, %xmm0
    movsd .Lc_three(%rip), %xmm2
    mulsd (%rdx), %xmm2
    addsd %xmm2, %xmm0
    mulsd %xmm0, %xmm0
    movsd .Lc_p25(%rip), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, OFF_RB1(%rbp)

    movsd -56(%rdx), %xmm0
    movsd (%rdx), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 56(%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd .Lc_13_12(%rip), %xmm1
    mulsd %xmm0, %xmm1

    movsd -56(%rdx), %xmm0
    subsd 56(%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd .Lc_p25(%rip), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, OFF_RB2(%rbp)

    movsd (%rdx), %xmm0
    movsd 56(%rdx), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd 112(%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd .Lc_13_12(%rip), %xmm1
    mulsd %xmm0, %xmm1

    movsd .Lc_three(%rip), %xmm0
    mulsd (%rdx), %xmm0
    movsd .Lc_four(%rip), %xmm2
    mulsd 56(%rdx), %xmm2
    subsd %xmm2, %xmm0
    addsd 112(%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd .Lc_p25(%rip), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, OFF_RB3(%rbp)

    movsd OFF_RB1(%rbp), %xmm0
    subsd OFF_RB3(%rbp), %xmm0
    andpd .Labsmask(%rip), %xmm0
    movsd %xmm0, OFF_RTAU5(%rbp)

    movsd OFF_RB1(%rbp), %xmm0
    addsd .Lc_wbar(%rip), %xmm0
    movsd OFF_RTAU5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lc_one(%rip), %xmm1
    movsd .Lc_p1(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, OFF_RA1P(%rbp)
    movsd .Lc_p3(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, OFF_RA1M(%rbp)

    movsd OFF_RB2(%rbp), %xmm0
    addsd .Lc_wbar(%rip), %xmm0
    movsd OFF_RTAU5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lc_one(%rip), %xmm1
    movsd .Lc_p6(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, OFF_RA2P(%rbp)
    movsd %xmm0, OFF_RA2M(%rbp)

    movsd OFF_RB3(%rbp), %xmm0
    addsd .Lc_wbar(%rip), %xmm0
    movsd OFF_RTAU5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lc_one(%rip), %xmm1
    movsd .Lc_p3(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, OFF_RA3P(%rbp)
    movsd .Lc_p1(%rip), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, OFF_RA3M(%rbp)

    movsd OFF_RA1P(%rbp), %xmm0
    addsd OFF_RA2P(%rbp), %xmm0
    addsd OFF_RA3P(%rbp), %xmm0
    movsd %xmm0, OFF_RSUMP(%rbp)

    movsd OFF_RA1M(%rbp), %xmm0
    addsd OFF_RA2M(%rbp), %xmm0
    addsd OFF_RA3M(%rbp), %xmm0
    movsd %xmm0, OFF_RSUMM(%rbp)

    movsd OFF_RA1P(%rbp), %xmm0
    mulsd OFF_RP1(%rbp), %xmm0
    movsd OFF_RA2P(%rbp), %xmm1
    mulsd OFF_RP2(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_RA3P(%rbp), %xmm1
    mulsd OFF_RP3(%rbp), %xmm1
    addsd %xmm1, %xmm0
    divsd OFF_RSUMP(%rbp), %xmm0
    movsd %xmm0, OFF_RAWP(%rbp)

    movsd OFF_RA1M(%rbp), %xmm0
    mulsd OFF_RM1(%rbp), %xmm0
    movsd OFF_RA2M(%rbp), %xmm1
    mulsd OFF_RM2(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd OFF_RA3M(%rbp), %xmm1
    mulsd OFF_RM3(%rbp), %xmm1
    addsd %xmm1, %xmm0
    divsd OFF_RSUMM(%rbp), %xmm0
    movsd %xmm0, OFF_RAWM(%rbp)

    movsd (%rdx), %xmm0
    movsd %xmm0, OFF_RQ0(%rbp)

    movsd OFF_FC(%rbp), %xmm0
    mulsd OFF_RAWP(%rbp), %xmm0
    movsd .Lc_one(%rip), %xmm1
    subsd OFF_FC(%rbp), %xmm1
    mulsd OFF_RQ0(%rbp), %xmm1
    addsd %xmm1, %xmm0

    movsd OFF_FC(%rbp), %xmm2
    mulsd OFF_RAWM(%rbp), %xmm2
    movsd .Lc_one(%rip), %xmm3
    subsd OFF_FC(%rbp), %xmm3
    mulsd OFF_RQ0(%rbp), %xmm3
    addsd %xmm3, %xmm2

    movsd %xmm0, %xmm4
    subsd OFF_RQ0(%rbp), %xmm4
    movsd OFF_RQ0(%rbp), %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm5, %xmm4
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    ja .Lmono_keep
    movsd OFF_RQ0(%rbp), %xmm0
    movsd OFF_RQ0(%rbp), %xmm2
.Lmono_keep:

    movsd %xmm0, (%r15)
    movsd %xmm2, (%r9)

    add $8, %rdx
    add $8, %r15
    add $8, %r9
    dec %rcx
    jmp .Lrecon_inner

.Lrecon_inner_done:
    add $56, %rsi
    add $8, %rdi
    add $56, %rbx
    add $56, %r14
    dec %r8
    jmp .Lrecon_outer

.Lrecon_done:

    /* ---------------- Phase 3: faces f=0..n ---------------- */
    mov OFF_Q(%rbp), %r12
    mov OFF_SHOCK(%rbp), %r13
    mov OFF_FLUX(%rbp), %r14

    mov %r10, %rax
    lea 56(%r11), %rbx
    mov %r13, %rcx
    lea 8(%r13), %rdx
    lea 168(%r12), %r8
    lea 224(%r12), %r9
    mov %r14, %r15

    mov OFF_N(%rbp), %r12
    add $1, %r12

.Lface_loop:
    test %r12, %r12
    jz .Lface_done

    movsd (%rax), %xmm0
    maxsd OFF_SMALLDENS(%rbp), %xmm0
    movsd %xmm0, OFF_VL(%rbp)
    movsd 8(%rax), %xmm0
    movsd %xmm0, (OFF_VL+8)(%rbp)
    movsd 16(%rax), %xmm0
    movsd %xmm0, (OFF_VL+16)(%rbp)
    movsd 24(%rax), %xmm0
    movsd %xmm0, (OFF_VL+24)(%rbp)
    movsd 32(%rax), %xmm0
    maxsd OFF_SMALLPRES(%rbp), %xmm0
    movsd %xmm0, (OFF_VL+32)(%rbp)
    movsd 40(%rax), %xmm0
    movsd %xmm0, (OFF_VL+40)(%rbp)
    movsd 48(%rax), %xmm0
    movsd %xmm0, (OFF_VL+48)(%rbp)

    movsd (%rbx), %xmm0
    maxsd OFF_SMALLDENS(%rbp), %xmm0
    movsd %xmm0, OFF_VR(%rbp)
    movsd 8(%rbx), %xmm0
    movsd %xmm0, (OFF_VR+8)(%rbp)
    movsd 16(%rbx), %xmm0
    movsd %xmm0, (OFF_VR+16)(%rbp)
    movsd 24(%rbx), %xmm0
    movsd %xmm0, (OFF_VR+24)(%rbp)
    movsd 32(%rbx), %xmm0
    maxsd OFF_SMALLPRES(%rbp), %xmm0
    movsd %xmm0, (OFF_VR+32)(%rbp)
    movsd 40(%rbx), %xmm0
    movsd %xmm0, (OFF_VR+40)(%rbp)
    movsd 48(%rbx), %xmm0
    movsd %xmm0, (OFF_VR+48)(%rbp)

    xor %r13d, %r13d
    movsd OFF_VL(%rbp), %xmm0
    comisd OFF_TINY(%rbp), %xmm0
    jae .Lzc1
    mov $1, %r13d
.Lzc1:
    movsd (OFF_VL+32)(%rbp), %xmm0
    comisd OFF_TINY(%rbp), %xmm0
    jae .Lzc2
    mov $1, %r13d
.Lzc2:
    movsd OFF_VR(%rbp), %xmm0
    comisd OFF_TINY(%rbp), %xmm0
    jae .Lzc3
    mov $1, %r13d
.Lzc3:
    movsd (OFF_VR+32)(%rbp), %xmm0
    comisd OFF_TINY(%rbp), %xmm0
    jae .Lzc4
    mov $1, %r13d
.Lzc4:

    mov (%rcx), %r14
    or (%rdx), %r14
    mov OFF_HYBRID(%rbp), %r11

    test %r13d, %r13d
    jnz .Lzero_flux

    movsd (OFF_VL+40)(%rbp), %xmm0
    mulsd (OFF_VL+32)(%rbp), %xmm0
    divsd (OFF_VL+0)(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_CL(%rbp)

    movsd (OFF_VR+40)(%rbp), %xmm0
    mulsd (OFF_VR+32)(%rbp), %xmm0
    divsd (OFF_VR+0)(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, OFF_CR(%rbp)

    movsd (OFF_VL+8)(%rbp), %xmm0
    subsd OFF_CL(%rbp), %xmm0
    movsd (OFF_VR+8)(%rbp), %xmm1
    subsd OFF_CR(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, OFF_SL(%rbp)

    movsd (OFF_VL+8)(%rbp), %xmm0
    addsd OFF_CL(%rbp), %xmm0
    movsd (OFF_VR+8)(%rbp), %xmm1
    addsd OFF_CR(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, OFF_SR(%rbp)

    movsd (OFF_VL+8)(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd (OFF_VL+16)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd (OFF_VL+24)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (OFF_VL+0)(%rbp), %xmm0
    mulsd .Lc_half(%rip), %xmm0
    addsd (OFF_VL+48)(%rbp), %xmm0
    movsd %xmm0, OFF_EL(%rbp)

    movsd (OFF_VR+8)(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd (OFF_VR+16)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd (OFF_VR+24)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (OFF_VR+0)(%rbp), %xmm0
    mulsd .Lc_half(%rip), %xmm0
    addsd (OFF_VR+48)(%rbp), %xmm0
    movsd %xmm0, OFF_ER(%rbp)

    movsd (OFF_VL+0)(%rbp), %xmm0
    movsd %xmm0, OFF_UL(%rbp)
    movsd (OFF_VL+0)(%rbp), %xmm0
    mulsd (OFF_VL+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_UL+8)(%rbp)
    movsd (OFF_VL+0)(%rbp), %xmm0
    mulsd (OFF_VL+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_UL+16)(%rbp)
    movsd (OFF_VL+0)(%rbp), %xmm0
    mulsd (OFF_VL+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_UL+24)(%rbp)
    movsd OFF_EL(%rbp), %xmm0
    movsd %xmm0, (OFF_UL+32)(%rbp)

    movsd (OFF_VR+0)(%rbp), %xmm0
    movsd %xmm0, OFF_UR(%rbp)
    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd (OFF_VR+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_UR+8)(%rbp)
    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd (OFF_VR+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_UR+16)(%rbp)
    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd (OFF_VR+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_UR+24)(%rbp)
    movsd OFF_ER(%rbp), %xmm0
    movsd %xmm0, (OFF_UR+32)(%rbp)

    movsd (OFF_UL+8)(%rbp), %xmm0
    movsd %xmm0, OFF_FL(%rbp)
    mulsd (OFF_VL+8)(%rbp), %xmm0
    addsd (OFF_VL+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FL+8)(%rbp)
    movsd (OFF_UL+8)(%rbp), %xmm0
    mulsd (OFF_VL+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FL+16)(%rbp)
    movsd (OFF_UL+8)(%rbp), %xmm0
    mulsd (OFF_VL+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FL+24)(%rbp)
    movsd OFF_EL(%rbp), %xmm0
    addsd (OFF_VL+32)(%rbp), %xmm0
    mulsd (OFF_VL+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FL+32)(%rbp)

    movsd (OFF_UR+8)(%rbp), %xmm0
    movsd %xmm0, OFF_FR(%rbp)
    mulsd (OFF_VR+8)(%rbp), %xmm0
    addsd (OFF_VR+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FR+8)(%rbp)
    movsd (OFF_UR+8)(%rbp), %xmm0
    mulsd (OFF_VR+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FR+16)(%rbp)
    movsd (OFF_UR+8)(%rbp), %xmm0
    mulsd (OFF_VR+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FR+24)(%rbp)
    movsd OFF_ER(%rbp), %xmm0
    addsd (OFF_VR+32)(%rbp), %xmm0
    mulsd (OFF_VR+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FR+32)(%rbp)

    test %r11, %r11
    jz .Lstd_branch
    test %r14, %r14
    jz .Lstd_branch
    jmp .Lhybrid_branch

.Lstd_branch:
    movsd OFF_SL(%rbp), %xmm0
    subsd (OFF_VL+8)(%rbp), %xmm0
    movsd %xmm0, OFF_NL(%rbp)

    movsd OFF_SR(%rbp), %xmm0
    subsd (OFF_VR+8)(%rbp), %xmm0
    movsd %xmm0, OFF_NR(%rbp)

    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd (OFF_VR+8)(%rbp), %xmm0
    mulsd OFF_NR(%rbp), %xmm0
    movsd (OFF_VL+0)(%rbp), %xmm1
    mulsd (OFF_VL+8)(%rbp), %xmm1
    mulsd OFF_NL(%rbp), %xmm1
    subsd %xmm1, %xmm0
    addsd (OFF_VL+32)(%rbp), %xmm0
    subsd (OFF_VR+32)(%rbp), %xmm0
    movsd (OFF_VR+0)(%rbp), %xmm1
    mulsd OFF_NR(%rbp), %xmm1
    movsd (OFF_VL+0)(%rbp), %xmm2
    mulsd OFF_NL(%rbp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, OFF_QSTAR(%rbp)

    movsd OFF_QSTAR(%rbp), %xmm0
    subsd (OFF_VL+8)(%rbp), %xmm0
    movsd (OFF_VL+0)(%rbp), %xmm1
    mulsd OFF_NL(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd (OFF_VL+32)(%rbp), %xmm0
    movsd %xmm0, OFF_PSTAR(%rbp)

    movsd OFF_SL(%rbp), %xmm0
    subsd OFF_QSTAR(%rbp), %xmm0
    movsd %xmm0, OFF_DL(%rbp)
    movsd OFF_SR(%rbp), %xmm0
    subsd OFF_QSTAR(%rbp), %xmm0
    movsd %xmm0, OFF_DR(%rbp)

    movsd (OFF_VL+0)(%rbp), %xmm0
    mulsd OFF_NL(%rbp), %xmm0
    divsd OFF_DL(%rbp), %xmm0
    movsd %xmm0, OFF_USL(%rbp)
    mulsd OFF_QSTAR(%rbp), %xmm0
    movsd %xmm0, (OFF_USL+8)(%rbp)

    movsd (OFF_VL+0)(%rbp), %xmm0
    mulsd (OFF_VL+16)(%rbp), %xmm0
    mulsd OFF_NL(%rbp), %xmm0
    divsd OFF_DL(%rbp), %xmm0
    movsd %xmm0, (OFF_USL+16)(%rbp)

    movsd (OFF_VL+0)(%rbp), %xmm0
    mulsd (OFF_VL+24)(%rbp), %xmm0
    mulsd OFF_NL(%rbp), %xmm0
    divsd OFF_DL(%rbp), %xmm0
    movsd %xmm0, (OFF_USL+24)(%rbp)

    movsd OFF_EL(%rbp), %xmm0
    mulsd OFF_NL(%rbp), %xmm0
    movsd OFF_PSTAR(%rbp), %xmm1
    mulsd OFF_QSTAR(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd (OFF_VL+32)(%rbp), %xmm1
    mulsd (OFF_VL+8)(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd OFF_DL(%rbp), %xmm0
    movsd %xmm0, (OFF_USL+32)(%rbp)

    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd OFF_NR(%rbp), %xmm0
    divsd OFF_DR(%rbp), %xmm0
    movsd %xmm0, OFF_USR(%rbp)
    mulsd OFF_QSTAR(%rbp), %xmm0
    movsd %xmm0, (OFF_USR+8)(%rbp)

    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd (OFF_VR+16)(%rbp), %xmm0
    mulsd OFF_NR(%rbp), %xmm0
    divsd OFF_DR(%rbp), %xmm0
    movsd %xmm0, (OFF_USR+16)(%rbp)

    movsd (OFF_VR+0)(%rbp), %xmm0
    mulsd (OFF_VR+24)(%rbp), %xmm0
    mulsd OFF_NR(%rbp), %xmm0
    divsd OFF_DR(%rbp), %xmm0
    movsd %xmm0, (OFF_USR+24)(%rbp)

    movsd OFF_ER(%rbp), %xmm0
    mulsd OFF_NR(%rbp), %xmm0
    movsd OFF_PSTAR(%rbp), %xmm1
    mulsd OFF_QSTAR(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd (OFF_VR+32)(%rbp), %xmm1
    mulsd (OFF_VR+8)(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd OFF_DR(%rbp), %xmm0
    movsd %xmm0, (OFF_USR+32)(%rbp)

    movsd OFF_SL(%rbp), %xmm1
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jae .Lcase_FL
    movsd OFF_QSTAR(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae .Lcase_starL
    movsd OFF_SR(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jae .Lcase_starR
    jmp .Lcase_FR

.Lcase_FL:
    movsd OFF_FL(%rbp), %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)
    movsd (OFF_FL+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)
    movsd (OFF_FL+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)
    movsd (OFF_FL+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)
    movsd (OFF_FL+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lcase_starL:
    movsd OFF_USL(%rbp), %xmm0
    subsd OFF_UL(%rbp), %xmm0
    mulsd OFF_SL(%rbp), %xmm0
    addsd OFF_FL(%rbp), %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)

    movsd (OFF_USL+8)(%rbp), %xmm0
    subsd (OFF_UL+8)(%rbp), %xmm0
    mulsd OFF_SL(%rbp), %xmm0
    addsd (OFF_FL+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)

    movsd (OFF_USL+16)(%rbp), %xmm0
    subsd (OFF_UL+16)(%rbp), %xmm0
    mulsd OFF_SL(%rbp), %xmm0
    addsd (OFF_FL+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)

    movsd (OFF_USL+24)(%rbp), %xmm0
    subsd (OFF_UL+24)(%rbp), %xmm0
    mulsd OFF_SL(%rbp), %xmm0
    addsd (OFF_FL+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)

    movsd (OFF_USL+32)(%rbp), %xmm0
    subsd (OFF_UL+32)(%rbp), %xmm0
    mulsd OFF_SL(%rbp), %xmm0
    addsd (OFF_FL+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lcase_starR:
    movsd OFF_USR(%rbp), %xmm0
    subsd OFF_UR(%rbp), %xmm0
    mulsd OFF_SR(%rbp), %xmm0
    addsd OFF_FR(%rbp), %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)

    movsd (OFF_USR+8)(%rbp), %xmm0
    subsd (OFF_UR+8)(%rbp), %xmm0
    mulsd OFF_SR(%rbp), %xmm0
    addsd (OFF_FR+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)

    movsd (OFF_USR+16)(%rbp), %xmm0
    subsd (OFF_UR+16)(%rbp), %xmm0
    mulsd OFF_SR(%rbp), %xmm0
    addsd (OFF_FR+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)

    movsd (OFF_USR+24)(%rbp), %xmm0
    subsd (OFF_UR+24)(%rbp), %xmm0
    mulsd OFF_SR(%rbp), %xmm0
    addsd (OFF_FR+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)

    movsd (OFF_USR+32)(%rbp), %xmm0
    subsd (OFF_UR+32)(%rbp), %xmm0
    mulsd OFF_SR(%rbp), %xmm0
    addsd (OFF_FR+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lcase_FR:
    movsd OFF_FR(%rbp), %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)
    movsd (OFF_FR+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)
    movsd (OFF_FR+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)
    movsd (OFF_FR+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)
    movsd (OFF_FR+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lhybrid_branch:
    movsd OFF_SL(%rbp), %xmm1
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    ja .Lhyb_FL
    movsd OFF_SR(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jb .Lhyb_FR

    movsd OFF_SR(%rbp), %xmm2
    movsd OFF_SL(%rbp), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5

    movsd OFF_FL(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd OFF_FR(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd OFF_UR(%rbp), %xmm1
    subsd OFF_UL(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)

    movsd (OFF_FL+8)(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd (OFF_FR+8)(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd (OFF_UR+8)(%rbp), %xmm1
    subsd (OFF_UL+8)(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)

    movsd (OFF_FL+16)(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd (OFF_FR+16)(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd (OFF_UR+16)(%rbp), %xmm1
    subsd (OFF_UL+16)(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)

    movsd (OFF_FL+24)(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd (OFF_FR+24)(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd (OFF_UR+24)(%rbp), %xmm1
    subsd (OFF_UL+24)(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)

    movsd (OFF_FL+32)(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd (OFF_FR+32)(%rbp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd (OFF_UR+32)(%rbp), %xmm1
    subsd (OFF_UL+32)(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lhyb_FL:
    movsd OFF_FL(%rbp), %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)
    movsd (OFF_FL+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)
    movsd (OFF_FL+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)
    movsd (OFF_FL+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)
    movsd (OFF_FL+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lhyb_FR:
    movsd OFF_FR(%rbp), %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)
    movsd (OFF_FR+8)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+8)(%rbp)
    movsd (OFF_FR+16)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+16)(%rbp)
    movsd (OFF_FR+24)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+24)(%rbp)
    movsd (OFF_FR+32)(%rbp), %xmm0
    movsd %xmm0, (OFF_FOUT+32)(%rbp)
    jmp .Lriemann_done

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, OFF_FOUT(%rbp)
    movsd %xmm0, (OFF_FOUT+8)(%rbp)
    movsd %xmm0, (OFF_FOUT+16)(%rbp)
    movsd %xmm0, (OFF_FOUT+24)(%rbp)
    movsd %xmm0, (OFF_FOUT+32)(%rbp)

.Lriemann_done:
    movsd 8(%r8), %xmm0
    movsd 8(%r9), %xmm1
    subsd %xmm1, %xmm0
    maxsd .Lc_zero(%rip), %xmm0
    mulsd OFF_CVISC(%rbp), %xmm0
    movsd %xmm0, OFF_NU(%rbp)

    movsd 8(%r8), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r8), %xmm0
    mulsd .Lc_half(%rip), %xmm0
    addsd 48(%r8), %xmm0
    movsd %xmm0, OFF_EVA(%rbp)

    movsd 8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r9), %xmm0
    mulsd .Lc_half(%rip), %xmm0
    addsd 48(%r9), %xmm0
    movsd %xmm0, OFF_EVB(%rbp)

    movsd (%r8), %xmm0
    movsd %xmm0, OFF_WA(%rbp)
    movsd (%r8), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, (OFF_WA+8)(%rbp)
    movsd (%r8), %xmm0
    mulsd 16(%r8), %xmm0
    movsd %xmm0, (OFF_WA+16)(%rbp)
    movsd (%r8), %xmm0
    mulsd 24(%r8), %xmm0
    movsd %xmm0, (OFF_WA+24)(%rbp)
    movsd OFF_EVA(%rbp), %xmm0
    movsd %xmm0, (OFF_WA+32)(%rbp)

    movsd (%r9), %xmm0
    movsd %xmm0, OFF_WB(%rbp)
    movsd (%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, (OFF_WB+8)(%rbp)
    movsd (%r9), %xmm0
    mulsd 16(%r9), %xmm0
    movsd %xmm0, (OFF_WB+16)(%rbp)
    movsd (%r9), %xmm0
    mulsd 24(%r9), %xmm0
    movsd %xmm0, (OFF_WB+24)(%rbp)
    movsd OFF_EVB(%rbp), %xmm0
    movsd %xmm0, (OFF_WB+32)(%rbp)

    movsd OFF_WA(%rbp), %xmm0
    subsd OFF_WB(%rbp), %xmm0
    mulsd OFF_NU(%rbp), %xmm0
    addsd OFF_FOUT(%rbp), %xmm0
    movsd %xmm0, (%r15)

    movsd (OFF_WA+8)(%rbp), %xmm0
    subsd (OFF_WB+8)(%rbp), %xmm0
    mulsd OFF_NU(%rbp), %xmm0
    addsd (OFF_FOUT+8)(%rbp), %xmm0
    movsd %xmm0, 8(%r15)

    movsd (OFF_WA+16)(%rbp), %xmm0
    subsd (OFF_WB+16)(%rbp), %xmm0
    mulsd OFF_NU(%rbp), %xmm0
    addsd (OFF_FOUT+16)(%rbp), %xmm0
    movsd %xmm0, 16(%r15)

    movsd (OFF_WA+24)(%rbp), %xmm0
    subsd (OFF_WB+24)(%rbp), %xmm0
    mulsd OFF_NU(%rbp), %xmm0
    addsd (OFF_FOUT+24)(%rbp), %xmm0
    movsd %xmm0, 24(%r15)

    movsd (OFF_WA+32)(%rbp), %xmm0
    subsd (OFF_WB+32)(%rbp), %xmm0
    mulsd OFF_NU(%rbp), %xmm0
    addsd (OFF_FOUT+32)(%rbp), %xmm0
    movsd %xmm0, 32(%r15)

    add $56, %rax
    add $56, %rbx
    add $8, %rcx
    add $8, %rdx
    add $56, %r8
    add $56, %r9
    add $40, %r15
    dec %r12
    jmp .Lface_loop

.Lface_done:
    lea FIXED_SIZE(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size spark_faceflux, .-spark_faceflux

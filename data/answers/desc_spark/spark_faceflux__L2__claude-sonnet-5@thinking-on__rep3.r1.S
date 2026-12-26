# spark_faceflux - x86-64 AT&T GAS implementation
    .section .rodata
    .align 16
ABS_MASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
C_ONE:    .double 1.0
C_HALF:   .double 0.5
C_P85:    .double 0.85
C_P75:    .double 0.75
C_P10:    .double 0.10
C_P50:    .double 0.50
ETA:      .double 1e-99
EPS36:    .double 1e-36
C_1_3:    .double 0.3333333333333333
C_7_6:    .double 1.1666666666666667
C_11_6:   .double 1.8333333333333333
C_1_6:    .double 0.16666666666666666
C_5_6:    .double 0.8333333333333334
C_13_12:  .double 1.0833333333333333
C_1_4:    .double 0.25
C_3:      .double 3.0
C_4:      .double 4.0
G_P0:     .double 0.1
G_P1:     .double 0.6
G_P2:     .double 0.3
G_M0:     .double 0.3
G_M1:     .double 0.6
G_M2:     .double 0.1

    .equ TINY,0
    .equ SMALLDENS,8
    .equ SMALLPRES,16
    .equ CVISC,24
    .equ FTM2,32
    .equ FTM1,40
    .equ FT0,48
    .equ FTP1,56
    .equ FA,64
    .equ FB,72
    .equ QPA0,80
    .equ QPA1,88
    .equ QPA2,96
    .equ QPA3,104
    .equ QPA4,112
    .equ QPA5,120
    .equ QPA6,128
    .equ QMB0,136
    .equ QMB1,144
    .equ QMB2,152
    .equ QMB3,160
    .equ QMB4,168
    .equ QMB5,176
    .equ QMB6,184
    .equ CL,192
    .equ CR,200
    .equ SL,208
    .equ SR,216
    .equ EL,224
    .equ ER,232
    .equ QSTAR,240
    .equ PSTAR,248
    .equ NL,256
    .equ NR,264
    .equ DL,272
    .equ DR,280
    .equ FLUX0,288
    .equ FLUX1,296
    .equ FLUX2,304
    .equ FLUX3,312
    .equ FLUX4,320
    .equ FL0,328
    .equ FL1,336
    .equ FL2,344
    .equ FL3,352
    .equ FL4,360
    .equ FR0,368
    .equ FR1,376
    .equ FR2,384
    .equ FR3,392
    .equ FR4,400
    .equ UL0,408
    .equ UL1,416
    .equ UL2,424
    .equ UL3,432
    .equ UL4,440
    .equ UR0,448
    .equ UR1,456
    .equ UR2,464
    .equ UR3,472
    .equ UR4,480
    .equ ULS0,488
    .equ ULS1,496
    .equ ULS2,504
    .equ ULS3,512
    .equ ULS4,520
    .equ URS0,528
    .equ URS1,536
    .equ URS2,544
    .equ URS3,552
    .equ URS4,560
    .equ P1TMP,576
    .equ P2TMP,584
    .equ P3TMP,592
    .equ M1TMP,600
    .equ M2TMP,608
    .equ M3TMP,616
    .equ BETA1,624
    .equ BETA2,632
    .equ BETA3,640
    .equ TAU5,648
    .equ T1,656
    .equ T2,664
    .equ T3,672
    .equ QP_RAW,680
    .equ QM_RAW,688
    .equ NU,696
    .equ EA,704
    .equ EB,712
    .equ FRAMESZ,720

# ---- FTILDE K, DEST ----
# computes f~_{f+K} and stores into DEST (memory operand)
    .macro FTILDE K, DEST
    movsd ((\K+1)*56+32)(%r10), %xmm0
    subsd ((\K-1)*56+32)(%r10), %xmm0
    movapd %xmm0, %xmm1
    andpd ABS_MASK(%rip), %xmm1

    movsd ((\K+2)*56+32)(%r10), %xmm2
    subsd ((\K-2)*56+32)(%r10), %xmm2
    andpd ABS_MASK(%rip), %xmm2
    movsd ETA(%rip), %xmm3
    maxsd %xmm3, %xmm2

    movapd %xmm1, %xmm4
    divsd %xmm2, %xmm4

    movsd (\K*56+40)(%r10), %xmm5
    mulsd (\K*56+32)(%r10), %xmm5
    movapd %xmm1, %xmm6
    divsd %xmm5, %xmm6

    movsd C_P85(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd C_P10(%rip), %xmm7
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm7
    movsd C_ONE(%rip), %xmm0
    minsd %xmm0, %xmm7

    movsd ((\K+1)*56+8)(%r10), %xmm8
    movsd ((\K-1)*56+8)(%r10), %xmm9
    comisd %xmm9, %xmm8
    jb .Lft_lt_\@
    movsd C_ONE(%rip), %xmm8
    movsd %xmm8, \DEST
    jmp .Lft_end_\@
.Lft_lt_\@:
    movsd C_P75(%rip), %xmm10
    subsd %xmm6, %xmm10
    divsd C_P50(%rip), %xmm10
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm10
    movsd C_ONE(%rip), %xmm0
    minsd %xmm0, %xmm10
    maxsd %xmm7, %xmm10
    movsd %xmm10, \DEST
.Lft_end_\@:
    .endm

# ---- RECON COFF, VAR, FC_OFF, DEST, WHICH ----
    .macro RECON COFF, VAR, FC_OFF, DEST, WHICH
    movsd ((\COFF-2)*56+(\VAR)*8)(%r10), %xmm0
    movsd ((\COFF-1)*56+(\VAR)*8)(%r10), %xmm1
    movsd ((\COFF+0)*56+(\VAR)*8)(%r10), %xmm2
    movsd ((\COFF+1)*56+(\VAR)*8)(%r10), %xmm3
    movsd ((\COFF+2)*56+(\VAR)*8)(%r10), %xmm4

    movsd %xmm0, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, P1TMP(%rsp)

    movsd %xmm1, %xmm5
    mulsd C_1_6(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd C_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, P2TMP(%rsp)

    movsd %xmm2, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, P3TMP(%rsp)

    movsd %xmm0, %xmm5
    mulsd C_1_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_5_6(%rip), %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd C_1_3(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, M1TMP(%rsp)

    movsd %xmm1, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, M2TMP(%rsp)

    movsd %xmm2, %xmm5
    mulsd C_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, M3TMP(%rsp)

    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_4(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd C_3(%rip), %xmm7
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd C_1_4(%rip), %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, BETA1(%rsp)

    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, BETA2(%rsp)

    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd C_4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, BETA3(%rsp)

    movsd BETA1(%rsp), %xmm5
    subsd BETA3(%rsp), %xmm5
    andpd ABS_MASK(%rip), %xmm5
    movsd %xmm5, TAU5(%rsp)

    movsd BETA1(%rsp), %xmm6
    addsd EPS36(%rip), %xmm6
    movsd TAU5(%rsp), %xmm7
    divsd %xmm6, %xmm7
    movsd C_ONE(%rip), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, T1(%rsp)

    movsd BETA2(%rsp), %xmm6
    addsd EPS36(%rip), %xmm6
    movsd TAU5(%rsp), %xmm7
    divsd %xmm6, %xmm7
    movsd C_ONE(%rip), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, T2(%rsp)

    movsd BETA3(%rsp), %xmm6
    addsd EPS36(%rip), %xmm6
    movsd TAU5(%rsp), %xmm7
    divsd %xmm6, %xmm7
    movsd C_ONE(%rip), %xmm6
    addsd %xmm7, %xmm6
    movsd %xmm6, T3(%rsp)

    movsd T1(%rsp), %xmm5
    mulsd G_P0(%rip), %xmm5
    movsd T2(%rsp), %xmm6
    mulsd G_P1(%rip), %xmm6
    movsd T3(%rsp), %xmm7
    mulsd G_P2(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd P1TMP(%rsp), %xmm9
    mulsd %xmm5, %xmm9
    movsd P2TMP(%rsp), %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9
    movsd P3TMP(%rsp), %xmm10
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, QP_RAW(%rsp)

    movsd T1(%rsp), %xmm5
    mulsd G_M0(%rip), %xmm5
    movsd T2(%rsp), %xmm6
    mulsd G_M1(%rip), %xmm6
    movsd T3(%rsp), %xmm7
    mulsd G_M2(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd M1TMP(%rsp), %xmm9
    mulsd %xmm5, %xmm9
    movsd M2TMP(%rsp), %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9
    movsd M3TMP(%rsp), %xmm10
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, QM_RAW(%rsp)

    movsd \FC_OFF, %xmm10
    movsd QP_RAW(%rsp), %xmm11
    mulsd %xmm10, %xmm11
    movsd C_ONE(%rip), %xmm12
    subsd %xmm10, %xmm12
    movsd %xmm2, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm0, %xmm11

    movsd QM_RAW(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    movsd %xmm2, %xmm0
    mulsd %xmm12, %xmm0
    addsd %xmm0, %xmm1

    movsd %xmm11, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm4, %xmm3
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja .Lrecon_done_\@
    movsd %xmm2, %xmm11
    movsd %xmm2, %xmm1
.Lrecon_done_\@:

    .ifc \WHICH,P
    movsd %xmm11, \DEST
    .else
    movsd %xmm1, \DEST
    .endif
    .endm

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
    sub $FRAMESZ, %rsp

    movsd %xmm0, TINY(%rsp)
    movsd %xmm1, SMALLDENS(%rsp)
    movsd %xmm2, SMALLPRES(%rsp)
    movsd %xmm3, CVISC(%rsp)

    mov %rdi, %r13
    mov %rcx, %r14
    xor %rbx, %rbx

.Lface_loop:
    cmp %r13, %rbx
    jg .Lface_done

    mov %rbx, %rax
    imul $56, %rax
    lea 224(%rsi,%rax), %r10
    mov %rbx, %rax
    imul $8, %rax
    lea 8(%rdx,%rax), %r12

    FTILDE -2, FTM2(%rsp)
    FTILDE -1, FTM1(%rsp)
    FTILDE 0, FT0(%rsp)
    FTILDE 1, FTP1(%rsp)

    movsd FTM2(%rsp), %xmm0
    minsd FTM1(%rsp), %xmm0
    minsd FT0(%rsp), %xmm0
    movsd %xmm0, FA(%rsp)

    movsd FTM1(%rsp), %xmm0
    minsd FT0(%rsp), %xmm0
    minsd FTP1(%rsp), %xmm0
    movsd %xmm0, FB(%rsp)

    RECON -1, 0, FA(%rsp), QPA0(%rsp), P
    RECON -1, 1, FA(%rsp), QPA1(%rsp), P
    RECON -1, 2, FA(%rsp), QPA2(%rsp), P
    RECON -1, 3, FA(%rsp), QPA3(%rsp), P
    RECON -1, 4, FA(%rsp), QPA4(%rsp), P
    RECON -1, 5, FA(%rsp), QPA5(%rsp), P
    RECON -1, 6, FA(%rsp), QPA6(%rsp), P

    RECON 0, 0, FB(%rsp), QMB0(%rsp), M
    RECON 0, 1, FB(%rsp), QMB1(%rsp), M
    RECON 0, 2, FB(%rsp), QMB2(%rsp), M
    RECON 0, 3, FB(%rsp), QMB3(%rsp), M
    RECON 0, 4, FB(%rsp), QMB4(%rsp), M
    RECON 0, 5, FB(%rsp), QMB5(%rsp), M
    RECON 0, 6, FB(%rsp), QMB6(%rsp), M

    movsd QPA0(%rsp), %xmm0
    maxsd SMALLDENS(%rsp), %xmm0
    movsd %xmm0, QPA0(%rsp)
    movsd QPA4(%rsp), %xmm0
    maxsd SMALLPRES(%rsp), %xmm0
    movsd %xmm0, QPA4(%rsp)
    movsd QMB0(%rsp), %xmm0
    maxsd SMALLDENS(%rsp), %xmm0
    movsd %xmm0, QMB0(%rsp)
    movsd QMB4(%rsp), %xmm0
    maxsd SMALLPRES(%rsp), %xmm0
    movsd %xmm0, QMB4(%rsp)

    movsd TINY(%rsp), %xmm0
    movsd QPA0(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .Lzero_flux
    movsd QPA4(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .Lzero_flux
    movsd QMB0(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .Lzero_flux
    movsd QMB4(%rsp), %xmm1
    comisd %xmm0, %xmm1
    jb .Lzero_flux

    movsd QPA5(%rsp), %xmm0
    mulsd QPA4(%rsp), %xmm0
    movsd QPA0(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CL(%rsp)

    movsd QMB5(%rsp), %xmm0
    mulsd QMB4(%rsp), %xmm0
    movsd QMB0(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CR(%rsp)

    movsd QPA1(%rsp), %xmm0
    subsd CL(%rsp), %xmm0
    movsd QMB1(%rsp), %xmm1
    subsd CR(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL(%rsp)

    movsd QPA1(%rsp), %xmm0
    addsd CL(%rsp), %xmm0
    movsd QMB1(%rsp), %xmm1
    addsd CR(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR(%rsp)

    movsd QPA1(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd QPA2(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd QPA3(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd QPA0(%rsp), %xmm0
    mulsd C_HALF(%rip), %xmm0
    addsd QPA6(%rsp), %xmm0
    movsd %xmm0, EL(%rsp)

    movsd QMB1(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd QMB2(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd QMB3(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd QMB0(%rsp), %xmm0
    mulsd C_HALF(%rip), %xmm0
    addsd QMB6(%rsp), %xmm0
    movsd %xmm0, ER(%rsp)

    movsd QPA0(%rsp), %xmm2
    mulsd QPA1(%rsp), %xmm2
    movsd %xmm2, FL0(%rsp)
    movsd %xmm2, %xmm3
    mulsd QPA1(%rsp), %xmm3
    addsd QPA4(%rsp), %xmm3
    movsd %xmm3, FL1(%rsp)
    movsd %xmm2, %xmm3
    mulsd QPA2(%rsp), %xmm3
    movsd %xmm3, FL2(%rsp)
    movsd %xmm2, %xmm3
    mulsd QPA3(%rsp), %xmm3
    movsd %xmm3, FL3(%rsp)
    movsd EL(%rsp), %xmm3
    addsd QPA4(%rsp), %xmm3
    mulsd QPA1(%rsp), %xmm3
    movsd %xmm3, FL4(%rsp)

    movsd QMB0(%rsp), %xmm2
    mulsd QMB1(%rsp), %xmm2
    movsd %xmm2, FR0(%rsp)
    movsd %xmm2, %xmm3
    mulsd QMB1(%rsp), %xmm3
    addsd QMB4(%rsp), %xmm3
    movsd %xmm3, FR1(%rsp)
    movsd %xmm2, %xmm3
    mulsd QMB2(%rsp), %xmm3
    movsd %xmm3, FR2(%rsp)
    movsd %xmm2, %xmm3
    mulsd QMB3(%rsp), %xmm3
    movsd %xmm3, FR3(%rsp)
    movsd ER(%rsp), %xmm3
    addsd QMB4(%rsp), %xmm3
    mulsd QMB1(%rsp), %xmm3
    movsd %xmm3, FR4(%rsp)

    movsd QPA0(%rsp), %xmm0
    movsd %xmm0, UL0(%rsp)
    movsd QPA0(%rsp), %xmm0
    mulsd QPA1(%rsp), %xmm0
    movsd %xmm0, UL1(%rsp)
    movsd QPA0(%rsp), %xmm0
    mulsd QPA2(%rsp), %xmm0
    movsd %xmm0, UL2(%rsp)
    movsd QPA0(%rsp), %xmm0
    mulsd QPA3(%rsp), %xmm0
    movsd %xmm0, UL3(%rsp)
    movsd EL(%rsp), %xmm0
    movsd %xmm0, UL4(%rsp)

    movsd QMB0(%rsp), %xmm0
    movsd %xmm0, UR0(%rsp)
    movsd QMB0(%rsp), %xmm0
    mulsd QMB1(%rsp), %xmm0
    movsd %xmm0, UR1(%rsp)
    movsd QMB0(%rsp), %xmm0
    mulsd QMB2(%rsp), %xmm0
    movsd %xmm0, UR2(%rsp)
    movsd QMB0(%rsp), %xmm0
    mulsd QMB3(%rsp), %xmm0
    movsd %xmm0, UR3(%rsp)
    movsd ER(%rsp), %xmm0
    movsd %xmm0, UR4(%rsp)

    movsd SR(%rsp), %xmm0
    subsd QMB1(%rsp), %xmm0
    mulsd QMB0(%rsp), %xmm0
    movsd %xmm0, %xmm10
    mulsd QMB1(%rsp), %xmm0

    movsd SL(%rsp), %xmm1
    subsd QPA1(%rsp), %xmm1
    mulsd QPA0(%rsp), %xmm1
    movsd %xmm1, %xmm11
    mulsd QPA1(%rsp), %xmm1

    subsd %xmm1, %xmm0
    addsd QPA4(%rsp), %xmm0
    subsd QMB4(%rsp), %xmm0

    movsd %xmm10, %xmm2
    subsd %xmm11, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, QSTAR(%rsp)

    movsd SL(%rsp), %xmm0
    subsd QPA1(%rsp), %xmm0
    movsd %xmm0, NL(%rsp)
    movsd SR(%rsp), %xmm0
    subsd QMB1(%rsp), %xmm0
    movsd %xmm0, NR(%rsp)
    movsd SL(%rsp), %xmm0
    subsd QSTAR(%rsp), %xmm0
    movsd %xmm0, DL(%rsp)
    movsd SR(%rsp), %xmm0
    subsd QSTAR(%rsp), %xmm0
    movsd %xmm0, DR(%rsp)

    movsd QSTAR(%rsp), %xmm0
    subsd QPA1(%rsp), %xmm0
    mulsd NL(%rsp), %xmm0
    mulsd QPA0(%rsp), %xmm0
    addsd QPA4(%rsp), %xmm0
    movsd %xmm0, PSTAR(%rsp)

    movsd QPA0(%rsp), %xmm0
    mulsd NL(%rsp), %xmm0
    divsd DL(%rsp), %xmm0
    movsd %xmm0, ULS0(%rsp)
    movsd %xmm0, %xmm1
    mulsd QSTAR(%rsp), %xmm1
    movsd %xmm1, ULS1(%rsp)
    movsd %xmm0, %xmm1
    mulsd QPA2(%rsp), %xmm1
    movsd %xmm1, ULS2(%rsp)
    movsd %xmm0, %xmm1
    mulsd QPA3(%rsp), %xmm1
    movsd %xmm1, ULS3(%rsp)

    movsd EL(%rsp), %xmm1
    mulsd NL(%rsp), %xmm1
    movsd PSTAR(%rsp), %xmm2
    mulsd QSTAR(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd QPA4(%rsp), %xmm2
    mulsd QPA1(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DL(%rsp), %xmm1
    movsd %xmm1, ULS4(%rsp)

    movsd QMB0(%rsp), %xmm0
    mulsd NR(%rsp), %xmm0
    divsd DR(%rsp), %xmm0
    movsd %xmm0, URS0(%rsp)
    movsd %xmm0, %xmm1
    mulsd QSTAR(%rsp), %xmm1
    movsd %xmm1, URS1(%rsp)
    movsd %xmm0, %xmm1
    mulsd QMB2(%rsp), %xmm1
    movsd %xmm1, URS2(%rsp)
    movsd %xmm0, %xmm1
    mulsd QMB3(%rsp), %xmm1
    movsd %xmm1, URS3(%rsp)

    movsd ER(%rsp), %xmm1
    mulsd NR(%rsp), %xmm1
    movsd PSTAR(%rsp), %xmm2
    mulsd QSTAR(%rsp), %xmm2
    addsd %xmm2, %xmm1
    movsd QMB4(%rsp), %xmm2
    mulsd QMB1(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd DR(%rsp), %xmm1
    movsd %xmm1, URS4(%rsp)

    mov -8(%r12), %rax
    or 0(%r12), %rax
    mov %rax, %r15

    test %r14, %r14
    jz .Lstd_branch
    test %r15, %r15
    jz .Lstd_branch
    jmp .Lhll_branch

.Lstd_branch:
    movsd SL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lstd_FL
    movsd QSTAR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lstd_Lstar
    movsd SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lstd_Rstar
    jmp .Lstd_FR

.Lstd_FL:
    movsd FL0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd FL1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)
    movsd FL2(%rsp), %xmm0
    movsd %xmm0, FLUX2(%rsp)
    movsd FL3(%rsp), %xmm0
    movsd %xmm0, FLUX3(%rsp)
    movsd FL4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lstd_Lstar:
    movsd SL(%rsp), %xmm5
    movsd ULS0(%rsp), %xmm0
    subsd UL0(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FL0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd ULS1(%rsp), %xmm0
    subsd UL1(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FL1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)
    movsd ULS2(%rsp), %xmm0
    subsd UL2(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FL2(%rsp), %xmm0
    movsd %xmm0, FLUX2(%rsp)
    movsd ULS3(%rsp), %xmm0
    subsd UL3(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FL3(%rsp), %xmm0
    movsd %xmm0, FLUX3(%rsp)
    movsd ULS4(%rsp), %xmm0
    subsd UL4(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FL4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lstd_Rstar:
    movsd SR(%rsp), %xmm5
    movsd URS0(%rsp), %xmm0
    subsd UR0(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FR0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd URS1(%rsp), %xmm0
    subsd UR1(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FR1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)
    movsd URS2(%rsp), %xmm0
    subsd UR2(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FR2(%rsp), %xmm0
    movsd %xmm0, FLUX2(%rsp)
    movsd URS3(%rsp), %xmm0
    subsd UR3(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FR3(%rsp), %xmm0
    movsd %xmm0, FLUX3(%rsp)
    movsd URS4(%rsp), %xmm0
    subsd UR4(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd FR4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lstd_FR:
    movsd FR0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd FR1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)
    movsd FR2(%rsp), %xmm0
    movsd %xmm0, FLUX2(%rsp)
    movsd FR3(%rsp), %xmm0
    movsd %xmm0, FLUX3(%rsp)
    movsd FR4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lhll_branch:
    movsd SL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_FL
    movsd SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhll_FR

    movsd SR(%rsp), %xmm6
    movsd SL(%rsp), %xmm7
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9

    movsd FL0(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd FR0(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    movsd UR0(%rsp), %xmm1
    subsd UL0(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, FLUX0(%rsp)

    movsd FL1(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd FR1(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    movsd UR1(%rsp), %xmm1
    subsd UL1(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, FLUX1(%rsp)

    movsd FL2(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd FR2(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    movsd UR2(%rsp), %xmm1
    subsd UL2(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, FLUX2(%rsp)

    movsd FL3(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd FR3(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    movsd UR3(%rsp), %xmm1
    subsd UL3(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, FLUX3(%rsp)

    movsd FL4(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd FR4(%rsp), %xmm1
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm0
    movsd UR4(%rsp), %xmm1
    subsd UL4(%rsp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lhll_FL:
    movsd FL0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd FL1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)
    movsd FL2(%rsp), %xmm0
    movsd %xmm0, FLUX2(%rsp)
    movsd FL3(%rsp), %xmm0
    movsd %xmm0, FLUX3(%rsp)
    movsd FL4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lhll_FR:
    movsd FR0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd FR1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)
    movsd FR2(%rsp), %xmm0
    movsd %xmm0, FLUX2(%rsp)
    movsd FR3(%rsp), %xmm0
    movsd %xmm0, FLUX3(%rsp)
    movsd FR4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)
    jmp .Lflux_ready

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, FLUX0(%rsp)
    movsd %xmm0, FLUX1(%rsp)
    movsd %xmm0, FLUX2(%rsp)
    movsd %xmm0, FLUX3(%rsp)
    movsd %xmm0, FLUX4(%rsp)

.Lflux_ready:
    movsd -48(%r10), %xmm0
    subsd 8(%r10), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd CVISC(%rsp), %xmm0
    movsd %xmm0, NU(%rsp)

    movsd -56(%r10), %xmm0
    movsd -48(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd -40(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -32(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd C_HALF(%rip), %xmm1
    addsd -8(%r10), %xmm1
    movsd %xmm1, EA(%rsp)

    movsd 0(%r10), %xmm0
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd C_HALF(%rip), %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, EB(%rsp)

    movsd -56(%r10), %xmm0
    subsd 0(%r10), %xmm0
    mulsd NU(%rsp), %xmm0
    addsd FLUX0(%rsp), %xmm0
    movsd %xmm0, FLUX0(%rsp)

    movsd -56(%r10), %xmm0
    mulsd -48(%r10), %xmm0
    movsd 0(%r10), %xmm1
    mulsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd NU(%rsp), %xmm0
    addsd FLUX1(%rsp), %xmm0
    movsd %xmm0, FLUX1(%rsp)

    movsd EA(%rsp), %xmm0
    subsd EB(%rsp), %xmm0
    mulsd NU(%rsp), %xmm0
    addsd FLUX4(%rsp), %xmm0
    movsd %xmm0, FLUX4(%rsp)

    mov %rbx, %rax
    imul $40, %rax
    add %r8, %rax
    movsd FLUX0(%rsp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd FLUX1(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd FLUX2(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd FLUX3(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd FLUX4(%rsp), %xmm0
    movsd %xmm0, 32(%rax)

    inc %rbx
    jmp .Lface_loop

.Lface_done:
    add $FRAMESZ, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

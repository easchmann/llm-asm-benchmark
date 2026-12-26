    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

    .equ PREVP, 0
    .equ QM, 56
    .equ QP, 112
    .equ UL, 168
    .equ UR, 208
    .equ FL, 248
    .equ FR, 288
    .equ K13_12, 328
    .equ K2_6, 336
    .equ K7_6N, 344
    .equ K1_6N, 352
    .equ K5_6, 360
    .equ K11_6, 368
    .equ TINY, 376
    .equ SDENS, 384
    .equ SPRES, 392
    .equ CVISC, 400
    .equ FLAT, 408
    .equ C1, 416
    .equ FRAME, 424

# x - 2*y + z -> xmm5
.macro TT x, y, z
    movapd \y, %xmm7
    mulsd .Ltwo(%rip), %xmm7
    movapd \x, %xmm5
    subsd %xmm7, %xmm5
    addsd \z, %xmm5
.endm

# b = 13/12*t^2 + 0.25*u^2, t=xmm5, u=xmm6
.macro SQ
    mulsd %xmm5, %xmm5
    mulsd K13_12(%rsp), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    addsd %xmm6, %xmm5
.endm

.macro NB r
    movapd %xmm11, %xmm12
    movapd \r, %xmm13
    addsd .Leps(%rip), %xmm13
    divsd %xmm13, %xmm12
    addsd .Lone(%rip), %xmm12
    movapd %xmm12, \r
.endm

.macro WEIGHTS w1, w2, w3
    movapd %xmm8, %xmm5
    mulsd \w1, %xmm5
    movapd %xmm9, %xmm6
    mulsd \w2, %xmm6
    movapd %xmm10, %xmm7
    mulsd \w3, %xmm7
    movapd %xmm5, %xmm11
    addsd %xmm6, %xmm11
    addsd %xmm7, %xmm11
    movsd .Lone(%rip), %xmm12
    divsd %xmm11, %xmm12
.endm

.macro PSUM ka, sa, kb, sb, kc, sc
    movsd \ka, %xmm13
    mulsd \sa, %xmm13
    movsd \kb, %xmm14
    mulsd \sb, %xmm14
    addsd %xmm14, %xmm13
    movsd \kc, %xmm14
    mulsd \sc, %xmm14
    addsd %xmm14, %xmm13
.endm

.macro BLEND
    movsd FLAT(%rsp), %xmm13
    mulsd %xmm13, %xmm5
    movsd .Lone(%rip), %xmm14
    subsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm5
.endm

.macro CHK x
    movapd %xmm6, %xmm7
    ucomisd \x, %xmm7
    jbe 1f
    ucomisd %xmm15, \x
    ja .Lzerof
1:
.endm

.macro STATE sb, ub, fb, r, u, p
    movsd \sb+16(%rsp), %xmm6
    movsd \sb+24(%rsp), %xmm7
    movapd \u, %xmm10
    mulsd \u, %xmm10
    movapd %xmm6, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm10
    movapd %xmm7, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd .Lhalf(%rip), %xmm11
    mulsd \r, %xmm11
    mulsd %xmm10, %xmm11
    addsd \sb+48(%rsp), %xmm11
    movsd \r, \ub(%rsp)
    movapd \r, %xmm12
    mulsd \u, %xmm12
    movsd %xmm12, \ub+8(%rsp)
    movapd \r, %xmm12
    mulsd %xmm6, %xmm12
    movsd %xmm12, \ub+16(%rsp)
    movapd \r, %xmm12
    mulsd %xmm7, %xmm12
    movsd %xmm12, \ub+24(%rsp)
    movsd %xmm11, \ub+32(%rsp)
    movapd \r, %xmm12
    mulsd \u, %xmm12
    movsd %xmm12, \fb(%rsp)
    movapd %xmm12, %xmm13
    mulsd \u, %xmm13
    addsd \p, %xmm13
    movsd %xmm13, \fb+8(%rsp)
    movapd %xmm12, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm13, \fb+16(%rsp)
    mulsd %xmm7, %xmm12
    movsd %xmm12, \fb+24(%rsp)
    movapd %xmm11, %xmm13
    addsd \p, %xmm13
    mulsd \u, %xmm13
    movsd %xmm13, \fb+32(%rsp)
.endm

.macro COPY src
    movsd \src(%rsp), %xmm12
    movsd %xmm12, (%r8)
    movsd \src+8(%rsp), %xmm12
    movsd %xmm12, 8(%r8)
    movsd \src+16(%rsp), %xmm12
    movsd %xmm12, 16(%r8)
    movsd \src+24(%rsp), %xmm12
    movsd %xmm12, 24(%r8)
    movsd \src+32(%rsp), %xmm12
    movsd %xmm12, 32(%r8)
.endm

.macro FIN reg, v
    movapd \reg, %xmm9
    subsd 8*\v(%rax), %xmm9
    mulsd %xmm6, %xmm9
    addsd 8*\v(%rdx), %xmm9
    movsd %xmm9, 8*\v(%r8)
.endm

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME, %rsp
    mov %rdi, %r13
    mov %rsi, %r14
    mov %rdx, %r15
    mov %rcx, %rbp
    mov %r8, %rbx
    movsd %xmm0, TINY(%rsp)
    movsd %xmm1, SDENS(%rsp)
    movsd %xmm2, SPRES(%rsp)
    movsd %xmm3, CVISC(%rsp)
    movsd .Ln13(%rip), %xmm0
    divsd .Ln12(%rip), %xmm0
    movsd %xmm0, K13_12(%rsp)
    movsd .Ltwo(%rip), %xmm0
    divsd .Ln6(%rip), %xmm0
    movsd %xmm0, K2_6(%rsp)
    movsd .Lm7(%rip), %xmm0
    divsd .Ln6(%rip), %xmm0
    movsd %xmm0, K7_6N(%rsp)
    movsd .Lm1(%rip), %xmm0
    divsd .Ln6(%rip), %xmm0
    movsd %xmm0, K1_6N(%rsp)
    movsd .Ln5(%rip), %xmm0
    divsd .Ln6(%rip), %xmm0
    movsd %xmm0, K5_6(%rsp)
    movsd .Ln11(%rip), %xmm0
    divsd .Ln6(%rip), %xmm0
    movsd %xmm0, K11_6(%rsp)
    movsd .L085(%rip), %xmm0
    subsd .L075(%rip), %xmm0
    movsd %xmm0, C1(%rsp)
    mov $-1, %r12

.Lloop:
    lea 4(%r12), %rax
    imul $56, %rax, %rax
    lea (%r14,%rax), %r9

    # flattening
    movsd .Lone(%rip), %xmm15
    lea -56(%r9), %r10
    mov $3, %r11d
.Lflat:
    movsd 88(%r10), %xmm0
    subsd -24(%r10), %xmm0
    andpd .Lmask(%rip), %xmm0
    movsd 144(%r10), %xmm1
    subsd -80(%r10), %xmm1
    andpd .Lmask(%rip), %xmm1
    maxsd .L1e99(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd 40(%r10), %xmm3
    mulsd 32(%r10), %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd .L085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd C1(%rsp), %xmm5
    minsd .Lone(%rip), %xmm5
    maxsd .Lzero(%rip), %xmm5
    movsd 64(%r10), %xmm6
    ucomisd -48(%r10), %xmm6
    jae .Lfelse
    movsd .L075(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd .Lhalf(%rip), %xmm7
    minsd .Lone(%rip), %xmm7
    maxsd %xmm7, %xmm5
    jmp .Lfmin
.Lfelse:
    movsd .Lone(%rip), %xmm5
.Lfmin:
    minsd %xmm5, %xmm15
    add $56, %r10
    dec %r11d
    jnz .Lflat
    movsd %xmm15, FLAT(%rsp)

    # reconstruct
    xor %r11d, %r11d
.Lrec:
    movsd -112(%r9,%r11), %xmm0
    movsd -56(%r9,%r11), %xmm1
    movsd (%r9,%r11), %xmm2
    movsd 56(%r9,%r11), %xmm3
    movsd 112(%r9,%r11), %xmm4
    # b1
    TT %xmm0, %xmm1, %xmm2
    movapd %xmm1, %xmm7
    mulsd .Lfour(%rip), %xmm7
    movapd %xmm0, %xmm6
    subsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd .Lthree(%rip), %xmm7
    addsd %xmm7, %xmm6
    SQ
    movapd %xmm5, %xmm8
    # b2
    TT %xmm1, %xmm2, %xmm3
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    SQ
    movapd %xmm5, %xmm9
    # b3
    TT %xmm2, %xmm3, %xmm4
    movapd %xmm2, %xmm6
    mulsd .Lthree(%rip), %xmm6
    movapd %xmm3, %xmm7
    mulsd .Lfour(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    SQ
    movapd %xmm5, %xmm10
    movapd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .Lmask(%rip), %xmm11
    NB %xmm8
    NB %xmm9
    NB %xmm10
    # up
    WEIGHTS .L01(%rip), .L06(%rip), .L03(%rip)
    PSUM K2_6(%rsp), %xmm0, K7_6N(%rsp), %xmm1, K11_6(%rsp), %xmm2
    mulsd %xmm12, %xmm5
    mulsd %xmm13, %xmm5
    PSUM K1_6N(%rsp), %xmm1, K5_6(%rsp), %xmm2, K2_6(%rsp), %xmm3
    mulsd %xmm12, %xmm6
    mulsd %xmm13, %xmm6
    PSUM K2_6(%rsp), %xmm2, K5_6(%rsp), %xmm3, K1_6N(%rsp), %xmm4
    mulsd %xmm12, %xmm7
    mulsd %xmm13, %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    BLEND
    movapd %xmm5, %xmm15
    # um
    WEIGHTS .L03(%rip), .L06(%rip), .L01(%rip)
    PSUM K1_6N(%rsp), %xmm0, K5_6(%rsp), %xmm1, K2_6(%rsp), %xmm2
    mulsd %xmm12, %xmm5
    mulsd %xmm13, %xmm5
    PSUM K2_6(%rsp), %xmm1, K5_6(%rsp), %xmm2, K1_6N(%rsp), %xmm3
    mulsd %xmm12, %xmm6
    mulsd %xmm13, %xmm6
    PSUM K11_6(%rsp), %xmm2, K7_6N(%rsp), %xmm3, K2_6(%rsp), %xmm4
    mulsd %xmm12, %xmm7
    mulsd %xmm13, %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    BLEND
    # monotonicity
    movapd %xmm15, %xmm6
    subsd %xmm2, %xmm6
    movapd %xmm2, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    ja .Lkeep
    movapd %xmm2, %xmm15
    movapd %xmm2, %xmm5
.Lkeep:
    movsd %xmm15, QP(%rsp,%r11)
    movsd %xmm5, QM(%rsp,%r11)
    add $8, %r11
    cmp $56, %r11
    jb .Lrec

    movsd QP(%rsp), %xmm0
    maxsd SDENS(%rsp), %xmm0
    movsd %xmm0, QP(%rsp)
    movsd QP+32(%rsp), %xmm0
    maxsd SPRES(%rsp), %xmm0
    movsd %xmm0, QP+32(%rsp)
    movsd QM(%rsp), %xmm0
    maxsd SDENS(%rsp), %xmm0
    movsd %xmm0, QM(%rsp)
    movsd QM+32(%rsp), %xmm0
    maxsd SPRES(%rsp), %xmm0
    movsd %xmm0, QM+32(%rsp)

    test %r12, %r12
    js .Lupdate

    # face flux
    lea (%r12,%r12,4), %rax
    lea (%rbx,%rax,8), %r8
    xor %r10d, %r10d
    test %rbp, %rbp
    jz .Lh1
    cmpq $0, (%r15,%r12,8)
    jne .Lh2
    cmpq $0, 8(%r15,%r12,8)
    je .Lh1
.Lh2:
    mov $1, %r10d
.Lh1:
    xorpd %xmm15, %xmm15
    movsd PREVP(%rsp), %xmm0
    movsd PREVP+8(%rsp), %xmm1
    movsd PREVP+32(%rsp), %xmm2
    movsd QM(%rsp), %xmm3
    movsd QM+8(%rsp), %xmm4
    movsd QM+32(%rsp), %xmm5
    movsd TINY(%rsp), %xmm6
    CHK %xmm0
    CHK %xmm3
    CHK %xmm2
    CHK %xmm5
    movsd PREVP+40(%rsp), %xmm10
    mulsd %xmm2, %xmm10
    divsd %xmm0, %xmm10
    sqrtsd %xmm10, %xmm10
    movsd QM+40(%rsp), %xmm11
    mulsd %xmm5, %xmm11
    divsd %xmm3, %xmm11
    sqrtsd %xmm11, %xmm11
    movapd %xmm1, %xmm8
    subsd %xmm10, %xmm8
    movapd %xmm4, %xmm12
    subsd %xmm11, %xmm12
    minsd %xmm12, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm10, %xmm9
    movapd %xmm4, %xmm12
    addsd %xmm11, %xmm12
    maxsd %xmm12, %xmm9
    STATE PREVP, UL, FL, %xmm0, %xmm1, %xmm2
    STATE QM, UR, FR, %xmm3, %xmm4, %xmm5
    test %r10, %r10
    jnz .Lhll

    ucomisd %xmm15, %xmm8
    jae .LcopyFL
    movapd %xmm9, %xmm10
    subsd %xmm4, %xmm10          # nR
    movapd %xmm8, %xmm11
    subsd %xmm1, %xmm11          # nL
    movapd %xmm3, %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movapd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm11, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm2, %xmm12
    subsd %xmm5, %xmm12
    movapd %xmm3, %xmm13
    mulsd %xmm10, %xmm13
    movapd %xmm0, %xmm14
    mulsd %xmm11, %xmm14
    subsd %xmm14, %xmm13
    divsd %xmm13, %xmm12         # qs
    movapd %xmm8, %xmm13
    subsd %xmm12, %xmm13         # dL
    movapd %xmm9, %xmm14
    subsd %xmm12, %xmm14         # dR
    movapd %xmm0, %xmm7
    mulsd %xmm11, %xmm7
    movapd %xmm12, %xmm6
    subsd %xmm1, %xmm6
    mulsd %xmm6, %xmm7
    addsd %xmm2, %xmm7           # ps
    ucomisd %xmm15, %xmm12
    jae .Lcase1
    ucomisd %xmm15, %xmm9
    jae .Lcase2
    jmp .LcopyFR
.Lcase1:
    movapd %xmm11, %xmm10
    movapd %xmm13, %xmm11
    movapd %xmm2, %xmm13
    movapd %xmm1, %xmm14
    movapd %xmm8, %xmm6
    lea UL(%rsp), %rax
    lea FL(%rsp), %rdx
    jmp .Lcommon
.Lcase2:
    movapd %xmm14, %xmm11
    movapd %xmm5, %xmm13
    movapd %xmm4, %xmm14
    movapd %xmm9, %xmm6
    lea UR(%rsp), %rax
    lea FR(%rsp), %rdx
.Lcommon:
    movsd (%rax), %xmm0
    mulsd %xmm10, %xmm0
    divsd %xmm11, %xmm0
    movapd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    movsd 16(%rax), %xmm2
    mulsd %xmm10, %xmm2
    divsd %xmm11, %xmm2
    movsd 24(%rax), %xmm3
    mulsd %xmm10, %xmm3
    divsd %xmm11, %xmm3
    movsd 32(%rax), %xmm4
    mulsd %xmm10, %xmm4
    divsd %xmm11, %xmm4
    movapd %xmm7, %xmm5
    mulsd %xmm12, %xmm5
    movapd %xmm13, %xmm8
    mulsd %xmm14, %xmm8
    subsd %xmm8, %xmm5
    divsd %xmm11, %xmm5
    addsd %xmm5, %xmm4
    FIN %xmm0, 0
    FIN %xmm1, 1
    FIN %xmm2, 2
    FIN %xmm3, 3
    FIN %xmm4, 4
    jmp .Lvisc

.Lhll:
    ucomisd %xmm15, %xmm8
    ja .LcopyFL
    movapd %xmm15, %xmm6
    ucomisd %xmm9, %xmm6
    ja .LcopyFR
    movapd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movapd %xmm9, %xmm11
    subsd %xmm8, %xmm11
    xor %r11d, %r11d
.Lhl:
    movapd %xmm9, %xmm12
    mulsd FL(%rsp,%r11), %xmm12
    movapd %xmm8, %xmm13
    mulsd FR(%rsp,%r11), %xmm13
    subsd %xmm13, %xmm12
    movsd UR(%rsp,%r11), %xmm13
    subsd UL(%rsp,%r11), %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    divsd %xmm11, %xmm12
    movsd %xmm12, (%r8,%r11)
    add $8, %r11
    cmp $40, %r11
    jb .Lhl
    jmp .Lvisc

.LcopyFL:
    COPY FL
    jmp .Lvisc
.LcopyFR:
    COPY FR
    jmp .Lvisc
.Lzerof:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)

.Lvisc:
    xorpd %xmm15, %xmm15
    movsd -48(%r9), %xmm1
    subsd 8(%r9), %xmm1
    maxsd %xmm15, %xmm1
    mulsd CVISC(%rsp), %xmm1
    movsd -56(%r9), %xmm2
    subsd (%r9), %xmm2
    mulsd %xmm1, %xmm2
    addsd (%r8), %xmm2
    movsd %xmm2, (%r8)
    movsd -56(%r9), %xmm2
    mulsd -48(%r9), %xmm2
    movsd (%r9), %xmm3
    mulsd 8(%r9), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 8(%r8), %xmm2
    movsd %xmm2, 8(%r8)
    movsd -56(%r9), %xmm2
    mulsd -40(%r9), %xmm2
    movsd (%r9), %xmm3
    mulsd 16(%r9), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 16(%r8), %xmm2
    movsd %xmm2, 16(%r8)
    movsd -56(%r9), %xmm2
    mulsd -32(%r9), %xmm2
    movsd (%r9), %xmm3
    mulsd 24(%r9), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 24(%r8), %xmm2
    movsd %xmm2, 24(%r8)
    # ea
    movsd -48(%r9), %xmm2
    mulsd %xmm2, %xmm2
    movsd -40(%r9), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -32(%r9), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd .Lhalf(%rip), %xmm3
    mulsd -56(%r9), %xmm3
    mulsd %xmm2, %xmm3
    addsd -8(%r9), %xmm3
    # eb
    movsd 8(%r9), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%r9), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd 24(%r9), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd .Lhalf(%rip), %xmm4
    mulsd (%r9), %xmm4
    mulsd %xmm2, %xmm4
    addsd 48(%r9), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3
    addsd 32(%r8), %xmm3
    movsd %xmm3, 32(%r8)

.Lupdate:
    .irp off,0,8,16,24,32,40,48
    mov QP+\off(%rsp), %rax
    mov %rax, PREVP+\off(%rsp)
    .endr
    inc %r12
    cmp %r13, %r12
    jle .Lloop

    add $FRAME, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
.Lmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .balign 8
.Lone:    .double 1.0
.Lzero:   .double 0.0
.Lhalf:   .double 0.5
.Lquarter:.double 0.25
.Ltwo:    .double 2.0
.Lthree:  .double 3.0
.Lfour:   .double 4.0
.L01:     .double 0.1
.L06:     .double 0.6
.L03:     .double 0.3
.Leps:    .double 1e-36
.L1e99:   .double 1e-99
.L085:    .double 0.85
.L075:    .double 0.75
.Ln13:    .double 13.0
.Ln12:    .double 12.0
.Ln6:     .double 6.0
.Lm7:     .double -7.0
.Lm1:     .double -1.0
.Ln5:     .double 5.0
.Ln11:    .double 11.0

    .section .note.GNU-stack,"",@progbits

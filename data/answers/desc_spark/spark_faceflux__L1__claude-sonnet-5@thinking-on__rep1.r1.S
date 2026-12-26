/* spark_faceflux: x86-64 SysV AT&T-syntax implementation */
.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
c_1:
    .double 1.0
c_half:
    .double 0.5
c_2:
    .double 2.0
c_3:
    .double 3.0
c_4:
    .double 4.0
c_5:
    .double 5.0
c_7:
    .double 7.0
c_11:
    .double 11.0
c_085:
    .double 0.85
c_075:
    .double 0.75
c_10:
    .double 10.0
c_13_12:
    .double 1.0833333333333333
c_1_4:
    .double 0.25
c_1_6:
    .double 0.16666666666666666
c_0_1:
    .double 0.1
c_0_3:
    .double 0.3
c_0_6:
    .double 0.6
c_1e36:
    .double 1e-36
c_1e99:
    .double 1e-99

.text

.equ OFF_TINY,       0
.equ OFF_SMALLDENS,  8
.equ OFF_SMALLPRES,  16
.equ OFF_CVISC,      24
.equ OFF_N,          32
.equ OFF_HYBRID,     40
.equ OFF_SL,         48
.equ OFF_SR,         56
.equ OFF_EL,         64
.equ OFF_ER,         72
.equ OFF_F,          80
.equ OFF_FL,         120
.equ OFF_FR,         160
.equ OFF_UL,         200
.equ OFF_UR,         240
.equ OFF_QS,         280
.equ OFF_PS,         288
.equ OFF_S,          296
.equ FRAME_SIZE,     320

/* ---------------- macros ---------------- */

.macro FLATBLOCK D_PJM1, D_PJP1, D_PJM2, D_PJP2, D_PJ, D_GAMMA, D_UJM1, D_UJP1
    movsd \D_PJP1(%rsi), %xmm0
    movsd \D_PJM1(%rsi), %xmm1
    subsd %xmm1, %xmm0
    andpd abs_mask(%rip), %xmm0
    movsd \D_PJP2(%rsi), %xmm2
    movsd \D_PJM2(%rsi), %xmm3
    subsd %xmm3, %xmm2
    andpd abs_mask(%rip), %xmm2
    movsd c_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    movsd \D_GAMMA(%rsi), %xmm4
    movsd \D_PJ(%rsi), %xmm5
    mulsd %xmm5, %xmm4
    movsd %xmm0, %xmm6
    divsd %xmm4, %xmm6
    movsd c_085(%rip), %xmm7
    subsd %xmm1, %xmm7
    mulsd c_10(%rip), %xmm7
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm7
    movsd c_1(%rip), %xmm1
    minsd %xmm1, %xmm7
    movsd \D_UJP1(%rsi), %xmm0
    movsd \D_UJM1(%rsi), %xmm1
    comisd %xmm1, %xmm0
    jb 1f
    movsd c_1(%rip), %xmm7
    jmp 2f
1:
    movsd c_075(%rip), %xmm2
    subsd %xmm6, %xmm2
    mulsd c_2(%rip), %xmm2
    pxor %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd c_1(%rip), %xmm3
    minsd %xmm3, %xmm2
    maxsd %xmm2, %xmm7
2:
    minsd %xmm7, %xmm8
.endm

.macro WENOFACE KOFF
    movsd \KOFF-112(%rsi), %xmm0
    movsd \KOFF-56(%rsi), %xmm1
    movsd \KOFF(%rsi), %xmm2
    movsd \KOFF+56(%rsi), %xmm3
    movsd \KOFF+112(%rsi), %xmm4

    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm1, %xmm5
    mulsd c_4(%rip), %xmm5
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd c_3(%rip), %xmm5
    addsd %xmm5, %xmm7
    mulsd %xmm6, %xmm6
    mulsd c_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd c_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm11

    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm6, %xmm6
    mulsd c_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd c_1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm12

    movsd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm2, %xmm5
    mulsd c_3(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd c_4(%rip), %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm6, %xmm6
    mulsd c_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm5
    mulsd c_1_4(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, %xmm13

    movsd %xmm11, %xmm14
    subsd %xmm13, %xmm14
    andpd abs_mask(%rip), %xmm14

    movsd %xmm11, %xmm5
    addsd c_1e36(%rip), %xmm5
    movsd %xmm14, %xmm15
    divsd %xmm5, %xmm15
    addsd c_1(%rip), %xmm15
    movsd %xmm15, %xmm11

    movsd %xmm12, %xmm5
    addsd c_1e36(%rip), %xmm5
    movsd %xmm14, %xmm15
    divsd %xmm5, %xmm15
    addsd c_1(%rip), %xmm15
    movsd %xmm15, %xmm12

    movsd %xmm13, %xmm5
    addsd c_1e36(%rip), %xmm5
    movsd %xmm14, %xmm15
    divsd %xmm5, %xmm15
    addsd c_1(%rip), %xmm15
    movsd %xmm15, %xmm13

    movsd %xmm11, %xmm5
    mulsd c_0_1(%rip), %xmm5
    movsd %xmm12, %xmm6
    mulsd c_0_6(%rip), %xmm6
    movsd %xmm13, %xmm7
    mulsd c_0_3(%rip), %xmm7
    movsd %xmm5, %xmm15
    addsd %xmm6, %xmm15
    addsd %xmm7, %xmm15
    divsd %xmm15, %xmm5
    divsd %xmm15, %xmm6
    divsd %xmm15, %xmm7

    movsd %xmm0, %xmm8
    mulsd c_2(%rip), %xmm8
    movsd %xmm1, %xmm14
    mulsd c_7(%rip), %xmm14
    subsd %xmm14, %xmm8
    movsd %xmm2, %xmm14
    mulsd c_11(%rip), %xmm14
    addsd %xmm14, %xmm8
    mulsd c_1_6(%rip), %xmm8
    mulsd %xmm5, %xmm8

    movsd %xmm2, %xmm14
    mulsd c_5(%rip), %xmm14
    movsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    subsd %xmm1, %xmm14
    mulsd c_1_6(%rip), %xmm14
    mulsd %xmm6, %xmm14
    addsd %xmm14, %xmm8

    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    movsd %xmm3, %xmm15
    mulsd c_5(%rip), %xmm15
    addsd %xmm15, %xmm14
    subsd %xmm4, %xmm14
    mulsd c_1_6(%rip), %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm14, %xmm8

    movsd %xmm11, %xmm5
    mulsd c_0_3(%rip), %xmm5
    movsd %xmm12, %xmm6
    mulsd c_0_6(%rip), %xmm6
    movsd %xmm13, %xmm7
    mulsd c_0_1(%rip), %xmm7
    movsd %xmm5, %xmm15
    addsd %xmm6, %xmm15
    addsd %xmm7, %xmm15
    divsd %xmm15, %xmm5
    divsd %xmm15, %xmm6
    divsd %xmm15, %xmm7

    movsd %xmm1, %xmm11
    mulsd c_5(%rip), %xmm11
    movsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    subsd %xmm0, %xmm11
    mulsd c_1_6(%rip), %xmm11
    mulsd %xmm5, %xmm11

    movsd %xmm1, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm2, %xmm13
    mulsd c_5(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm3, %xmm12
    mulsd c_1_6(%rip), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm11

    movsd %xmm2, %xmm12
    mulsd c_11(%rip), %xmm12
    movsd %xmm3, %xmm13
    mulsd c_7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm4, %xmm13
    addsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    mulsd c_1_6(%rip), %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm11

    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12

    movsd %xmm11, %xmm13
    mulsd %xmm9, %xmm13
    movsd %xmm2, %xmm14
    mulsd %xmm10, %xmm14
    addsd %xmm14, %xmm13

    movsd %xmm12, %xmm14
    subsd %xmm2, %xmm14
    movsd %xmm2, %xmm15
    subsd %xmm13, %xmm15
    mulsd %xmm15, %xmm14
    pxor %xmm15, %xmm15
    comisd %xmm15, %xmm14
    ja 9f
    movsd %xmm2, %xmm12
    movsd %xmm2, %xmm13
9:
    movsd %xmm12, \KOFF(%rdx)
    movsd %xmm13, \KOFF(%rax)
.endm

.macro COMPUTE_UF PTR, EOFF, UOFF, FOFF
    movsd (\PTR), %xmm0
    movsd 8(\PTR), %xmm1
    movsd 16(\PTR), %xmm2
    movsd 24(\PTR), %xmm3
    movsd 32(\PTR), %xmm4
    movsd \EOFF(%rbp), %xmm5

    movsd %xmm0, \UOFF(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, \UOFF+8(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, \UOFF+16(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, \UOFF+24(%rbp)
    movsd %xmm5, \UOFF+32(%rbp)

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, \FOFF(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, \FOFF+8(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, \FOFF+16(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, \FOFF+24(%rbp)
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, \FOFF+32(%rbp)
.endm

.macro COPY5 SRC, DST
    movsd \SRC(%rbp), %xmm0
    movsd %xmm0, \DST(%rbp)
    movsd \SRC+8(%rbp), %xmm0
    movsd %xmm0, \DST+8(%rbp)
    movsd \SRC+16(%rbp), %xmm0
    movsd %xmm0, \DST+16(%rbp)
    movsd \SRC+24(%rbp), %xmm0
    movsd %xmm0, \DST+24(%rbp)
    movsd \SRC+32(%rbp), %xmm0
    movsd %xmm0, \DST+32(%rbp)
.endm

.macro HLLV OFF
    movsd OFF_FL+\OFF(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    movsd OFF_FR+\OFF(%rbp), %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4
    movsd OFF_UR+\OFF(%rbp), %xmm6
    movsd OFF_UL+\OFF(%rbp), %xmm7
    subsd %xmm7, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, OFF_F+\OFF(%rbp)
.endm

.macro TINYCHECK VAL
    comisd %xmm13, \VAL
    jbe .Ltiny_skip_\@
    comisd %xmm15, \VAL
    jae .Ltiny_skip_\@
    jmp .Lf_zero_flux
.Ltiny_skip_\@:
.endm

.macro HLLC_FINISH
    movsd OFF_S(%rbp), %xmm6
    movsd OFF_QS(%rbp), %xmm7
    movsd OFF_PS(%rbp), %xmm8
    movsd %xmm6, %xmm9
    subsd %xmm7, %xmm9
    movsd %xmm6, %xmm10
    subsd 8(%r8), %xmm10
    movsd (%r8), %xmm11
    mulsd %xmm10, %xmm11
    divsd %xmm9, %xmm11

    movsd (%r8), %xmm0
    movsd %xmm11, %xmm1
    subsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd (%r13), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, OFF_F(%rbp)

    movsd %xmm11, %xmm0
    mulsd %xmm7, %xmm0
    movsd (%r8), %xmm1
    mulsd 8(%r8), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0
    movsd 8(%r13), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, OFF_F+8(%rbp)

    movsd 16(%r8), %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm6, %xmm1
    movsd 16(%r13), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, OFF_F+16(%rbp)

    movsd 24(%r8), %xmm0
    movsd %xmm11, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8), %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm6, %xmm1
    movsd 24(%r13), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, OFF_F+24(%rbp)

    movsd (%rdx), %xmm0
    mulsd %xmm10, %xmm0
    divsd %xmm9, %xmm0
    movsd %xmm8, %xmm1
    mulsd %xmm7, %xmm1
    movsd 32(%r8), %xmm2
    mulsd 8(%r8), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd (%rdx), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm6, %xmm0
    movsd 32(%r13), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, OFF_F+32(%rbp)
.endm

/* ---------------- function ---------------- */

.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rsi, %r13
    mov %rdx, %r14
    mov %r8, %r15

    sub $FRAME_SIZE, %rsp
    mov %rsp, %rbp

    movsd %xmm0, OFF_TINY(%rbp)
    movsd %xmm1, OFF_SMALLDENS(%rbp)
    movsd %xmm2, OFF_SMALLPRES(%rbp)
    movsd %xmm3, OFF_CVISC(%rbp)
    mov %rdi, OFF_N(%rbp)
    mov %rcx, OFF_HYBRID(%rbp)

    mov %rdi, %rax
    add $2, %rax
    mov %rax, %rcx
    shl $3, %rcx
    mov %rax, %rdx
    imul $56, %rdx
    mov %rdx, %rsi
    add %rsi, %rsi
    add %rcx, %rsi
    add $15, %rsi
    and $-16, %rsi
    sub %rsi, %rsp
    mov %rsp, %r9
    lea (%r9,%rcx), %r10
    lea (%r10,%rdx), %r11

    /* -------- phase 1: flatten -------- */
    mov OFF_N(%rbp), %r8
    add $2, %r8
    lea 168(%r13), %rsi
    mov %r9, %rdi
.Lflat_top:
    test %r8, %r8
    jz .Lflat_end
    movsd c_1(%rip), %xmm8
    FLATBLOCK -80, 32, -136, 88, -24, -16, -104, 8
    FLATBLOCK -24, 88, -80, 144, 32, 40, -48, 64
    FLATBLOCK 32, 144, -24, 200, 88, 96, 8, 120
    movsd %xmm8, (%rdi)
    add $56, %rsi
    add $8, %rdi
    dec %r8
    jmp .Lflat_top
.Lflat_end:

    /* -------- phase 2: face states -------- */
    mov OFF_N(%rbp), %r8
    add $2, %r8
    lea 168(%r13), %rsi
    mov %r9, %rdi
    mov %r10, %rax
    mov %r11, %rdx
.Lface2_top:
    test %r8, %r8
    jz .Lface2_end
    movsd (%rdi), %xmm9
    movsd c_1(%rip), %xmm10
    subsd %xmm9, %xmm10
    WENOFACE 0
    WENOFACE 8
    WENOFACE 16
    WENOFACE 24
    WENOFACE 32
    WENOFACE 40
    WENOFACE 48
    movsd (%rdx), %xmm0
    movsd OFF_SMALLDENS(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rdx)
    movsd (%rax), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rdx), %xmm0
    movsd OFF_SMALLPRES(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rdx)
    movsd 32(%rax), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    add $56, %rsi
    add $8, %rdi
    add $56, %rax
    add $56, %rdx
    dec %r8
    jmp .Lface2_top
.Lface2_end:

    /* -------- phase 3/4: riemann flux + viscosity -------- */
    mov OFF_N(%rbp), %rcx
    inc %rcx
    mov OFF_HYBRID(%rbp), %rbx
    pxor %xmm13, %xmm13
    movsd OFF_CVISC(%rbp), %xmm14
    movsd OFF_TINY(%rbp), %xmm15
    add $56, %r10
    lea 168(%r13), %r12

.Lface3_top:
    test %rcx, %rcx
    jz .Lface3_end

    movsd (%r11), %xmm0
    movsd (%r10), %xmm1
    movsd 32(%r11), %xmm2
    movsd 32(%r10), %xmm3
    TINYCHECK %xmm0
    TINYCHECK %xmm1
    TINYCHECK %xmm2
    TINYCHECK %xmm3
    jmp .Lf_main
.Lf_zero_flux:
    pxor %xmm0, %xmm0
    movsd %xmm0, OFF_F(%rbp)
    movsd %xmm0, OFF_F+8(%rbp)
    movsd %xmm0, OFF_F+16(%rbp)
    movsd %xmm0, OFF_F+24(%rbp)
    movsd %xmm0, OFF_F+32(%rbp)
    jmp .Lf_have_F
.Lf_main:
    movsd 40(%r11), %xmm0
    mulsd 32(%r11), %xmm0
    divsd (%r11), %xmm0
    sqrtsd %xmm0, %xmm0

    movsd 40(%r10), %xmm1
    mulsd 32(%r10), %xmm1
    divsd (%r10), %xmm1
    sqrtsd %xmm1, %xmm1

    movsd 8(%r11), %xmm2
    subsd %xmm0, %xmm2
    movsd 8(%r10), %xmm3
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, OFF_SL(%rbp)

    movsd 8(%r11), %xmm4
    addsd %xmm0, %xmm4
    movsd 8(%r10), %xmm5
    addsd %xmm1, %xmm5
    maxsd %xmm5, %xmm4
    movsd %xmm4, OFF_SR(%rbp)

    movsd 8(%r11), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r11), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r11), %xmm0
    mulsd c_half(%rip), %xmm0
    addsd 48(%r11), %xmm0
    movsd %xmm0, OFF_EL(%rbp)

    movsd 8(%r10), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%r10), %xmm0
    mulsd c_half(%rip), %xmm0
    addsd 48(%r10), %xmm0
    movsd %xmm0, OFF_ER(%rbp)

    COMPUTE_UF %r11, OFF_EL, OFF_UL, OFF_FL
    COMPUTE_UF %r10, OFF_ER, OFF_UR, OFF_FR

    test %rbx, %rbx
    jz .Lf_no_hybrid
    mov (%r14), %rax
    mov 8(%r14), %rdx
    or %rdx, %rax
    jz .Lf_no_hybrid
    jmp .Lf_hll
.Lf_no_hybrid:
    movsd OFF_SL(%rbp), %xmm0
    comisd %xmm13, %xmm0
    jae .Lf_useFL
    jmp .Lf_hllc
.Lf_useFL:
    COPY5 OFF_FL, OFF_F
    jmp .Lf_have_F
.Lf_hll:
    movsd OFF_SL(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lf_hll_useFL
    movsd OFF_SR(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lf_hll_useFR
    movsd OFF_SR(%rbp), %xmm0
    movsd OFF_SL(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    HLLV 0
    HLLV 8
    HLLV 16
    HLLV 24
    HLLV 32
    jmp .Lf_have_F
.Lf_hll_useFL:
    COPY5 OFF_FL, OFF_F
    jmp .Lf_have_F
.Lf_hll_useFR:
    COPY5 OFF_FR, OFF_F
    jmp .Lf_have_F
.Lf_hllc:
    movsd 8(%r10), %xmm0
    movsd OFF_SR(%rbp), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    movsd (%r10), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm2, %xmm6

    movsd 8(%r11), %xmm0
    movsd OFF_SL(%rbp), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    movsd (%r11), %xmm3
    movsd %xmm3, %xmm7
    mulsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    mulsd %xmm2, %xmm3

    subsd %xmm7, %xmm5
    movsd 32(%r11), %xmm8
    addsd %xmm8, %xmm5
    movsd 32(%r10), %xmm9
    subsd %xmm9, %xmm5

    subsd %xmm3, %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, OFF_QS(%rbp)

    subsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm8, %xmm5
    movsd %xmm5, OFF_PS(%rbp)

    movsd OFF_QS(%rbp), %xmm0
    comisd %xmm13, %xmm0
    jae .Lf_hllc_useL
    movsd OFF_SR(%rbp), %xmm1
    comisd %xmm13, %xmm1
    jae .Lf_hllc_useR
    COPY5 OFF_FR, OFF_F
    jmp .Lf_have_F
.Lf_hllc_useL:
    movsd OFF_SL(%rbp), %xmm0
    movsd %xmm0, OFF_S(%rbp)
    mov %r11, %r8
    lea OFF_FL(%rbp), %r13
    lea OFF_EL(%rbp), %rdx
    HLLC_FINISH
    jmp .Lf_have_F
.Lf_hllc_useR:
    movsd OFF_SR(%rbp), %xmm0
    movsd %xmm0, OFF_S(%rbp)
    mov %r10, %r8
    lea OFF_FR(%rbp), %r13
    lea OFF_ER(%rbp), %rdx
    HLLC_FINISH
    jmp .Lf_have_F

.Lf_have_F:
    movsd 8(%r12), %xmm0
    movsd 64(%r12), %xmm1
    subsd %xmm1, %xmm0
    maxsd %xmm13, %xmm0
    mulsd %xmm14, %xmm0

    movsd (%r12), %xmm2
    movsd 8(%r12), %xmm3
    movsd 16(%r12), %xmm4
    movsd 24(%r12), %xmm5
    movsd 48(%r12), %xmm6
    movsd 56(%r12), %xmm7
    movsd 64(%r12), %xmm8
    movsd 72(%r12), %xmm9
    movsd 80(%r12), %xmm10
    movsd 104(%r12), %xmm11

    movsd %xmm2, %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm0, %xmm12
    movsd OFF_F(%rbp), %xmm1
    addsd %xmm12, %xmm1
    movsd %xmm1, (%r15)

    movsd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm7, %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm12
    mulsd %xmm0, %xmm12
    movsd OFF_F+8(%rbp), %xmm1
    addsd %xmm12, %xmm1
    movsd %xmm1, 8(%r15)

    movsd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm7, %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm12
    mulsd %xmm0, %xmm12
    movsd OFF_F+16(%rbp), %xmm1
    addsd %xmm12, %xmm1
    movsd %xmm1, 16(%r15)

    movsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm7, %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm12
    mulsd %xmm0, %xmm12
    movsd OFF_F+24(%rbp), %xmm1
    addsd %xmm12, %xmm1
    movsd %xmm1, 24(%r15)

    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm4, %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm12
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    mulsd c_half(%rip), %xmm12
    addsd %xmm6, %xmm12

    movsd %xmm8, %xmm3
    mulsd %xmm8, %xmm3
    movsd %xmm9, %xmm4
    mulsd %xmm9, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm10, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    mulsd c_half(%rip), %xmm3
    addsd %xmm11, %xmm3

    subsd %xmm3, %xmm12
    mulsd %xmm0, %xmm12
    movsd OFF_F+32(%rbp), %xmm1
    addsd %xmm12, %xmm1
    movsd %xmm1, 32(%r15)

    add $56, %r11
    add $56, %r10
    add $56, %r12
    add $8, %r14
    add $40, %r15
    dec %rcx
    jmp .Lface3_top
.Lface3_end:

    lea FRAME_SIZE(%rbp), %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size spark_faceflux, . - spark_faceflux

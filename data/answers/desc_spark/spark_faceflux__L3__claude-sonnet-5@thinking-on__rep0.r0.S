/* spark_faceflux - x86-64 SysV AT&T assembly implementation */

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .align 8
c_0:      .double 0.0
c_1:      .double 1.0
c_2:      .double 2.0
c_3:      .double 3.0
c_4:      .double 4.0
c_5:      .double 5.0
c_6:      .double 6.0
c_7:      .double 7.0
c_11:     .double 11.0
c_0_1:    .double 0.1
c_0_25:   .double 0.25
c_0_3:    .double 0.3
c_0_5:    .double 0.5
c_0_6:    .double 0.6
c_0_75:   .double 0.75
c_0_85:   .double 0.85
c_13_12:  .double 1.0833333333333333
c_1e36:   .double 1e-36
c_1e99:   .double 1e-99

        .text

/* fixed scratch-frame offsets (bytes, relative to rsp) */
.equ OFF_HYBRID, 0
.equ OFF_VALBUF, 8
.equ OFF_FLATBUF, 16
.equ OFF_S0, 24
.equ OFF_S1, 32
.equ OFF_S2, 40
.equ OFF_S3, 48
.equ OFF_S4, 56
.equ OFF_B1, 64
.equ OFF_B2, 72
.equ OFF_B3, 80
.equ OFF_TAU, 88
.equ OFF_C1, 96
.equ OFF_C2, 104
.equ OFF_C3, 112
.equ OFF_TMP1, 120
.equ OFF_TMP2, 128
.equ OFF_TMP3, 136
.equ OFF_W1, 144
.equ OFF_W2, 152
.equ OFF_W3, 160
.equ OFF_NORM, 168
.equ OFF_RIGHT, 176
.equ OFF_LEFT, 184
.equ OFF_COEFF, 192
.equ OFF_DL, 200
.equ OFF_ULp, 208
.equ OFF_PLc, 216
.equ OFF_AL, 224
.equ OFF_DR, 232
.equ OFF_URp, 240
.equ OFF_PRc, 248
.equ OFF_AR, 256
.equ OFF_QS, 264
.equ OFF_PS, 272
.equ OFF_RV, 288
.equ OFF_SMQ, 296
.equ OFF_TMPX, 304
.equ OFF_TMPY, 312
.equ OFF_TMPZ, 320
.equ OFF_UL, 328
.equ OFF_UR, 368
.equ OFF_FL, 408
.equ OFF_FR, 448
.equ OFF_STARU, 488
.equ OFF_FLUXOUT, 528
.equ OFF_SL, 568
.equ OFF_SR, 576
/* total fixed frame = 592 */

.macro CHKTINY ptrreg, off
        movsd \off(\ptrreg), %xmm0
        comisd c_0(%rip), %xmm0
        jbe chk_skip_\@
        comisd %xmm13, %xmm0
        jae chk_skip_\@
        mov $1, %edx
chk_skip_\@:
.endm

.macro RECON off
        movsd \off(%r8), %xmm0
        movsd %xmm0, OFF_S0(%rsp)
        movsd \off(%r9), %xmm0
        movsd %xmm0, OFF_S1(%rsp)
        movsd \off(%r10), %xmm0
        movsd %xmm0, OFF_S2(%rsp)
        movsd \off(%r11), %xmm0
        movsd %xmm0, OFF_S3(%rsp)
        movsd \off(%rsi), %xmm0
        movsd %xmm0, OFF_S4(%rsp)

        /* b1 */
        movsd OFF_S0(%rsp), %xmm0
        movsd OFF_S1(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd OFF_S2(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd c_13_12(%rip), %xmm0
        movsd %xmm0, OFF_TMP1(%rsp)

        movsd OFF_S0(%rsp), %xmm0
        movsd OFF_S1(%rsp), %xmm1
        mulsd c_4(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd OFF_S2(%rsp), %xmm1
        mulsd c_3(%rip), %xmm1
        addsd %xmm1, %xmm0
        mulsd %xmm0, %xmm0
        mulsd c_0_25(%rip), %xmm0
        addsd OFF_TMP1(%rsp), %xmm0
        movsd %xmm0, OFF_B1(%rsp)

        /* b2 */
        movsd OFF_S1(%rsp), %xmm0
        movsd OFF_S2(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd OFF_S3(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd c_13_12(%rip), %xmm0
        movsd %xmm0, OFF_TMP1(%rsp)

        movsd OFF_S1(%rsp), %xmm0
        subsd OFF_S3(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd c_0_25(%rip), %xmm0
        addsd OFF_TMP1(%rsp), %xmm0
        movsd %xmm0, OFF_B2(%rsp)

        /* b3 */
        movsd OFF_S2(%rsp), %xmm0
        movsd OFF_S3(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd OFF_S4(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd c_13_12(%rip), %xmm0
        movsd %xmm0, OFF_TMP1(%rsp)

        movsd OFF_S2(%rsp), %xmm0
        mulsd c_3(%rip), %xmm0
        movsd OFF_S3(%rsp), %xmm1
        mulsd c_4(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd OFF_S4(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd c_0_25(%rip), %xmm0
        addsd OFF_TMP1(%rsp), %xmm0
        movsd %xmm0, OFF_B3(%rsp)

        /* tau */
        movsd OFF_B1(%rsp), %xmm0
        subsd OFF_B3(%rsp), %xmm0
        andpd abs_mask(%rip), %xmm0
        movsd %xmm0, OFF_TAU(%rsp)

        /* c1,c2,c3 */
        movsd OFF_B1(%rsp), %xmm0
        addsd c_1e36(%rip), %xmm0
        movsd OFF_TAU(%rsp), %xmm1
        divsd %xmm0, %xmm1
        addsd c_1(%rip), %xmm1
        movsd %xmm1, OFF_C1(%rsp)

        movsd OFF_B2(%rsp), %xmm0
        addsd c_1e36(%rip), %xmm0
        movsd OFF_TAU(%rsp), %xmm1
        divsd %xmm0, %xmm1
        addsd c_1(%rip), %xmm1
        movsd %xmm1, OFF_C2(%rsp)

        movsd OFF_B3(%rsp), %xmm0
        addsd c_1e36(%rip), %xmm0
        movsd OFF_TAU(%rsp), %xmm1
        divsd %xmm0, %xmm1
        addsd c_1(%rip), %xmm1
        movsd %xmm1, OFF_C3(%rsp)

        /* right: r1,r2,r3 */
        movsd OFF_S0(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        movsd OFF_S1(%rsp), %xmm1
        mulsd c_7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd OFF_S2(%rsp), %xmm1
        mulsd c_11(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, OFF_TMP1(%rsp)

        movsd c_0(%rip), %xmm0
        subsd OFF_S1(%rsp), %xmm0
        movsd OFF_S2(%rsp), %xmm1
        mulsd c_5(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_S3(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, OFF_TMP2(%rsp)

        movsd OFF_S2(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        movsd OFF_S3(%rsp), %xmm1
        mulsd c_5(%rip), %xmm1
        addsd %xmm1, %xmm0
        subsd OFF_S4(%rsp), %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, OFF_TMP3(%rsp)

        movsd OFF_C1(%rsp), %xmm0
        mulsd c_0_1(%rip), %xmm0
        movsd %xmm0, OFF_W1(%rsp)
        movsd OFF_C2(%rsp), %xmm0
        mulsd c_0_6(%rip), %xmm0
        movsd %xmm0, OFF_W2(%rsp)
        movsd OFF_C3(%rsp), %xmm0
        mulsd c_0_3(%rip), %xmm0
        movsd %xmm0, OFF_W3(%rsp)

        movsd OFF_W1(%rsp), %xmm0
        addsd OFF_W2(%rsp), %xmm0
        addsd OFF_W3(%rsp), %xmm0
        movsd %xmm0, OFF_NORM(%rsp)

        movsd OFF_W1(%rsp), %xmm0
        mulsd OFF_TMP1(%rsp), %xmm0
        movsd OFF_W2(%rsp), %xmm1
        mulsd OFF_TMP2(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_W3(%rsp), %xmm1
        mulsd OFF_TMP3(%rsp), %xmm1
        addsd %xmm1, %xmm0
        divsd OFF_NORM(%rsp), %xmm0
        movsd %xmm0, OFF_RIGHT(%rsp)

        /* left: l1,l2,l3 */
        movsd c_0(%rip), %xmm0
        subsd OFF_S0(%rsp), %xmm0
        movsd OFF_S1(%rsp), %xmm1
        mulsd c_5(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_S2(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, OFF_TMP1(%rsp)

        movsd OFF_S1(%rsp), %xmm0
        mulsd c_2(%rip), %xmm0
        movsd OFF_S2(%rsp), %xmm1
        mulsd c_5(%rip), %xmm1
        addsd %xmm1, %xmm0
        subsd OFF_S3(%rsp), %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, OFF_TMP2(%rsp)

        movsd OFF_S2(%rsp), %xmm0
        mulsd c_11(%rip), %xmm0
        movsd OFF_S3(%rsp), %xmm1
        mulsd c_7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd OFF_S4(%rsp), %xmm1
        mulsd c_2(%rip), %xmm1
        addsd %xmm1, %xmm0
        divsd c_6(%rip), %xmm0
        movsd %xmm0, OFF_TMP3(%rsp)

        movsd OFF_C1(%rsp), %xmm0
        mulsd c_0_3(%rip), %xmm0
        movsd %xmm0, OFF_W1(%rsp)
        movsd OFF_C2(%rsp), %xmm0
        mulsd c_0_6(%rip), %xmm0
        movsd %xmm0, OFF_W2(%rsp)
        movsd OFF_C3(%rsp), %xmm0
        mulsd c_0_1(%rip), %xmm0
        movsd %xmm0, OFF_W3(%rsp)

        movsd OFF_W1(%rsp), %xmm0
        addsd OFF_W2(%rsp), %xmm0
        addsd OFF_W3(%rsp), %xmm0
        movsd %xmm0, OFF_NORM(%rsp)

        movsd OFF_W1(%rsp), %xmm0
        mulsd OFF_TMP1(%rsp), %xmm0
        movsd OFF_W2(%rsp), %xmm1
        mulsd OFF_TMP2(%rsp), %xmm1
        addsd %xmm1, %xmm0
        movsd OFF_W3(%rsp), %xmm1
        mulsd OFF_TMP3(%rsp), %xmm1
        addsd %xmm1, %xmm0
        divsd OFF_NORM(%rsp), %xmm0
        movsd %xmm0, OFF_LEFT(%rsp)

        /* mix with coeff */
        movsd OFF_COEFF(%rsp), %xmm0
        movsd OFF_RIGHT(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd c_1(%rip), %xmm2
        subsd %xmm0, %xmm2
        movsd OFF_S2(%rsp), %xmm3
        mulsd %xmm2, %xmm3
        addsd %xmm3, %xmm1
        movsd %xmm1, OFF_RIGHT(%rsp)

        movsd OFF_COEFF(%rsp), %xmm0
        movsd OFF_LEFT(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        movsd c_1(%rip), %xmm2
        subsd %xmm0, %xmm2
        movsd OFF_S2(%rsp), %xmm3
        mulsd %xmm2, %xmm3
        addsd %xmm3, %xmm1
        movsd %xmm1, OFF_LEFT(%rsp)

        /* monotonicity */
        movsd OFF_RIGHT(%rsp), %xmm0
        movsd OFF_S2(%rsp), %xmm1
        subsd %xmm1, %xmm0
        movsd %xmm1, %xmm2
        subsd OFF_LEFT(%rsp), %xmm2
        mulsd %xmm2, %xmm0
        comisd c_0(%rip), %xmm0
        ja recon_skip_\@
        movsd OFF_S2(%rsp), %xmm1
        movsd %xmm1, OFF_RIGHT(%rsp)
        movsd %xmm1, OFF_LEFT(%rsp)
recon_skip_\@:
        movsd OFF_RIGHT(%rsp), %xmm0
        movsd %xmm0, \off(%rax)
        movsd OFF_LEFT(%rsp), %xmm0
        movsd %xmm0, \off(%rdx)
.endm

        .globl spark_faceflux
        .type spark_faceflux,@function
spark_faceflux:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15

        mov %rdi, %r12          /* n */
        mov %rsi, %r13          /* q */
        mov %rdx, %r14          /* shock */
        mov %r8,  %r15          /* flux */

        movapd %xmm3, %xmm12    /* cvisc */
        movapd %xmm0, %xmm13    /* tiny */
        movapd %xmm1, %xmm14    /* smalldens */
        movapd %xmm2, %xmm15    /* smallpres */

        mov %rcx, %rax          /* hybrid */

        mov %r12, %rdx
        imul $128, %rdx, %rdx
        add $864, %rdx
        sub %rdx, %rsp

        mov %rax, OFF_HYBRID(%rsp)

        mov %r12, %rax
        lea 624(%rsp,%rax,8), %rdx
        mov %rdx, OFF_FLATBUF(%rsp)
        lea 640(%rsp,%rax,8), %rdx
        lea (%rdx,%rax,8), %rbx          /* qRBuf */
        mov %rax, %rcx
        imul $72, %rcx, %rcx
        lea 752(%rsp,%rcx,1), %rbp       /* qLBuf */
        lea 592(%rsp), %rdx
        mov %rdx, OFF_VALBUF(%rsp)

        /* ---------- Step 1a: val[j] for j = -2 .. n+1 ---------- */
        mov %r13, %r8
        lea 56(%r13), %r9
        lea 112(%r13), %r10
        lea 168(%r13), %r11
        lea 224(%r13), %rsi
        mov OFF_VALBUF(%rsp), %rdi
        mov %r12, %rcx
        add $4, %rcx
val_loop:
        test %rcx, %rcx
        jz val_loop_end
        movsd 32(%r9), %xmm0
        movsd 32(%r11), %xmm1
        subsd %xmm0, %xmm1
        andpd abs_mask(%rip), %xmm1
        movapd %xmm1, %xmm5
        movsd 32(%r8), %xmm2
        movsd 32(%rsi), %xmm3
        subsd %xmm2, %xmm3
        andpd abs_mask(%rip), %xmm3
        maxsd c_1e99(%rip), %xmm3
        movapd %xmm5, %xmm0
        divsd %xmm3, %xmm0
        movsd 40(%r10), %xmm2
        movsd 32(%r10), %xmm3
        mulsd %xmm3, %xmm2
        movapd %xmm5, %xmm1
        divsd %xmm2, %xmm1
        movsd 8(%r11), %xmm6
        movsd 8(%r9), %xmm7
        comisd %xmm7, %xmm6
        jb val_formula
        movsd c_1(%rip), %xmm8
        jmp val_store
val_formula:
        movsd c_0_85(%rip), %xmm2
        subsd %xmm0, %xmm2
        divsd c_0_1(%rip), %xmm2
        maxsd c_0(%rip), %xmm2
        minsd c_1(%rip), %xmm2
        movsd c_0_75(%rip), %xmm3
        subsd %xmm1, %xmm3
        divsd c_0_5(%rip), %xmm3
        minsd c_1(%rip), %xmm3
        maxsd %xmm3, %xmm2
        movapd %xmm2, %xmm8
val_store:
        movsd %xmm8, (%rdi)
        add $8, %rdi
        add $56, %r8
        add $56, %r9
        add $56, %r10
        add $56, %r11
        add $56, %rsi
        dec %rcx
        jmp val_loop
val_loop_end:

        /* ---------- Step 1b: flat[c] = min3 ---------- */
        mov OFF_VALBUF(%rsp), %rsi
        mov OFF_FLATBUF(%rsp), %rdi
        mov %r12, %rcx
        add $2, %rcx
flat_loop:
        test %rcx, %rcx
        jz flat_loop_end
        movsd 0(%rsi), %xmm0
        movsd 8(%rsi), %xmm1
        movsd 16(%rsi), %xmm2
        minsd %xmm1, %xmm0
        minsd %xmm2, %xmm0
        movsd %xmm0, (%rdi)
        add $8, %rsi
        add $8, %rdi
        dec %rcx
        jmp flat_loop
flat_loop_end:

        /* ---------- Step 2: reconstruction ---------- */
        mov %r13, %r8
        add $56, %r8
        mov %r8, %r9
        add $56, %r9
        mov %r9, %r10
        add $56, %r10
        mov %r10, %r11
        add $56, %r11
        mov %r11, %rsi
        add $56, %rsi
        mov OFF_FLATBUF(%rsp), %rdi
        mov %rbx, %rax
        mov %rbp, %rdx
        mov %r12, %rcx
        add $2, %rcx
recon_loop:
        test %rcx, %rcx
        jz recon_loop_end
        movsd (%rdi), %xmm0
        movsd %xmm0, OFF_COEFF(%rsp)

        RECON 0
        RECON 8
        RECON 16
        RECON 24
        RECON 32
        RECON 40
        RECON 48

        movsd 0(%rax), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, 0(%rax)
        movsd 0(%rdx), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, 0(%rdx)
        movsd 32(%rax), %xmm0
        maxsd %xmm15, %xmm0
        movsd %xmm0, 32(%rax)
        movsd 32(%rdx), %xmm0
        maxsd %xmm15, %xmm0
        movsd %xmm0, 32(%rdx)

        add $56, %r8
        add $56, %r9
        add $56, %r10
        add $56, %r11
        add $56, %rsi
        add $8, %rdi
        add $56, %rax
        add $56, %rdx
        dec %rcx
        jmp recon_loop
recon_loop_end:

        /* ---------- Step 3+4: faces ---------- */
        mov %rbx, %r8
        lea 56(%rbp), %r9
        lea 168(%r13), %r10
        lea 224(%r13), %r11
        mov %r14, %rsi
        lea 8(%r14), %rdi
        mov %r15, %rax
        mov %r12, %rcx
        add $1, %rcx
face_loop:
        test %rcx, %rcx
        jz face_loop_end

        xor %edx, %edx
        CHKTINY %r8, 0
        CHKTINY %r9, 0
        CHKTINY %r8, 32
        CHKTINY %r9, 32
        test %edx, %edx
        jnz face_zero

        /* left side */
        movsd 0(%r8), %xmm0
        movsd 8(%r8), %xmm1
        movsd 16(%r8), %xmm2
        movsd 24(%r8), %xmm3
        movsd 32(%r8), %xmm4
        movsd 40(%r8), %xmm5
        movsd 48(%r8), %xmm6

        movsd %xmm0, OFF_DL(%rsp)
        movsd %xmm1, OFF_ULp(%rsp)
        movsd %xmm4, OFF_PLc(%rsp)

        movapd %xmm5, %xmm7
        mulsd %xmm4, %xmm7
        divsd %xmm0, %xmm7
        sqrtsd %xmm7, %xmm7
        movsd %xmm7, OFF_AL(%rsp)

        movapd %xmm1, %xmm8
        mulsd %xmm1, %xmm8
        movapd %xmm2, %xmm9
        mulsd %xmm2, %xmm9
        addsd %xmm9, %xmm8
        movapd %xmm3, %xmm9
        mulsd %xmm3, %xmm9
        addsd %xmm9, %xmm8
        mulsd %xmm0, %xmm8
        mulsd c_0_5(%rip), %xmm8
        addsd %xmm6, %xmm8

        movsd %xmm0, OFF_UL(%rsp)
        movapd %xmm0, %xmm9
        mulsd %xmm1, %xmm9
        movsd %xmm9, OFF_UL+8(%rsp)
        movapd %xmm0, %xmm9
        mulsd %xmm2, %xmm9
        movsd %xmm9, OFF_UL+16(%rsp)
        movapd %xmm0, %xmm9
        mulsd %xmm3, %xmm9
        movsd %xmm9, OFF_UL+24(%rsp)
        movsd %xmm8, OFF_UL+32(%rsp)

        movapd %xmm0, %xmm9
        mulsd %xmm1, %xmm9
        movsd %xmm9, OFF_FL(%rsp)
        movapd %xmm9, %xmm10
        mulsd %xmm1, %xmm10
        addsd %xmm4, %xmm10
        movsd %xmm10, OFF_FL+8(%rsp)
        movapd %xmm9, %xmm10
        mulsd %xmm2, %xmm10
        movsd %xmm10, OFF_FL+16(%rsp)
        movapd %xmm9, %xmm10
        mulsd %xmm3, %xmm10
        movsd %xmm10, OFF_FL+24(%rsp)
        movapd %xmm8, %xmm10
        addsd %xmm4, %xmm10
        mulsd %xmm1, %xmm10
        movsd %xmm10, OFF_FL+32(%rsp)

        /* right side */
        movsd 0(%r9), %xmm0
        movsd 8(%r9), %xmm1
        movsd 16(%r9), %xmm2
        movsd 24(%r9), %xmm3
        movsd 32(%r9), %xmm4
        movsd 40(%r9), %xmm5
        movsd 48(%r9), %xmm6

        movsd %xmm0, OFF_DR(%rsp)
        movsd %xmm1, OFF_URp(%rsp)
        movsd %xmm4, OFF_PRc(%rsp)

        movapd %xmm5, %xmm7
        mulsd %xmm4, %xmm7
        divsd %xmm0, %xmm7
        sqrtsd %xmm7, %xmm7
        movsd %xmm7, OFF_AR(%rsp)

        movapd %xmm1, %xmm8
        mulsd %xmm1, %xmm8
        movapd %xmm2, %xmm9
        mulsd %xmm2, %xmm9
        addsd %xmm9, %xmm8
        movapd %xmm3, %xmm9
        mulsd %xmm3, %xmm9
        addsd %xmm9, %xmm8
        mulsd %xmm0, %xmm8
        mulsd c_0_5(%rip), %xmm8
        addsd %xmm6, %xmm8

        movsd %xmm0, OFF_UR(%rsp)
        movapd %xmm0, %xmm9
        mulsd %xmm1, %xmm9
        movsd %xmm9, OFF_UR+8(%rsp)
        movapd %xmm0, %xmm9
        mulsd %xmm2, %xmm9
        movsd %xmm9, OFF_UR+16(%rsp)
        movapd %xmm0, %xmm9
        mulsd %xmm3, %xmm9
        movsd %xmm9, OFF_UR+24(%rsp)
        movsd %xmm8, OFF_UR+32(%rsp)

        movapd %xmm0, %xmm9
        mulsd %xmm1, %xmm9
        movsd %xmm9, OFF_FR(%rsp)
        movapd %xmm9, %xmm10
        mulsd %xmm1, %xmm10
        addsd %xmm4, %xmm10
        movsd %xmm10, OFF_FR+8(%rsp)
        movapd %xmm9, %xmm10
        mulsd %xmm2, %xmm10
        movsd %xmm10, OFF_FR+16(%rsp)
        movapd %xmm9, %xmm10
        mulsd %xmm3, %xmm10
        movsd %xmm10, OFF_FR+24(%rsp)
        movapd %xmm8, %xmm10
        addsd %xmm4, %xmm10
        mulsd %xmm1, %xmm10
        movsd %xmm10, OFF_FR+32(%rsp)

        /* SL, SR */
        movsd OFF_ULp(%rsp), %xmm0
        subsd OFF_AL(%rsp), %xmm0
        movsd OFF_URp(%rsp), %xmm1
        subsd OFF_AR(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, OFF_SL(%rsp)

        movsd OFF_ULp(%rsp), %xmm0
        addsd OFF_AL(%rsp), %xmm0
        movsd OFF_URp(%rsp), %xmm1
        addsd OFF_AR(%rsp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, OFF_SR(%rsp)

        mov OFF_HYBRID(%rsp), %rdx
        test %rdx, %rdx
        jz use_hllc
        mov (%rsi), %rdx
        test %rdx, %rdx
        jnz use_hll
        mov (%rdi), %rdx
        test %rdx, %rdx
        jnz use_hll
        jmp use_hllc

use_hll:
        movsd OFF_SL(%rsp), %xmm0
        comisd c_0(%rip), %xmm0
        ja hll_left
        movsd OFF_SR(%rsp), %xmm0
        comisd c_0(%rip), %xmm0
        jb hll_right
        movsd OFF_SR(%rsp), %xmm10
        movsd OFF_SL(%rsp), %xmm11
        movsd OFF_SR(%rsp), %xmm1
        subsd OFF_SL(%rsp), %xmm1
        movsd %xmm1, OFF_TMPX(%rsp)
        xor %edx, %edx
hll_mid_loop:
        movsd OFF_FL(%rsp,%rdx,1), %xmm2
        mulsd %xmm10, %xmm2
        movsd OFF_FR(%rsp,%rdx,1), %xmm3
        mulsd %xmm11, %xmm3
        subsd %xmm3, %xmm2
        movsd OFF_UR(%rsp,%rdx,1), %xmm4
        subsd OFF_UL(%rsp,%rdx,1), %xmm4
        movsd %xmm10, %xmm5
        mulsd %xmm11, %xmm5
        mulsd %xmm5, %xmm4
        addsd %xmm4, %xmm2
        divsd OFF_TMPX(%rsp), %xmm2
        movsd %xmm2, OFF_FLUXOUT(%rsp,%rdx,1)
        add $8, %rdx
        cmp $40, %rdx
        jl hll_mid_loop
        jmp side_done
hll_left:
        movsd OFF_FL(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp)
        movsd OFF_FL+8(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+8(%rsp)
        movsd OFF_FL+16(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+16(%rsp)
        movsd OFF_FL+24(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+24(%rsp)
        movsd OFF_FL+32(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+32(%rsp)
        jmp side_done
hll_right:
        movsd OFF_FR(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp)
        movsd OFF_FR+8(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+8(%rsp)
        movsd OFF_FR+16(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+16(%rsp)
        movsd OFF_FR+24(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+24(%rsp)
        movsd OFF_FR+32(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+32(%rsp)
        jmp side_done

use_hllc:
        movsd OFF_SL(%rsp), %xmm0
        comisd c_0(%rip), %xmm0
        jae hllc_sl_nonneg

        movsd OFF_SR(%rsp), %xmm1
        subsd OFF_URp(%rsp), %xmm1
        movsd %xmm1, OFF_TMPX(%rsp)
        movsd OFF_DR(%rsp), %xmm2
        mulsd OFF_URp(%rsp), %xmm2
        mulsd %xmm1, %xmm2
        movsd %xmm2, OFF_TMPY(%rsp)

        movsd OFF_SL(%rsp), %xmm1
        subsd OFF_ULp(%rsp), %xmm1
        movsd %xmm1, OFF_TMPZ(%rsp)
        movsd OFF_DL(%rsp), %xmm2
        mulsd OFF_ULp(%rsp), %xmm2
        mulsd %xmm1, %xmm2

        movsd OFF_TMPY(%rsp), %xmm3
        subsd %xmm2, %xmm3
        addsd OFF_PLc(%rsp), %xmm3
        subsd OFF_PRc(%rsp), %xmm3

        movsd OFF_DR(%rsp), %xmm4
        mulsd OFF_TMPX(%rsp), %xmm4
        movsd OFF_DL(%rsp), %xmm5
        mulsd OFF_TMPZ(%rsp), %xmm5
        subsd %xmm5, %xmm4
        divsd %xmm4, %xmm3
        movsd %xmm3, OFF_QS(%rsp)

        movsd OFF_QS(%rsp), %xmm0
        subsd OFF_ULp(%rsp), %xmm0
        movsd OFF_DL(%rsp), %xmm1
        mulsd OFF_TMPZ(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        addsd OFF_PLc(%rsp), %xmm0
        movsd %xmm0, OFF_PS(%rsp)

        movsd OFF_QS(%rsp), %xmm0
        comisd c_0(%rip), %xmm0
        jae hllc_use_left_star
        movsd OFF_SR(%rsp), %xmm0
        comisd c_0(%rip), %xmm0
        jae hllc_use_right_star

        movsd OFF_FR(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp)
        movsd OFF_FR+8(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+8(%rsp)
        movsd OFF_FR+16(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+16(%rsp)
        movsd OFF_FR+24(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+24(%rsp)
        movsd OFF_FR+32(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+32(%rsp)
        jmp side_done

hllc_sl_nonneg:
        movsd OFF_FL(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp)
        movsd OFF_FL+8(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+8(%rsp)
        movsd OFF_FL+16(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+16(%rsp)
        movsd OFF_FL+24(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+24(%rsp)
        movsd OFF_FL+32(%rsp), %xmm0
        movsd %xmm0, OFF_FLUXOUT+32(%rsp)
        jmp side_done

hllc_use_left_star:
        movsd OFF_SL(%rsp), %xmm0
        subsd OFF_QS(%rsp), %xmm0
        movsd %xmm0, OFF_SMQ(%rsp)
        movsd OFF_SL(%rsp), %xmm1
        subsd OFF_ULp(%rsp), %xmm1
        divsd %xmm0, %xmm1
        movsd %xmm1, OFF_RV(%rsp)

        movsd OFF_DL(%rsp), %xmm2
        mulsd %xmm1, %xmm2
        movsd %xmm2, OFF_STARU(%rsp)
        movsd %xmm2, %xmm3
        mulsd OFF_QS(%rsp), %xmm3
        movsd %xmm3, OFF_STARU+8(%rsp)
        movsd 16(%r8), %xmm3
        mulsd %xmm2, %xmm3
        movsd %xmm3, OFF_STARU+16(%rsp)
        movsd 24(%r8), %xmm3
        mulsd %xmm2, %xmm3
        movsd %xmm3, OFF_STARU+24(%rsp)
        movsd OFF_UL+32(%rsp), %xmm3
        mulsd %xmm1, %xmm3
        movsd OFF_PS(%rsp), %xmm4
        mulsd OFF_QS(%rsp), %xmm4
        movsd OFF_PLc(%rsp), %xmm5
        mulsd OFF_ULp(%rsp), %xmm5
        subsd %xmm5, %xmm4
        divsd OFF_SMQ(%rsp), %xmm4
        addsd %xmm4, %xmm3
        movsd %xmm3, OFF_STARU+32(%rsp)

        movsd OFF_SL(%rsp), %xmm6
        xor %edx, %edx
hllc_left_vec_loop:
        movsd OFF_STARU(%rsp,%rdx,1), %xmm0
        subsd OFF_UL(%rsp,%rdx,1), %xmm0
        mulsd %xmm6, %xmm0
        addsd OFF_FL(%rsp,%rdx,1), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp,%rdx,1)
        add $8, %rdx
        cmp $40, %rdx
        jl hllc_left_vec_loop
        jmp side_done

hllc_use_right_star:
        movsd OFF_SR(%rsp), %xmm0
        subsd OFF_QS(%rsp), %xmm0
        movsd %xmm0, OFF_SMQ(%rsp)
        movsd OFF_SR(%rsp), %xmm1
        subsd OFF_URp(%rsp), %xmm1
        divsd %xmm0, %xmm1
        movsd %xmm1, OFF_RV(%rsp)

        movsd OFF_DR(%rsp), %xmm2
        mulsd %xmm1, %xmm2
        movsd %xmm2, OFF_STARU(%rsp)
        movsd %xmm2, %xmm3
        mulsd OFF_QS(%rsp), %xmm3
        movsd %xmm3, OFF_STARU+8(%rsp)
        movsd 16(%r9), %xmm3
        mulsd %xmm2, %xmm3
        movsd %xmm3, OFF_STARU+16(%rsp)
        movsd 24(%r9), %xmm3
        mulsd %xmm2, %xmm3
        movsd %xmm3, OFF_STARU+24(%rsp)
        movsd OFF_UR+32(%rsp), %xmm3
        mulsd %xmm1, %xmm3
        movsd OFF_PS(%rsp), %xmm4
        mulsd OFF_QS(%rsp), %xmm4
        movsd OFF_PRc(%rsp), %xmm5
        mulsd OFF_URp(%rsp), %xmm5
        subsd %xmm5, %xmm4
        divsd OFF_SMQ(%rsp), %xmm4
        addsd %xmm4, %xmm3
        movsd %xmm3, OFF_STARU+32(%rsp)

        movsd OFF_SR(%rsp), %xmm6
        xor %edx, %edx
hllc_right_vec_loop:
        movsd OFF_STARU(%rsp,%rdx,1), %xmm0
        subsd OFF_UR(%rsp,%rdx,1), %xmm0
        mulsd %xmm6, %xmm0
        addsd OFF_FR(%rsp,%rdx,1), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp,%rdx,1)
        add $8, %rdx
        cmp $40, %rdx
        jl hllc_right_vec_loop
        jmp side_done

face_zero:
        movsd c_0(%rip), %xmm0
        movsd %xmm0, OFF_FLUXOUT(%rsp)
        movsd %xmm0, OFF_FLUXOUT+8(%rsp)
        movsd %xmm0, OFF_FLUXOUT+16(%rsp)
        movsd %xmm0, OFF_FLUXOUT+24(%rsp)
        movsd %xmm0, OFF_FLUXOUT+32(%rsp)

side_done:
        /* viscosity */
        movsd 8(%r10), %xmm0
        movsd 8(%r11), %xmm1
        subsd %xmm1, %xmm0
        maxsd c_0(%rip), %xmm0
        mulsd %xmm12, %xmm0
        movsd %xmm0, OFF_TMPX(%rsp)

        movsd 0(%r10), %xmm1
        movsd 8(%r10), %xmm2
        movsd 16(%r10), %xmm3
        movsd 24(%r10), %xmm4
        movsd 48(%r10), %xmm5
        movsd %xmm1, OFF_UL(%rsp)
        movapd %xmm1, %xmm6
        mulsd %xmm2, %xmm6
        movsd %xmm6, OFF_UL+8(%rsp)
        movapd %xmm1, %xmm6
        mulsd %xmm3, %xmm6
        movsd %xmm6, OFF_UL+16(%rsp)
        movapd %xmm1, %xmm6
        mulsd %xmm4, %xmm6
        movsd %xmm6, OFF_UL+24(%rsp)
        movapd %xmm2, %xmm6
        mulsd %xmm2, %xmm6
        movapd %xmm3, %xmm7
        mulsd %xmm3, %xmm7
        addsd %xmm7, %xmm6
        movapd %xmm4, %xmm7
        mulsd %xmm4, %xmm7
        addsd %xmm7, %xmm6
        mulsd %xmm1, %xmm6
        mulsd c_0_5(%rip), %xmm6
        addsd %xmm5, %xmm6
        movsd %xmm6, OFF_UL+32(%rsp)

        movsd 0(%r11), %xmm1
        movsd 8(%r11), %xmm2
        movsd 16(%r11), %xmm3
        movsd 24(%r11), %xmm4
        movsd 48(%r11), %xmm5
        movsd %xmm1, OFF_UR(%rsp)
        movapd %xmm1, %xmm6
        mulsd %xmm2, %xmm6
        movsd %xmm6, OFF_UR+8(%rsp)
        movapd %xmm1, %xmm6
        mulsd %xmm3, %xmm6
        movsd %xmm6, OFF_UR+16(%rsp)
        movapd %xmm1, %xmm6
        mulsd %xmm4, %xmm6
        movsd %xmm6, OFF_UR+24(%rsp)
        movapd %xmm2, %xmm6
        mulsd %xmm2, %xmm6
        movapd %xmm3, %xmm7
        mulsd %xmm3, %xmm7
        addsd %xmm7, %xmm6
        movapd %xmm4, %xmm7
        mulsd %xmm4, %xmm7
        addsd %xmm7, %xmm6
        mulsd %xmm1, %xmm6
        mulsd c_0_5(%rip), %xmm6
        addsd %xmm5, %xmm6
        movsd %xmm6, OFF_UR+32(%rsp)

        xor %edx, %edx
visc_loop:
        movsd OFF_UL(%rsp,%rdx,1), %xmm0
        subsd OFF_UR(%rsp,%rdx,1), %xmm0
        mulsd OFF_TMPX(%rsp), %xmm0
        addsd OFF_FLUXOUT(%rsp,%rdx,1), %xmm0
        movsd %xmm0, (%rax,%rdx,1)
        add $8, %rdx
        cmp $40, %rdx
        jl visc_loop

        add $56, %r8
        add $56, %r9
        add $56, %r10
        add $56, %r11
        add $8, %rsi
        add $8, %rdi
        add $40, %rax
        dec %rcx
        jmp face_loop
face_loop_end:

        mov %r12, %rax
        imul $128, %rax, %rax
        add $864, %rax
        add %rax, %rsp

        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret
        .size spark_faceflux, .-spark_faceflux

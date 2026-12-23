/* ni_faceflux - x86-64 SysV AT&T GAS implementation */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
c_zero:        .double 0.0
c_one:         .double 1.0
c_two:         .double 2.0
c_three:       .double 3.0
c_four:        .double 4.0
c_five:        .double 5.0
c_seven:       .double 7.0
c_eleven:      .double 11.0
c_onesixth:    .double 0.16666666666666666
c_thirteen12:  .double 1.0833333333333333
c_quarter:     .double 0.25
c_eps36:       .double 1e-36
c_eps99:       .double 1e-99
c_wr1:         .double 0.1
c_wr2:         .double 0.6
c_wr3:         .double 0.3
c_wl1:         .double 0.3
c_wl2:         .double 0.6
c_wl3:         .double 0.1
c_085:         .double 0.85
c_075:         .double 0.75
c_ten:         .double 10.0
c_half:        .double 0.5

    .equ L_FLUX,   0
    .equ L_HYBRID, 8
    .equ L_CHI,    16
    .equ T0,   24
    .equ T1,   32
    .equ T2,   40
    .equ T3,   48
    .equ T4,   56
    .equ T5,   64
    .equ T6,   72
    .equ T7,   80
    .equ T8,   88
    .equ T9,   96
    .equ T10,  104
    .equ T11,  112
    .equ T12,  120
    .equ T13,  128
    .equ T14,  136
    .equ T15,  144
    .equ T16,  152
    .equ T17,  160
    .equ T18,  168
    .equ T19,  176
    .equ T20,  184
    .equ T21,  192
    .equ T22,  200
    .equ T23,  208
    .equ T24,  216
    .equ T25,  224
    .equ T26,  232
    .equ T27,  240
    .equ T28,  248
    .equ T29,  256
    .equ T30,  264
    .equ T31,  272
    .equ T32,  280
    .equ T33,  288
    .equ FRAME_SIZE, 304

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    sub $FRAME_SIZE, %rsp
    mov %rsp, %rbp
    mov %r8, L_FLUX(%rbp)
    mov %rcx, L_HYBRID(%rbp)
    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %r13
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9
    movapd %xmm2, %xmm10
    movapd %xmm3, %xmm11
    movapd abs_mask(%rip), %xmm12

    lea 2(%rbx), %rax
    imul $112, %rax, %rax
    sub %rax, %rsp
    mov %rsp, %r14
    lea 2(%rbx), %rcx
    imul $56, %rcx, %rcx
    lea (%r14,%rcx), %r15

    /* ---------------- Pass 1: flatten + reconstruction ---------------- */
    xor %r10, %r10
    lea 1(%rbx), %r9
.Lpass1_loop:
    cmp %r9, %r10
    jg .Lpass1_done

    imul $56, %r10, %rax
    lea (%r12,%rax), %r8

    movsd 200(%r8), %xmm0
    subsd 88(%r8), %xmm0
    andpd %xmm12, %xmm0
    movsd 256(%r8), %xmm1
    subsd 32(%r8), %xmm1
    andpd %xmm12, %xmm1
    movsd c_eps99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd 152(%r8), %xmm3
    mulsd 144(%r8), %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd 176(%r8), %xmm5
    movsd 120(%r8), %xmm6
    comisd %xmm6, %xmm5
    jb .Lflat_calc
    movsd c_one(%rip), %xmm7
    jmp .Lflat_store
.Lflat_calc:
    movsd c_085(%rip), %xmm7
    subsd %xmm2, %xmm7
    mulsd c_ten(%rip), %xmm7
    movsd c_zero(%rip), %xmm0
    maxsd %xmm0, %xmm7
    movsd c_one(%rip), %xmm0
    minsd %xmm0, %xmm7
    movsd c_075(%rip), %xmm1
    subsd %xmm4, %xmm1
    mulsd c_two(%rip), %xmm1
    minsd %xmm0, %xmm1
    maxsd %xmm1, %xmm7
    minsd %xmm0, %xmm7
.Lflat_store:
    movsd %xmm7, L_CHI(%rbp)

    xor %ecx, %ecx
.Lvar_loop:
    cmp $6, %rcx
    jg .Lvar_done
    mov %rcx, %rax
    shl $3, %rax

    movsd (%r8,%rax), %xmm0
    movsd 56(%r8,%rax), %xmm1
    movsd 112(%r8,%rax), %xmm2
    movsd 168(%r8,%rax), %xmm3
    movsd 224(%r8,%rax), %xmm4

    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c_thirteen12(%rip), %xmm6
    movsd %xmm1, %xmm5
    mulsd c_four(%rip), %xmm5
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd c_three(%rip), %xmm5
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c_quarter(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, T0(%rbp)

    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c_thirteen12(%rip), %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c_quarter(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, T1(%rbp)

    movsd %xmm3, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c_thirteen12(%rip), %xmm6
    movsd %xmm2, %xmm5
    mulsd c_three(%rip), %xmm5
    movsd %xmm3, %xmm7
    mulsd c_four(%rip), %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c_quarter(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, T2(%rbp)

    movsd T0(%rbp), %xmm5
    subsd %xmm6, %xmm5
    andpd %xmm12, %xmm5
    movsd %xmm5, T3(%rbp)

    movsd T0(%rbp), %xmm5
    addsd c_eps36(%rip), %xmm5
    movsd T3(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd c_one(%rip), %xmm6
    movsd %xmm6, T4(%rbp)

    movsd T1(%rbp), %xmm5
    addsd c_eps36(%rip), %xmm5
    movsd T3(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd c_one(%rip), %xmm6
    movsd %xmm6, T5(%rbp)

    movsd T2(%rbp), %xmm5
    addsd c_eps36(%rip), %xmm5
    movsd T3(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd c_one(%rip), %xmm6
    movsd %xmm6, T6(%rbp)

    movsd T4(%rbp), %xmm5
    mulsd c_wr1(%rip), %xmm5
    movsd %xmm5, T7(%rbp)
    movsd T5(%rbp), %xmm5
    mulsd c_wr2(%rip), %xmm5
    movsd %xmm5, T8(%rbp)
    movsd T6(%rbp), %xmm5
    mulsd c_wr3(%rip), %xmm5
    movsd %xmm5, T9(%rbp)
    movsd T7(%rbp), %xmm5
    addsd T8(%rbp), %xmm5
    addsd T9(%rbp), %xmm5
    movsd %xmm5, T10(%rbp)

    movsd T4(%rbp), %xmm5
    mulsd c_wl1(%rip), %xmm5
    movsd %xmm5, T11(%rbp)
    movsd T5(%rbp), %xmm5
    mulsd c_wl2(%rip), %xmm5
    movsd %xmm5, T12(%rbp)
    movsd T6(%rbp), %xmm5
    mulsd c_wl3(%rip), %xmm5
    movsd %xmm5, T13(%rbp)
    movsd T11(%rbp), %xmm5
    addsd T12(%rbp), %xmm5
    addsd T13(%rbp), %xmm5
    movsd %xmm5, T14(%rbp)

    movsd %xmm0, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd c_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd c_eleven(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd c_onesixth(%rip), %xmm5
    mulsd T7(%rbp), %xmm5
    movsd %xmm5, T15(%rbp)

    xorpd %xmm6, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm2, %xmm5
    mulsd c_five(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    mulsd c_two(%rip), %xmm5
    addsd %xmm5, %xmm6
    mulsd c_onesixth(%rip), %xmm6
    mulsd T8(%rbp), %xmm6
    addsd T15(%rbp), %xmm6
    movsd %xmm6, T15(%rbp)

    movsd %xmm2, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd c_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    mulsd c_onesixth(%rip), %xmm5
    mulsd T9(%rbp), %xmm5
    addsd T15(%rbp), %xmm5
    divsd T10(%rbp), %xmm5
    movsd %xmm5, T16(%rbp)

    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd c_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd c_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd c_onesixth(%rip), %xmm5
    mulsd T11(%rbp), %xmm5
    movsd %xmm5, T17(%rbp)

    movsd %xmm1, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd c_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    mulsd c_onesixth(%rip), %xmm5
    mulsd T12(%rbp), %xmm5
    addsd T17(%rbp), %xmm5
    movsd %xmm5, T17(%rbp)

    movsd %xmm2, %xmm5
    mulsd c_eleven(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd c_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd c_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd c_onesixth(%rip), %xmm5
    mulsd T13(%rbp), %xmm5
    addsd T17(%rbp), %xmm5
    divsd T14(%rbp), %xmm5
    movsd %xmm5, T18(%rbp)

    movsd L_CHI(%rbp), %xmm6
    movsd T16(%rbp), %xmm5
    mulsd %xmm6, %xmm5
    movsd c_one(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, T16(%rbp)

    movsd T18(%rbp), %xmm5
    mulsd %xmm6, %xmm5
    movsd c_one(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, T18(%rbp)

    movsd T16(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd T18(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    ja .Lnoclip
    movsd %xmm2, T16(%rbp)
    movsd %xmm2, T18(%rbp)
.Lnoclip:
    cmp $0, %rcx
    jne .Lskip_dens
    movsd T16(%rbp), %xmm5
    maxsd %xmm9, %xmm5
    movsd %xmm5, T16(%rbp)
    movsd T18(%rbp), %xmm5
    maxsd %xmm9, %xmm5
    movsd %xmm5, T18(%rbp)
.Lskip_dens:
    cmp $4, %rcx
    jne .Lskip_pres
    movsd T16(%rbp), %xmm5
    maxsd %xmm10, %xmm5
    movsd %xmm5, T16(%rbp)
    movsd T18(%rbp), %xmm5
    maxsd %xmm10, %xmm5
    movsd %xmm5, T18(%rbp)
.Lskip_pres:

    imul $56, %r10, %rdx
    lea (%rdx,%rax), %r11
    movsd T16(%rbp), %xmm5
    movsd %xmm5, (%r15,%r11)
    movsd T18(%rbp), %xmm5
    movsd %xmm5, (%r14,%r11)

    inc %rcx
    jmp .Lvar_loop
.Lvar_done:
    inc %r10
    jmp .Lpass1_loop
.Lpass1_done:

    /* ---------------- Pass 2: Riemann + viscosity ---------------- */
    xor %r10, %r10
.Lpass2_loop:
    cmp %rbx, %r10
    jg .Lpass2_done

    imul $56, %r10, %rax
    lea (%r15,%rax), %r8
    lea 1(%r10), %rdx
    imul $56, %rdx, %rax
    lea (%r14,%rax), %r9

    mov L_FLUX(%rbp), %rax
    imul $40, %r10, %rdx
    lea (%rax,%rdx), %r11

    movsd (%r8), %xmm0
    movsd (%r9), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r8), %xmm2
    movsd 32(%r9), %xmm3
    minsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    comisd %xmm8, %xmm0
    jb .Lface_zero

    movsd 40(%r8), %xmm0
    movsd 32(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, T0(%rbp)

    movsd 40(%r9), %xmm0
    movsd 32(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r9), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, T1(%rbp)

    movsd 8(%r8), %xmm0
    subsd T0(%rbp), %xmm0
    movsd 8(%r9), %xmm1
    subsd T1(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, T2(%rbp)

    movsd 8(%r8), %xmm0
    addsd T0(%rbp), %xmm0
    movsd 8(%r9), %xmm1
    addsd T1(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, T3(%rbp)

    movsd (%r8), %xmm0
    movsd %xmm0, T4(%rbp)
    movsd 8(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, T5(%rbp)
    movsd 16(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, T6(%rbp)
    movsd 24(%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, T7(%rbp)
    movsd 8(%r8), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd c_half(%rip), %xmm1
    addsd 48(%r8), %xmm1
    movsd %xmm1, T8(%rbp)

    movsd (%r9), %xmm0
    movsd %xmm0, T9(%rbp)
    movsd 8(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, T10(%rbp)
    movsd 16(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, T11(%rbp)
    movsd 24(%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, T12(%rbp)
    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd c_half(%rip), %xmm1
    addsd 48(%r9), %xmm1
    movsd %xmm1, T13(%rbp)

    movsd T5(%rbp), %xmm0
    movsd %xmm0, T14(%rbp)
    movsd T5(%rbp), %xmm0
    mulsd 8(%r8), %xmm0
    addsd 32(%r8), %xmm0
    movsd %xmm0, T15(%rbp)
    movsd T6(%rbp), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, T16(%rbp)
    movsd T7(%rbp), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, T17(%rbp)
    movsd T8(%rbp), %xmm0
    addsd 32(%r8), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, T18(%rbp)

    movsd T10(%rbp), %xmm0
    movsd %xmm0, T19(%rbp)
    movsd T10(%rbp), %xmm0
    mulsd 8(%r9), %xmm0
    addsd 32(%r9), %xmm0
    movsd %xmm0, T20(%rbp)
    movsd T11(%rbp), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, T21(%rbp)
    movsd T12(%rbp), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, T22(%rbp)
    movsd T13(%rbp), %xmm0
    addsd 32(%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, T23(%rbp)

    mov L_HYBRID(%rbp), %rax
    test %rax, %rax
    jz .Ldo_normal
    mov (%r13,%r10,8), %rcx
    mov 8(%r13,%r10,8), %rax
    or %rcx, %rax
    jz .Ldo_normal
    jmp .Ldo_hybrid

.Ldo_hybrid:
    movsd T2(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lcopy_FL
    movsd T3(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lcopy_FR
    jmp .Lh_hll

.Ldo_normal:
    movsd T2(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lcopy_FL
    movsd T3(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lcopy_FR

    movsd T2(%rbp), %xmm0
    subsd 8(%r8), %xmm0
    mulsd (%r8), %xmm0
    movsd %xmm0, T24(%rbp)

    movsd T3(%rbp), %xmm0
    subsd 8(%r9), %xmm0
    mulsd (%r9), %xmm0
    movsd %xmm0, T25(%rbp)

    movsd T25(%rbp), %xmm0
    mulsd 8(%r9), %xmm0
    movsd T24(%rbp), %xmm1
    mulsd 8(%r8), %xmm1
    subsd %xmm1, %xmm0
    addsd 32(%r8), %xmm0
    subsd 32(%r9), %xmm0
    movsd T25(%rbp), %xmm1
    subsd T24(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, T26(%rbp)

    movsd T26(%rbp), %xmm0
    subsd 8(%r8), %xmm0
    mulsd T24(%rbp), %xmm0
    addsd 32(%r8), %xmm0
    movsd %xmm0, T27(%rbp)

    movsd T26(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Ln_sideL
    jmp .Ln_sideR

.Lcopy_FL:
    movsd T14(%rbp), %xmm0
    movsd %xmm0, (%r11)
    movsd T15(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd T16(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd T17(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd T18(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lviscosity

.Lcopy_FR:
    movsd T19(%rbp), %xmm0
    movsd %xmm0, (%r11)
    movsd T20(%rbp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd T21(%rbp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd T22(%rbp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd T23(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lviscosity

.Lh_hll:
    movsd T3(%rbp), %xmm2
    movsd T2(%rbp), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, T24(%rbp)
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, T25(%rbp)

    movsd T14(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    movsd T19(%rbp), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd T9(%rbp), %xmm0
    subsd T4(%rbp), %xmm0
    mulsd T25(%rbp), %xmm0
    addsd %xmm0, %xmm6
    divsd T24(%rbp), %xmm6
    movsd %xmm6, (%r11)

    movsd T15(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    movsd T20(%rbp), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd T10(%rbp), %xmm0
    subsd T5(%rbp), %xmm0
    mulsd T25(%rbp), %xmm0
    addsd %xmm0, %xmm6
    divsd T24(%rbp), %xmm6
    movsd %xmm6, 8(%r11)

    movsd T16(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    movsd T21(%rbp), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd T11(%rbp), %xmm0
    subsd T6(%rbp), %xmm0
    mulsd T25(%rbp), %xmm0
    addsd %xmm0, %xmm6
    divsd T24(%rbp), %xmm6
    movsd %xmm6, 16(%r11)

    movsd T17(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    movsd T22(%rbp), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd T12(%rbp), %xmm0
    subsd T7(%rbp), %xmm0
    mulsd T25(%rbp), %xmm0
    addsd %xmm0, %xmm6
    divsd T24(%rbp), %xmm6
    movsd %xmm6, 24(%r11)

    movsd T18(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    movsd T23(%rbp), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd T13(%rbp), %xmm0
    subsd T8(%rbp), %xmm0
    mulsd T25(%rbp), %xmm0
    addsd %xmm0, %xmm6
    divsd T24(%rbp), %xmm6
    movsd %xmm6, 32(%r11)
    jmp .Lviscosity

.Ln_sideL:
    movsd T2(%rbp), %xmm2
    movsd %xmm2, %xmm3
    subsd 8(%r8), %xmm3
    movsd %xmm2, %xmm4
    subsd T26(%rbp), %xmm4
    movsd (%r8), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, T29(%rbp)

    movsd %xmm5, %xmm6
    mulsd T26(%rbp), %xmm6
    movsd %xmm6, T30(%rbp)

    movsd %xmm5, %xmm6
    mulsd 16(%r8), %xmm6
    movsd %xmm6, T31(%rbp)

    movsd %xmm5, %xmm6
    mulsd 24(%r8), %xmm6
    movsd %xmm6, T32(%rbp)

    movsd T8(%rbp), %xmm6
    mulsd %xmm3, %xmm6
    movsd T27(%rbp), %xmm7
    mulsd T26(%rbp), %xmm7
    addsd %xmm7, %xmm6
    movsd 32(%r8), %xmm7
    mulsd 8(%r8), %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, T33(%rbp)

    movsd T29(%rbp), %xmm0
    subsd T4(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T14(%rbp), %xmm0
    movsd %xmm0, (%r11)

    movsd T30(%rbp), %xmm0
    subsd T5(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T15(%rbp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd T31(%rbp), %xmm0
    subsd T6(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T16(%rbp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd T32(%rbp), %xmm0
    subsd T7(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T17(%rbp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd T33(%rbp), %xmm0
    subsd T8(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T18(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lviscosity

.Ln_sideR:
    movsd T3(%rbp), %xmm2
    movsd %xmm2, %xmm3
    subsd 8(%r9), %xmm3
    movsd %xmm2, %xmm4
    subsd T26(%rbp), %xmm4
    movsd (%r9), %xmm5
    mulsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, T29(%rbp)

    movsd %xmm5, %xmm6
    mulsd T26(%rbp), %xmm6
    movsd %xmm6, T30(%rbp)

    movsd %xmm5, %xmm6
    mulsd 16(%r9), %xmm6
    movsd %xmm6, T31(%rbp)

    movsd %xmm5, %xmm6
    mulsd 24(%r9), %xmm6
    movsd %xmm6, T32(%rbp)

    movsd T13(%rbp), %xmm6
    mulsd %xmm3, %xmm6
    movsd T27(%rbp), %xmm7
    mulsd T26(%rbp), %xmm7
    addsd %xmm7, %xmm6
    movsd 32(%r9), %xmm7
    mulsd 8(%r9), %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, T33(%rbp)

    movsd T29(%rbp), %xmm0
    subsd T9(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T19(%rbp), %xmm0
    movsd %xmm0, (%r11)

    movsd T30(%rbp), %xmm0
    subsd T10(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T20(%rbp), %xmm0
    movsd %xmm0, 8(%r11)

    movsd T31(%rbp), %xmm0
    subsd T11(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T21(%rbp), %xmm0
    movsd %xmm0, 16(%r11)

    movsd T32(%rbp), %xmm0
    subsd T12(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T22(%rbp), %xmm0
    movsd %xmm0, 24(%r11)

    movsd T33(%rbp), %xmm0
    subsd T13(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    addsd T23(%rbp), %xmm0
    movsd %xmm0, 32(%r11)
    jmp .Lviscosity

.Lface_zero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
    jmp .Lviscosity

.Lviscosity:
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm11
    je .Lvisc_skip

    lea 2(%r10), %rax
    imul $56, %rax, %rax
    lea (%r12,%rax), %rcx

    lea 3(%r10), %rax
    imul $56, %rax, %rax
    lea (%r12,%rax), %rdx

    movsd 8(%rcx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd c_zero(%rip), %xmm3
    maxsd %xmm2, %xmm3
    mulsd %xmm11, %xmm3
    movsd %xmm3, T24(%rbp)

    movsd (%rcx), %xmm0
    movsd (%rdx), %xmm1

    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    mulsd T24(%rbp), %xmm2
    movsd (%r11), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11)

    movsd %xmm0, %xmm2
    mulsd 8(%rcx), %xmm2
    movsd %xmm1, %xmm4
    mulsd 8(%rdx), %xmm4
    subsd %xmm4, %xmm2
    mulsd T24(%rbp), %xmm2
    movsd 8(%r11), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%r11)

    movsd %xmm0, %xmm2
    mulsd 16(%rcx), %xmm2
    movsd %xmm1, %xmm4
    mulsd 16(%rdx), %xmm4
    subsd %xmm4, %xmm2
    mulsd T24(%rbp), %xmm2
    movsd 16(%r11), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%r11)

    movsd %xmm0, %xmm2
    mulsd 24(%rcx), %xmm2
    movsd %xmm1, %xmm4
    mulsd 24(%rdx), %xmm4
    subsd %xmm4, %xmm2
    mulsd T24(%rbp), %xmm2
    movsd 24(%r11), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%r11)

    movsd 8(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rcx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd 24(%rcx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    mulsd c_half(%rip), %xmm2
    addsd 48(%rcx), %xmm2

    movsd 8(%rdx), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(%rdx), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(%rdx), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    mulsd c_half(%rip), %xmm4
    addsd 48(%rdx), %xmm4

    subsd %xmm4, %xmm2
    mulsd T24(%rbp), %xmm2
    movsd 32(%r11), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 32(%r11)

.Lvisc_skip:
    inc %r10
    jmp .Lpass2_loop
.Lpass2_done:

    mov %rbp, %rsp
    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

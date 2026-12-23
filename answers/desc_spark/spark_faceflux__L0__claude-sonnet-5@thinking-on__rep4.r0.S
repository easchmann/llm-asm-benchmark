# spark_faceflux - x86-64 AT&T syntax implementation
# SysV calling convention, SSE2 scalar double arithmetic only.

        .equ F_DENS, 0
        .equ F_VELX, 8
        .equ F_VELY, 16
        .equ F_VELZ, 24
        .equ F_PRES, 32
        .equ F_GAMC, 40
        .equ F_RHOE, 48

        .equ O_PREVP, 0
        .equ O_QM,    56
        .equ O_QP,    112
        .equ O_K1,    168
        .equ O_K2,    176
        .equ O_K1312, 184
        .equ O_K26,   192
        .equ O_KM76,  200
        .equ O_K116,  208
        .equ O_KM16,  216
        .equ O_K56,   224
        .equ O_B1,    232
        .equ O_B2,    240
        .equ O_B3,    248
        .equ O_UP,    256
        .equ O_UM,    264
        .equ O_RrL,   272
        .equ O_RuL,   280
        .equ O_RpL,   288
        .equ O_RrR,   296
        .equ O_RuR,   304
        .equ O_RpR,   312
        .equ O_RcL,   320
        .equ O_RcR,   328
        .equ O_RSL,   336
        .equ O_RSR,   344
        .equ O_Ru2L,  352
        .equ O_Ru2R,  360
        .equ O_Rqs,   368
        .equ O_RnL,   376
        .equ O_RdL,   384
        .equ O_RnR,   392
        .equ O_RdR,   400
        .equ O_Rps,   408
        .equ O_RS,    416
        .equ O_RUL,   424
        .equ O_RUR,   464
        .equ O_RFL,   504
        .equ O_RFR,   544
        .equ O_RUS,   584
        .equ FRAME_SIZE, 624

        .macro LOADQ xmmdst, idxreg, offset, field
        lea \offset+4(\idxreg), %rax
        imul $56, %rax
        movsd \field*8(%r13,%rax,1), \xmmdst
        .endm

        .macro CHECKSMALL val, zeroreg, smalllabel
        comisd %xmm12, \val
        jae 90f
        comisd \zeroreg, \val
        jbe 90f
        jmp \smalllabel
90:
        .endm

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
c_zero:     .double 0.0
c_one:      .double 1.0
c_two:      .double 2.0
c_three:    .double 3.0
c_four:     .double 4.0
c_five:     .double 5.0
c_six:      .double 6.0
c_eleven:   .double 11.0
c_negone:   .double -1.0
c_negseven: .double -7.0
c_025:      .double 0.25
c_050:      .double 0.5
c_075:      .double 0.75
c_085:      .double 0.85
c_p1:       .double 0.1
c_p3:       .double 0.3
c_p6:       .double 0.6
c_tiny99:   .double 1e-99
c_1e36:     .double 1e-36
c_13:       .double 13.0
c_12:       .double 12.0

        .text
        .globl spark_faceflux
        .type spark_faceflux,@function
spark_faceflux:
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15
        sub $FRAME_SIZE, %rsp

        mov %rdi, %r12
        mov %rsi, %r13
        mov %rdx, %r14
        mov %rcx, %rbx
        mov %r8,  %r15

        movsd %xmm0, %xmm12
        movsd %xmm1, %xmm13
        movsd %xmm2, %xmm14
        movsd %xmm3, %xmm15

        movsd c_085(%rip), %xmm0
        movsd c_075(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd %xmm0, O_K1(%rsp)

        movsd c_075(%rip), %xmm0
        movsd c_025(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd %xmm0, O_K2(%rsp)

        movsd c_13(%rip), %xmm0
        movsd c_12(%rip), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, O_K1312(%rsp)

        movsd c_two(%rip), %xmm0
        movsd c_six(%rip), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, O_K26(%rsp)

        movsd c_negseven(%rip), %xmm0
        movsd c_six(%rip), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, O_KM76(%rsp)

        movsd c_eleven(%rip), %xmm0
        movsd c_six(%rip), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, O_K116(%rsp)

        movsd c_negone(%rip), %xmm0
        movsd c_six(%rip), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, O_KM16(%rsp)

        movsd c_five(%rip), %xmm0
        movsd c_six(%rip), %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, O_K56(%rsp)

        mov $-1, %r9
.Lloop_top:
        cmp %r12, %r9
        jg .Lloop_end

        /* ---- flattening(q,c) -> xmm9 ---- */
        lea -1(%r9), %r10
        lea 1(%r9), %r11
        movsd c_one(%rip), %xmm9
.Lflat_loop:
        cmp %r11, %r10
        jg .Lflat_done

        LOADQ %xmm0, %r10, 1, 4
        LOADQ %xmm1, %r10, -1, 4
        subsd %xmm1, %xmm0
        andpd abs_mask(%rip), %xmm0

        LOADQ %xmm1, %r10, 2, 4
        LOADQ %xmm2, %r10, -2, 4
        subsd %xmm2, %xmm1
        andpd abs_mask(%rip), %xmm1

        movsd c_tiny99(%rip), %xmm2
        maxsd %xmm1, %xmm2
        movsd %xmm0, %xmm3
        divsd %xmm2, %xmm3

        LOADQ %xmm4, %r10, 0, 5
        LOADQ %xmm5, %r10, 0, 4
        mulsd %xmm5, %xmm4
        movsd %xmm0, %xmm5
        divsd %xmm4, %xmm5

        movsd c_085(%rip), %xmm6
        subsd %xmm3, %xmm6
        movsd O_K1(%rsp), %xmm7
        divsd %xmm7, %xmm6
        movsd c_one(%rip), %xmm7
        minsd %xmm7, %xmm6
        movsd c_zero(%rip), %xmm7
        maxsd %xmm7, %xmm6

        LOADQ %xmm8, %r10, 1, 1
        LOADQ %xmm4, %r10, -1, 1
        comisd %xmm4, %xmm8
        jb .Lflat_velxtrue
        movsd c_one(%rip), %xmm6
        jmp .Lflat_after
.Lflat_velxtrue:
        movsd c_075(%rip), %xmm2
        subsd %xmm5, %xmm2
        movsd O_K2(%rsp), %xmm3
        divsd %xmm3, %xmm2
        movsd c_one(%rip), %xmm3
        minsd %xmm3, %xmm2
        movsd c_zero(%rip), %xmm3
        maxsd %xmm3, %xmm2
        maxsd %xmm2, %xmm6
.Lflat_after:
        minsd %xmm6, %xmm9

        inc %r10
        jmp .Lflat_loop
.Lflat_done:

        /* ---- reconstruct(q,c,f=xmm9) -> O_QM,O_QP ---- */
        lea 2(%r9), %rax
        imul $56, %rax
        add %r13, %rax
        lea 3(%r9), %rcx
        imul $56, %rcx
        add %r13, %rcx
        lea 4(%r9), %rdx
        imul $56, %rdx
        add %r13, %rdx
        lea 5(%r9), %r8
        imul $56, %r8
        add %r13, %r8
        lea 6(%r9), %r11
        imul $56, %r11
        add %r13, %r11

        xor %r10, %r10
.Lrecon_vloop:
        cmp $6, %r10
        jg .Lrecon_vdone

        movsd (%rax,%r10,8), %xmm0
        movsd (%rcx,%r10,8), %xmm1
        movsd (%rdx,%r10,8), %xmm2
        movsd (%r8,%r10,8), %xmm3
        movsd (%r11,%r10,8), %xmm4

        /* b1 */
        movsd %xmm0, %xmm5
        movsd c_two(%rip), %xmm6
        mulsd %xmm1, %xmm6
        subsd %xmm6, %xmm5
        addsd %xmm2, %xmm5
        movsd %xmm0, %xmm6
        movsd c_four(%rip), %xmm7
        mulsd %xmm1, %xmm7
        subsd %xmm7, %xmm6
        movsd c_three(%rip), %xmm7
        mulsd %xmm2, %xmm7
        addsd %xmm7, %xmm6
        mulsd %xmm5, %xmm5
        movsd O_K1312(%rsp), %xmm7
        mulsd %xmm5, %xmm7
        mulsd %xmm6, %xmm6
        movsd c_025(%rip), %xmm8
        mulsd %xmm6, %xmm8
        addsd %xmm8, %xmm7
        movsd %xmm7, O_B1(%rsp)

        /* b2 */
        movsd %xmm1, %xmm5
        movsd c_two(%rip), %xmm6
        mulsd %xmm2, %xmm6
        subsd %xmm6, %xmm5
        addsd %xmm3, %xmm5
        movsd %xmm1, %xmm6
        subsd %xmm3, %xmm6
        mulsd %xmm5, %xmm5
        movsd O_K1312(%rsp), %xmm7
        mulsd %xmm5, %xmm7
        mulsd %xmm6, %xmm6
        movsd c_025(%rip), %xmm8
        mulsd %xmm6, %xmm8
        addsd %xmm8, %xmm7
        movsd %xmm7, O_B2(%rsp)

        /* b3 */
        movsd %xmm2, %xmm5
        movsd c_two(%rip), %xmm6
        mulsd %xmm3, %xmm6
        subsd %xmm6, %xmm5
        addsd %xmm4, %xmm5
        movsd c_three(%rip), %xmm6
        mulsd %xmm2, %xmm6
        movsd c_four(%rip), %xmm7
        mulsd %xmm3, %xmm7
        subsd %xmm7, %xmm6
        addsd %xmm4, %xmm6
        mulsd %xmm5, %xmm5
        movsd O_K1312(%rsp), %xmm7
        mulsd %xmm5, %xmm7
        mulsd %xmm6, %xmm6
        movsd c_025(%rip), %xmm8
        mulsd %xmm6, %xmm8
        addsd %xmm8, %xmm7
        movsd %xmm7, O_B3(%rsp)

        movsd O_B1(%rsp), %xmm5
        movsd O_B3(%rsp), %xmm6
        subsd %xmm6, %xmm5
        andpd abs_mask(%rip), %xmm5

        movsd O_B1(%rsp), %xmm6
        addsd c_1e36(%rip), %xmm6
        movsd %xmm5, %xmm7
        divsd %xmm6, %xmm7
        addsd c_one(%rip), %xmm7
        movsd %xmm7, O_B1(%rsp)

        movsd O_B2(%rsp), %xmm6
        addsd c_1e36(%rip), %xmm6
        movsd %xmm5, %xmm7
        divsd %xmm6, %xmm7
        addsd c_one(%rip), %xmm7
        movsd %xmm7, O_B2(%rsp)

        movsd O_B3(%rsp), %xmm6
        addsd c_1e36(%rip), %xmm6
        movsd %xmm5, %xmm7
        divsd %xmm6, %xmm7
        addsd c_one(%rip), %xmm7
        movsd %xmm7, O_B3(%rsp)

        /* up */
        movsd c_p1(%rip), %xmm5
        mulsd O_B1(%rsp), %xmm5
        movsd c_p6(%rip), %xmm6
        mulsd O_B2(%rsp), %xmm6
        movsd c_p3(%rip), %xmm7
        mulsd O_B3(%rsp), %xmm7
        movsd %xmm5, %xmm8
        addsd %xmm6, %xmm8
        addsd %xmm7, %xmm8
        movsd c_one(%rip), %xmm10
        divsd %xmm8, %xmm10

        movsd O_K26(%rsp), %xmm11
        mulsd %xmm0, %xmm11
        movsd O_KM76(%rsp), %xmm8
        mulsd %xmm1, %xmm8
        addsd %xmm8, %xmm11
        movsd O_K116(%rsp), %xmm8
        mulsd %xmm2, %xmm8
        addsd %xmm8, %xmm11
        mulsd %xmm5, %xmm11
        mulsd %xmm10, %xmm11

        movsd O_KM16(%rsp), %xmm5
        mulsd %xmm1, %xmm5
        movsd O_K56(%rsp), %xmm8
        mulsd %xmm2, %xmm8
        addsd %xmm8, %xmm5
        movsd O_K26(%rsp), %xmm8
        mulsd %xmm3, %xmm8
        addsd %xmm8, %xmm5
        mulsd %xmm6, %xmm5
        mulsd %xmm10, %xmm5
        addsd %xmm5, %xmm11

        movsd O_K26(%rsp), %xmm5
        mulsd %xmm2, %xmm5
        movsd O_K56(%rsp), %xmm8
        mulsd %xmm3, %xmm8
        addsd %xmm8, %xmm5
        movsd O_KM16(%rsp), %xmm8
        mulsd %xmm4, %xmm8
        addsd %xmm8, %xmm5
        mulsd %xmm7, %xmm5
        mulsd %xmm10, %xmm5
        addsd %xmm5, %xmm11

        movsd %xmm9, %xmm5
        mulsd %xmm11, %xmm5
        movsd c_one(%rip), %xmm6
        subsd %xmm9, %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movsd %xmm5, O_UP(%rsp)

        /* um */
        movsd c_p3(%rip), %xmm5
        mulsd O_B1(%rsp), %xmm5
        movsd c_p6(%rip), %xmm6
        mulsd O_B2(%rsp), %xmm6
        movsd c_p1(%rip), %xmm7
        mulsd O_B3(%rsp), %xmm7
        movsd %xmm5, %xmm8
        addsd %xmm6, %xmm8
        addsd %xmm7, %xmm8
        movsd c_one(%rip), %xmm10
        divsd %xmm8, %xmm10

        movsd O_KM16(%rsp), %xmm11
        mulsd %xmm0, %xmm11
        movsd O_K56(%rsp), %xmm8
        mulsd %xmm1, %xmm8
        addsd %xmm8, %xmm11
        movsd O_K26(%rsp), %xmm8
        mulsd %xmm2, %xmm8
        addsd %xmm8, %xmm11
        mulsd %xmm5, %xmm11
        mulsd %xmm10, %xmm11

        movsd O_K26(%rsp), %xmm5
        mulsd %xmm1, %xmm5
        movsd O_K56(%rsp), %xmm8
        mulsd %xmm2, %xmm8
        addsd %xmm8, %xmm5
        movsd O_KM16(%rsp), %xmm8
        mulsd %xmm3, %xmm8
        addsd %xmm8, %xmm5
        mulsd %xmm6, %xmm5
        mulsd %xmm10, %xmm5
        addsd %xmm5, %xmm11

        movsd O_K116(%rsp), %xmm5
        mulsd %xmm2, %xmm5
        movsd O_KM76(%rsp), %xmm8
        mulsd %xmm3, %xmm8
        addsd %xmm8, %xmm5
        movsd O_K26(%rsp), %xmm8
        mulsd %xmm4, %xmm8
        addsd %xmm8, %xmm5
        mulsd %xmm7, %xmm5
        mulsd %xmm10, %xmm5
        addsd %xmm5, %xmm11

        movsd %xmm9, %xmm5
        mulsd %xmm11, %xmm5
        movsd c_one(%rip), %xmm6
        subsd %xmm9, %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movsd %xmm5, O_UM(%rsp)

        movsd O_UP(%rsp), %xmm5
        subsd %xmm2, %xmm5
        movsd %xmm2, %xmm6
        movsd O_UM(%rsp), %xmm7
        subsd %xmm7, %xmm6
        mulsd %xmm6, %xmm5
        comisd c_zero(%rip), %xmm5
        ja .Lrecon_keep
        movsd %xmm2, O_UP(%rsp)
        movsd %xmm2, O_UM(%rsp)
.Lrecon_keep:
        movsd O_UP(%rsp), %xmm5
        movsd %xmm5, O_QP(%rsp,%r10,8)
        movsd O_UM(%rsp), %xmm5
        movsd %xmm5, O_QM(%rsp,%r10,8)

        inc %r10
        jmp .Lrecon_vloop
.Lrecon_vdone:

        movsd O_QP+F_DENS(%rsp), %xmm0
        maxsd %xmm13, %xmm0
        movsd %xmm0, O_QP+F_DENS(%rsp)
        movsd O_QP+F_PRES(%rsp), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, O_QP+F_PRES(%rsp)
        movsd O_QM+F_DENS(%rsp), %xmm0
        maxsd %xmm13, %xmm0
        movsd %xmm0, O_QM+F_DENS(%rsp)
        movsd O_QM+F_PRES(%rsp), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, O_QM+F_PRES(%rsp)

        cmp $0, %r9
        jl .Lskip_face

        /* hll flag */
        xor %eax, %eax
        cmp $0, %rbx
        je .Lhll_flag_done
        mov (%r14,%r9,8), %rcx
        mov 8(%r14,%r9,8), %rdx
        or %rdx, %rcx
        setne %al
.Lhll_flag_done:

        mov %r9, %r8
        imul $40, %r8
        add %r15, %r8

        movsd O_PREVP+F_DENS(%rsp), %xmm0
        movsd O_QM+F_DENS(%rsp), %xmm3
        movsd O_PREVP+F_PRES(%rsp), %xmm2
        movsd O_QM+F_PRES(%rsp), %xmm5
        movsd c_zero(%rip), %xmm7
        CHECKSMALL %xmm0, %xmm7, .Lriemann_small
        CHECKSMALL %xmm3, %xmm7, .Lriemann_small
        CHECKSMALL %xmm2, %xmm7, .Lriemann_small
        CHECKSMALL %xmm5, %xmm7, .Lriemann_small
        jmp .Lriemann_normal
.Lriemann_small:
        movsd c_zero(%rip), %xmm0
        movsd %xmm0, (%r8)
        movsd %xmm0, 8(%r8)
        movsd %xmm0, 16(%r8)
        movsd %xmm0, 24(%r8)
        movsd %xmm0, 32(%r8)
        jmp .Lriemann_done
.Lriemann_normal:
        movsd %xmm0, O_RrL(%rsp)
        movsd O_PREVP+F_VELX(%rsp), %xmm1
        movsd %xmm1, O_RuL(%rsp)
        movsd %xmm2, O_RpL(%rsp)
        movsd %xmm3, O_RrR(%rsp)
        movsd O_QM+F_VELX(%rsp), %xmm4
        movsd %xmm4, O_RuR(%rsp)
        movsd %xmm5, O_RpR(%rsp)

        movsd O_PREVP+F_GAMC(%rsp), %xmm0
        mulsd O_RpL(%rsp), %xmm0
        divsd O_RrL(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, O_RcL(%rsp)
        movsd O_QM+F_GAMC(%rsp), %xmm0
        mulsd O_RpR(%rsp), %xmm0
        divsd O_RrR(%rsp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, O_RcR(%rsp)

        movsd O_RuL(%rsp), %xmm0
        subsd O_RcL(%rsp), %xmm0
        movsd O_RuR(%rsp), %xmm1
        subsd O_RcR(%rsp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, O_RSL(%rsp)
        movsd O_RuL(%rsp), %xmm0
        addsd O_RcL(%rsp), %xmm0
        movsd O_RuR(%rsp), %xmm1
        addsd O_RcR(%rsp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, O_RSR(%rsp)

        movsd O_PREVP+F_VELX(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        movsd O_PREVP+F_VELY(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd O_PREVP+F_VELZ(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, O_Ru2L(%rsp)
        movsd O_QM+F_VELX(%rsp), %xmm0
        mulsd %xmm0, %xmm0
        movsd O_QM+F_VELY(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd O_QM+F_VELZ(%rsp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, O_Ru2R(%rsp)

        movsd O_RrL(%rsp), %xmm0
        movsd %xmm0, O_RUL+0(%rsp)
        movsd O_RrL(%rsp), %xmm0
        mulsd O_PREVP+F_VELX(%rsp), %xmm0
        movsd %xmm0, O_RUL+8(%rsp)
        movsd O_RrL(%rsp), %xmm0
        mulsd O_PREVP+F_VELY(%rsp), %xmm0
        movsd %xmm0, O_RUL+16(%rsp)
        movsd O_RrL(%rsp), %xmm0
        mulsd O_PREVP+F_VELZ(%rsp), %xmm0
        movsd %xmm0, O_RUL+24(%rsp)
        movsd c_050(%rip), %xmm0
        mulsd O_RrL(%rsp), %xmm0
        mulsd O_Ru2L(%rsp), %xmm0
        addsd O_PREVP+F_RHOE(%rsp), %xmm0
        movsd %xmm0, O_RUL+32(%rsp)

        movsd O_RrR(%rsp), %xmm0
        movsd %xmm0, O_RUR+0(%rsp)
        movsd O_RrR(%rsp), %xmm0
        mulsd O_QM+F_VELX(%rsp), %xmm0
        movsd %xmm0, O_RUR+8(%rsp)
        movsd O_RrR(%rsp), %xmm0
        mulsd O_QM+F_VELY(%rsp), %xmm0
        movsd %xmm0, O_RUR+16(%rsp)
        movsd O_RrR(%rsp), %xmm0
        mulsd O_QM+F_VELZ(%rsp), %xmm0
        movsd %xmm0, O_RUR+24(%rsp)
        movsd c_050(%rip), %xmm0
        mulsd O_RrR(%rsp), %xmm0
        mulsd O_Ru2R(%rsp), %xmm0
        addsd O_QM+F_RHOE(%rsp), %xmm0
        movsd %xmm0, O_RUR+32(%rsp)

        movsd O_RrL(%rsp), %xmm0
        mulsd O_RuL(%rsp), %xmm0
        movsd %xmm0, O_RFL+0(%rsp)
        movsd %xmm0, %xmm1
        mulsd O_RuL(%rsp), %xmm1
        addsd O_RpL(%rsp), %xmm1
        movsd %xmm1, O_RFL+8(%rsp)
        movsd %xmm0, %xmm1
        mulsd O_PREVP+F_VELY(%rsp), %xmm1
        movsd %xmm1, O_RFL+16(%rsp)
        movsd %xmm0, %xmm1
        mulsd O_PREVP+F_VELZ(%rsp), %xmm1
        movsd %xmm1, O_RFL+24(%rsp)
        movsd O_RUL+32(%rsp), %xmm1
        addsd O_RpL(%rsp), %xmm1
        mulsd O_RuL(%rsp), %xmm1
        movsd %xmm1, O_RFL+32(%rsp)

        movsd O_RrR(%rsp), %xmm0
        mulsd O_RuR(%rsp), %xmm0
        movsd %xmm0, O_RFR+0(%rsp)
        movsd %xmm0, %xmm1
        mulsd O_RuR(%rsp), %xmm1
        addsd O_RpR(%rsp), %xmm1
        movsd %xmm1, O_RFR+8(%rsp)
        movsd %xmm0, %xmm1
        mulsd O_QM+F_VELY(%rsp), %xmm1
        movsd %xmm1, O_RFR+16(%rsp)
        movsd %xmm0, %xmm1
        mulsd O_QM+F_VELZ(%rsp), %xmm1
        movsd %xmm1, O_RFR+24(%rsp)
        movsd O_RUR+32(%rsp), %xmm1
        addsd O_RpR(%rsp), %xmm1
        mulsd O_RuR(%rsp), %xmm1
        movsd %xmm1, O_RFR+32(%rsp)

        cmp $0, %eax
        jne .Lriemann_hll
        jmp .Lriemann_hllc

.Lriemann_hll:
        movsd O_RSL(%rsp), %xmm0
        comisd c_zero(%rip), %xmm0
        ja .Lhll_SLpos
        movsd O_RSR(%rsp), %xmm0
        comisd c_zero(%rip), %xmm0
        jb .Lhll_SRneg
        movsd O_RSR(%rsp), %xmm10
        movsd O_RSL(%rsp), %xmm11
        movsd %xmm10, %xmm9
        subsd %xmm11, %xmm9
        xor %rcx, %rcx
.Lhll_mid:
        movsd O_RFL(%rsp,%rcx,8), %xmm0
        mulsd %xmm10, %xmm0
        movsd O_RFR(%rsp,%rcx,8), %xmm1
        mulsd %xmm11, %xmm1
        subsd %xmm1, %xmm0
        movsd O_RUR(%rsp,%rcx,8), %xmm2
        subsd O_RUL(%rsp,%rcx,8), %xmm2
        mulsd %xmm10, %xmm2
        mulsd %xmm11, %xmm2
        addsd %xmm2, %xmm0
        divsd %xmm9, %xmm0
        movsd %xmm0, (%r8,%rcx,8)
        inc %rcx
        cmp $5, %rcx
        jl .Lhll_mid
        jmp .Lriemann_done
.Lhll_SLpos:
        xor %rcx, %rcx
.Lhll_copyFL:
        movsd O_RFL(%rsp,%rcx,8), %xmm0
        movsd %xmm0, (%r8,%rcx,8)
        inc %rcx
        cmp $5, %rcx
        jl .Lhll_copyFL
        jmp .Lriemann_done
.Lhll_SRneg:
        xor %rcx, %rcx
.Lhll_copyFR:
        movsd O_RFR(%rsp,%rcx,8), %xmm0
        movsd %xmm0, (%r8,%rcx,8)
        inc %rcx
        cmp $5, %rcx
        jl .Lhll_copyFR
        jmp .Lriemann_done

.Lriemann_hllc:
        movsd O_RSL(%rsp), %xmm0
        comisd c_zero(%rip), %xmm0
        jb .Lhllc_SLneg
        xor %rcx, %rcx
.Lhllc_copyFL:
        movsd O_RFL(%rsp,%rcx,8), %xmm0
        movsd %xmm0, (%r8,%rcx,8)
        inc %rcx
        cmp $5, %rcx
        jl .Lhllc_copyFL
        jmp .Lriemann_done
.Lhllc_SLneg:
        movsd O_RrR(%rsp), %xmm0
        mulsd O_RuR(%rsp), %xmm0
        movsd O_RSR(%rsp), %xmm1
        subsd O_RuR(%rsp), %xmm1
        mulsd %xmm1, %xmm0
        movsd O_RrL(%rsp), %xmm2
        mulsd O_RuL(%rsp), %xmm2
        movsd O_RSL(%rsp), %xmm3
        subsd O_RuL(%rsp), %xmm3
        mulsd %xmm3, %xmm2
        subsd %xmm2, %xmm0
        addsd O_RpL(%rsp), %xmm0
        subsd O_RpR(%rsp), %xmm0

        movsd O_RrR(%rsp), %xmm5
        mulsd %xmm1, %xmm5
        movsd O_RrL(%rsp), %xmm6
        mulsd %xmm3, %xmm6
        subsd %xmm6, %xmm5
        divsd %xmm5, %xmm0
        movsd %xmm0, O_Rqs(%rsp)

        movsd %xmm3, O_RnL(%rsp)
        movsd O_RSL(%rsp), %xmm7
        subsd %xmm0, %xmm7
        movsd %xmm7, O_RdL(%rsp)
        movsd %xmm1, O_RnR(%rsp)
        movsd O_RSR(%rsp), %xmm8
        subsd %xmm0, %xmm8
        movsd %xmm8, O_RdR(%rsp)

        movsd %xmm0, %xmm9
        subsd O_RuL(%rsp), %xmm9
        mulsd %xmm3, %xmm9
        mulsd O_RrL(%rsp), %xmm9
        addsd O_RpL(%rsp), %xmm9
        movsd %xmm9, O_Rps(%rsp)

        comisd c_zero(%rip), %xmm0
        jb .Lhllc_qsneg
        movsd O_PREVP+F_DENS(%rsp), %xmm2
        mulsd O_RnL(%rsp), %xmm2
        divsd O_RdL(%rsp), %xmm2
        movsd %xmm2, O_RUS+0(%rsp)
        mulsd %xmm0, %xmm2
        movsd %xmm2, O_RUS+8(%rsp)

        movsd O_RUL+16(%rsp), %xmm2
        mulsd O_RnL(%rsp), %xmm2
        divsd O_RdL(%rsp), %xmm2
        movsd %xmm2, O_RUS+16(%rsp)

        movsd O_RUL+24(%rsp), %xmm2
        mulsd O_RnL(%rsp), %xmm2
        divsd O_RdL(%rsp), %xmm2
        movsd %xmm2, O_RUS+24(%rsp)

        movsd O_RUL+32(%rsp), %xmm2
        mulsd O_RnL(%rsp), %xmm2
        divsd O_RdL(%rsp), %xmm2
        movsd O_Rps(%rsp), %xmm3
        mulsd %xmm0, %xmm3
        movsd O_RpL(%rsp), %xmm4
        mulsd O_RuL(%rsp), %xmm4
        subsd %xmm4, %xmm3
        divsd O_RdL(%rsp), %xmm3
        addsd %xmm3, %xmm2
        movsd %xmm2, O_RUS+32(%rsp)

        movsd O_RSL(%rsp), %xmm5
        movsd %xmm5, O_RS(%rsp)
        lea O_RUL(%rsp), %r10
        lea O_RFL(%rsp), %r11
        jmp .Lhllc_finish
.Lhllc_qsneg:
        movsd O_RSR(%rsp), %xmm2
        comisd c_zero(%rip), %xmm2
        jb .Lhllc_SRneg2
        movsd O_QM+F_DENS(%rsp), %xmm2
        mulsd O_RnR(%rsp), %xmm2
        divsd O_RdR(%rsp), %xmm2
        movsd %xmm2, O_RUS+0(%rsp)
        mulsd %xmm0, %xmm2
        movsd %xmm2, O_RUS+8(%rsp)

        movsd O_RUR+16(%rsp), %xmm2
        mulsd O_RnR(%rsp), %xmm2
        divsd O_RdR(%rsp), %xmm2
        movsd %xmm2, O_RUS+16(%rsp)

        movsd O_RUR+24(%rsp), %xmm2
        mulsd O_RnR(%rsp), %xmm2
        divsd O_RdR(%rsp), %xmm2
        movsd %xmm2, O_RUS+24(%rsp)

        movsd O_RUR+32(%rsp), %xmm2
        mulsd O_RnR(%rsp), %xmm2
        divsd O_RdR(%rsp), %xmm2
        movsd O_Rps(%rsp), %xmm3
        mulsd %xmm0, %xmm3
        movsd O_RpR(%rsp), %xmm4
        mulsd O_RuR(%rsp), %xmm4
        subsd %xmm4, %xmm3
        divsd O_RdR(%rsp), %xmm3
        addsd %xmm3, %xmm2
        movsd %xmm2, O_RUS+32(%rsp)

        movsd O_RSR(%rsp), %xmm5
        movsd %xmm5, O_RS(%rsp)
        lea O_RUR(%rsp), %r10
        lea O_RFR(%rsp), %r11
        jmp .Lhllc_finish
.Lhllc_SRneg2:
        xor %rcx, %rcx
.Lhllc_copyFR2:
        movsd O_RFR(%rsp,%rcx,8), %xmm0
        movsd %xmm0, (%r8,%rcx,8)
        inc %rcx
        cmp $5, %rcx
        jl .Lhllc_copyFR2
        jmp .Lriemann_done
.Lhllc_finish:
        movsd O_RS(%rsp), %xmm10
        xor %rcx, %rcx
.Lhllc_floop:
        movsd O_RUS(%rsp,%rcx,8), %xmm0
        movsd (%r10,%rcx,8), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm10, %xmm0
        movsd (%r11,%rcx,8), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, (%r8,%rcx,8)
        inc %rcx
        cmp $5, %rcx
        jl .Lhllc_floop
.Lriemann_done:

        /* viscosity */
        lea 3(%r9), %rax
        imul $56, %rax
        add %r13, %rax
        lea 4(%r9), %rcx
        imul $56, %rcx
        add %r13, %rcx

        movsd 8(%rax), %xmm0
        movsd 8(%rcx), %xmm1
        subsd %xmm1, %xmm0
        movsd c_zero(%rip), %xmm2
        maxsd %xmm2, %xmm0
        mulsd %xmm15, %xmm0

        movsd 8(%rax), %xmm1
        mulsd %xmm1, %xmm1
        movsd 16(%rax), %xmm2
        mulsd %xmm2, %xmm2
        addsd %xmm2, %xmm1
        movsd 24(%rax), %xmm2
        mulsd %xmm2, %xmm2
        addsd %xmm2, %xmm1
        movsd c_050(%rip), %xmm2
        mulsd %xmm1, %xmm2
        mulsd (%rax), %xmm2
        addsd 48(%rax), %xmm2
        movsd %xmm2, %xmm9

        movsd 8(%rcx), %xmm1
        mulsd %xmm1, %xmm1
        movsd 16(%rcx), %xmm2
        mulsd %xmm2, %xmm2
        addsd %xmm2, %xmm1
        movsd 24(%rcx), %xmm2
        mulsd %xmm2, %xmm2
        addsd %xmm2, %xmm1
        movsd c_050(%rip), %xmm2
        mulsd %xmm1, %xmm2
        mulsd (%rcx), %xmm2
        addsd 48(%rcx), %xmm2
        movsd %xmm2, %xmm10

        movsd (%rax), %xmm1
        subsd (%rcx), %xmm1
        mulsd %xmm0, %xmm1
        movsd (%r8), %xmm2
        addsd %xmm1, %xmm2
        movsd %xmm2, (%r8)

        movsd (%rax), %xmm1
        mulsd 8(%rax), %xmm1
        movsd (%rcx), %xmm2
        mulsd 8(%rcx), %xmm2
        subsd %xmm2, %xmm1
        mulsd %xmm0, %xmm1
        movsd 8(%r8), %xmm2
        addsd %xmm1, %xmm2
        movsd %xmm2, 8(%r8)

        movsd (%rax), %xmm1
        mulsd 16(%rax), %xmm1
        movsd (%rcx), %xmm2
        mulsd 16(%rcx), %xmm2
        subsd %xmm2, %xmm1
        mulsd %xmm0, %xmm1
        movsd 16(%r8), %xmm2
        addsd %xmm1, %xmm2
        movsd %xmm2, 16(%r8)

        movsd (%rax), %xmm1
        mulsd 24(%rax), %xmm1
        movsd (%rcx), %xmm2
        mulsd 24(%rcx), %xmm2
        subsd %xmm2, %xmm1
        mulsd %xmm0, %xmm1
        movsd 24(%r8), %xmm2
        addsd %xmm1, %xmm2
        movsd %xmm2, 24(%r8)

        movsd %xmm9, %xmm1
        subsd %xmm10, %xmm1
        mulsd %xmm0, %xmm1
        movsd 32(%r8), %xmm2
        addsd %xmm1, %xmm2
        movsd %xmm2, 32(%r8)

.Lskip_face:
        xor %rax, %rax
.Lcopy_loop:
        movsd O_QP(%rsp,%rax,8), %xmm0
        movsd %xmm0, O_PREVP(%rsp,%rax,8)
        inc %rax
        cmp $7, %rax
        jl .Lcopy_loop

        inc %r9
        jmp .Lloop_top
.Lloop_end:

        add $FRAME_SIZE, %rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        ret
        .size spark_faceflux, .-spark_faceflux

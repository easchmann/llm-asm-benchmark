/* ni_faceflux - x86-64 AT&T syntax, SysV ABI
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

        .equ TINY_OFF,       0
        .equ SMALLDENS_OFF,  8
        .equ SMALLPRES_OFF,  16
        .equ CVISC_OFF,      24
        .equ PREVP_OFF,      32
        .equ QM_OFF,         88
        .equ QP_OFF,         144
        .equ UL_OFF,         200
        .equ UR_OFF,         240
        .equ FL_OFF,         280
        .equ FR_OFF,         320
        .equ US_OFF,         360
        .equ UA_OFF,         400
        .equ UB_OFF,         440
        .equ B1_OFF,         480
        .equ B2_OFF,         488
        .equ B3_OFF,         496
        .equ FOUT_OFF,       504
        .equ SL_OFF,         544
        .equ SR_OFF,         552
        .equ FRAME_SIZE,     560

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
const_1e99:   .double 1e-99
const_085:    .double 0.85
const_010:    .double 0.10
const_075:    .double 0.75
const_050:    .double 0.5
const_1:      .double 1.0
const_2:      .double 2.0
const_3:      .double 3.0
const_4:      .double 4.0
const_5:      .double 5.0
const_6:      .double 6.0
const_7:      .double 7.0
const_11:     .double 11.0
const_13_12:  .double 1.0833333333333333
const_025:    .double 0.25
const_1e36:   .double 1e-36
const_01:     .double 0.1
const_03:     .double 0.3
const_06:     .double 0.6

        .text

        .macro CONS base, outp
        movsd   \base(%rsp), %xmm0
        movsd   \base+8(%rsp), %xmm1
        movsd   \base+16(%rsp), %xmm2
        movsd   \base+24(%rsp), %xmm3
        movsd   \base+48(%rsp), %xmm4
        movsd   %xmm0, \outp(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm5, \outp+8(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, \outp+16(%rsp)
        movsd   %xmm0, %xmm5
        mulsd   %xmm3, %xmm5
        movsd   %xmm5, \outp+24(%rsp)
        movsd   %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        mulsd   %xmm0, %xmm5
        mulsd   const_050(%rip), %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, \outp+32(%rsp)
        .endm

        .macro PHYS qbase, ubase, fbase
        movsd   \qbase+8(%rsp), %xmm0
        movsd   \ubase(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \fbase(%rsp)
        movsd   \ubase+8(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   \qbase+32(%rsp), %xmm1
        movsd   %xmm1, \fbase+8(%rsp)
        movsd   \ubase+16(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \fbase+16(%rsp)
        movsd   \ubase+24(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \fbase+24(%rsp)
        movsd   \ubase+32(%rsp), %xmm1
        addsd   \qbase+32(%rsp), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \fbase+32(%rsp)
        .endm

        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAME_SIZE, %rsp

        movq    %rdi, %r12      /* n */
        movq    %rsi, %r13      /* q */
        movq    %rdx, %r14      /* shock */
        movq    %rcx, %r9       /* hybrid */
        movq    %r8,  %r15      /* flux */

        movsd   %xmm0, TINY_OFF(%rsp)
        movsd   %xmm1, SMALLDENS_OFF(%rsp)
        movsd   %xmm2, SMALLPRES_OFF(%rsp)
        movsd   %xmm3, CVISC_OFF(%rsp)

        movq    $-1, %rbx
.Lloop:
        cmpq    %r12, %rbx
        jg      .Lloopend

        leaq    3(%rbx), %rax
        imulq   $56, %rax
        addq    %r13, %rax
        movq    %rax, %r11

        /* ---------------- flattening ---------------- */
        movsd   88(%r11), %xmm0
        movsd   -24(%r11), %xmm1
        subsd   %xmm1, %xmm0
        movsd   144(%r11), %xmm2
        movsd   -80(%r11), %xmm3
        subsd   %xmm3, %xmm2
        andpd   abs_mask(%rip), %xmm0
        andpd   abs_mask(%rip), %xmm2
        movsd   const_1e99(%rip), %xmm4
        maxsd   %xmm4, %xmm2
        movsd   %xmm0, %xmm5
        divsd   %xmm2, %xmm5

        movsd   40(%r11), %xmm6
        mulsd   32(%r11), %xmm6
        movsd   %xmm0, %xmm8
        divsd   %xmm6, %xmm8

        movsd   const_085(%rip), %xmm9
        subsd   %xmm5, %xmm9
        divsd   const_010(%rip), %xmm9
        minsd   const_1(%rip), %xmm9
        xorpd   %xmm10, %xmm10
        maxsd   %xmm10, %xmm9

        movsd   const_1(%rip), %xmm13

        movsd   64(%r11), %xmm11
        movsd   8(%r11), %xmm12
        comisd  %xmm12, %xmm11
        jb      .Ldo_fz
        jmp     .Lskip_fz
.Ldo_fz:
        movsd   const_075(%rip), %xmm10
        subsd   %xmm8, %xmm10
        divsd   const_050(%rip), %xmm10
        minsd   const_1(%rip), %xmm10
        maxsd   %xmm10, %xmm9
        movsd   %xmm9, %xmm13
.Lskip_fz:
        minsd   const_1(%rip), %xmm13

        movsd   const_1(%rip), %xmm14
        subsd   %xmm13, %xmm14

        /* ---------------- reconstruct ---------------- */
        movq    $0, %r10
.Lrecon_loop:
        cmpq    $56, %r10
        jge     .Lrecon_done

        movsd   -112(%r11,%r10,1), %xmm0
        movsd   -56(%r11,%r10,1), %xmm1
        movsd   (%r11,%r10,1), %xmm2
        movsd   56(%r11,%r10,1), %xmm3
        movsd   112(%r11,%r10,1), %xmm4

        /* cp1 */
        movsd   %xmm0, %xmm11
        mulsd   const_2(%rip), %xmm11
        movsd   %xmm1, %xmm12
        mulsd   const_7(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movsd   %xmm2, %xmm12
        mulsd   const_11(%rip), %xmm12
        addsd   %xmm12, %xmm11
        divsd   const_6(%rip), %xmm11
        movsd   %xmm11, %xmm5

        /* cp2 */
        movsd   %xmm1, %xmm11
        xorpd   %xmm12, %xmm12
        subsd   %xmm11, %xmm12
        movsd   %xmm2, %xmm11
        mulsd   const_5(%rip), %xmm11
        addsd   %xmm11, %xmm12
        movsd   %xmm3, %xmm11
        mulsd   const_2(%rip), %xmm11
        addsd   %xmm11, %xmm12
        divsd   const_6(%rip), %xmm12
        movsd   %xmm12, %xmm6

        /* cp3 */
        movsd   %xmm2, %xmm11
        mulsd   const_2(%rip), %xmm11
        movsd   %xmm3, %xmm12
        mulsd   const_5(%rip), %xmm12
        addsd   %xmm12, %xmm11
        subsd   %xmm4, %xmm11
        divsd   const_6(%rip), %xmm11
        movsd   %xmm11, %xmm7

        /* cm1 */
        movsd   %xmm0, %xmm11
        xorpd   %xmm12, %xmm12
        subsd   %xmm11, %xmm12
        movsd   %xmm1, %xmm11
        mulsd   const_5(%rip), %xmm11
        addsd   %xmm11, %xmm12
        movsd   %xmm2, %xmm11
        mulsd   const_2(%rip), %xmm11
        addsd   %xmm11, %xmm12
        divsd   const_6(%rip), %xmm12
        movsd   %xmm12, %xmm8

        /* cm2 */
        movsd   %xmm1, %xmm11
        mulsd   const_2(%rip), %xmm11
        movsd   %xmm2, %xmm12
        mulsd   const_5(%rip), %xmm12
        addsd   %xmm12, %xmm11
        subsd   %xmm3, %xmm11
        divsd   const_6(%rip), %xmm11
        movsd   %xmm11, %xmm9

        /* cm3 */
        movsd   %xmm2, %xmm11
        mulsd   const_11(%rip), %xmm11
        movsd   %xmm3, %xmm12
        mulsd   const_7(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movsd   %xmm4, %xmm12
        mulsd   const_2(%rip), %xmm12
        addsd   %xmm12, %xmm11
        divsd   const_6(%rip), %xmm11
        movsd   %xmm11, %xmm10

        /* b1 */
        movsd   %xmm1, %xmm11
        mulsd   const_2(%rip), %xmm11
        movsd   %xmm0, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm2, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   const_13_12(%rip), %xmm12
        movsd   %xmm1, %xmm15
        mulsd   const_4(%rip), %xmm15
        movsd   %xmm0, %xmm11
        subsd   %xmm15, %xmm11
        movsd   %xmm2, %xmm15
        mulsd   const_3(%rip), %xmm15
        addsd   %xmm15, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   const_025(%rip), %xmm11
        addsd   %xmm11, %xmm12
        movsd   %xmm12, B1_OFF(%rsp)

        /* b2 */
        movsd   %xmm2, %xmm11
        mulsd   const_2(%rip), %xmm11
        movsd   %xmm1, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm3, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   const_13_12(%rip), %xmm12
        movsd   %xmm1, %xmm15
        subsd   %xmm3, %xmm15
        mulsd   %xmm15, %xmm15
        mulsd   const_025(%rip), %xmm15
        addsd   %xmm15, %xmm12
        movsd   %xmm12, B2_OFF(%rsp)

        /* b3 */
        movsd   %xmm3, %xmm11
        mulsd   const_2(%rip), %xmm11
        movsd   %xmm2, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm4, %xmm12
        mulsd   %xmm12, %xmm12
        mulsd   const_13_12(%rip), %xmm12
        movsd   %xmm2, %xmm15
        mulsd   const_3(%rip), %xmm15
        movsd   %xmm3, %xmm11
        mulsd   const_4(%rip), %xmm11
        subsd   %xmm11, %xmm15
        addsd   %xmm4, %xmm15
        mulsd   %xmm15, %xmm15
        mulsd   const_025(%rip), %xmm15
        addsd   %xmm15, %xmm12
        movsd   %xmm12, B3_OFF(%rsp)

        movsd   B1_OFF(%rsp), %xmm11
        movsd   B3_OFF(%rsp), %xmm12
        subsd   %xmm12, %xmm11
        andpd   abs_mask(%rip), %xmm11

        movsd   B1_OFF(%rsp), %xmm12
        addsd   const_1e36(%rip), %xmm12
        movsd   %xmm11, %xmm15
        divsd   %xmm12, %xmm15
        addsd   const_1(%rip), %xmm15
        movsd   %xmm15, B1_OFF(%rsp)

        movsd   B2_OFF(%rsp), %xmm12
        addsd   const_1e36(%rip), %xmm12
        movsd   %xmm11, %xmm15
        divsd   %xmm12, %xmm15
        addsd   const_1(%rip), %xmm15
        movsd   %xmm15, B2_OFF(%rsp)

        movsd   B3_OFF(%rsp), %xmm12
        addsd   const_1e36(%rip), %xmm12
        movsd   %xmm11, %xmm15
        divsd   %xmm12, %xmm15
        addsd   const_1(%rip), %xmm15
        movsd   %xmm15, B3_OFF(%rsp)

        /* up */
        movsd   B1_OFF(%rsp), %xmm0
        mulsd   const_01(%rip), %xmm0
        movsd   B2_OFF(%rsp), %xmm1
        mulsd   const_06(%rip), %xmm1
        movsd   B3_OFF(%rsp), %xmm3
        mulsd   const_03(%rip), %xmm3
        movsd   %xmm0, %xmm4
        addsd   %xmm1, %xmm4
        addsd   %xmm3, %xmm4

        movsd   %xmm0, %xmm11
        mulsd   %xmm5, %xmm11
        movsd   %xmm1, %xmm12
        mulsd   %xmm6, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm3, %xmm12
        mulsd   %xmm7, %xmm12
        addsd   %xmm12, %xmm11
        divsd   %xmm4, %xmm11
        movsd   %xmm11, %xmm0

        /* um */
        movsd   B1_OFF(%rsp), %xmm1
        mulsd   const_03(%rip), %xmm1
        movsd   B2_OFF(%rsp), %xmm3
        mulsd   const_06(%rip), %xmm3
        movsd   B3_OFF(%rsp), %xmm4
        mulsd   const_01(%rip), %xmm4
        movsd   %xmm1, %xmm11
        addsd   %xmm3, %xmm11
        addsd   %xmm4, %xmm11

        movsd   %xmm1, %xmm12
        mulsd   %xmm8, %xmm12
        movsd   %xmm3, %xmm15
        mulsd   %xmm9, %xmm15
        addsd   %xmm15, %xmm12
        movsd   %xmm4, %xmm15
        mulsd   %xmm10, %xmm15
        addsd   %xmm15, %xmm12
        divsd   %xmm11, %xmm12
        movsd   %xmm12, %xmm1

        /* blend */
        movsd   %xmm13, %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm14, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   %xmm4, %xmm3

        movsd   %xmm13, %xmm5
        mulsd   %xmm0, %xmm5
        movsd   %xmm14, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5

        movsd   %xmm5, %xmm7
        subsd   %xmm2, %xmm7
        movsd   %xmm2, %xmm8
        subsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm7

        xorpd   %xmm9, %xmm9
        comisd  %xmm9, %xmm7
        jbe     .Lrecon_set_equal
        jmp     .Lrecon_store
.Lrecon_set_equal:
        movsd   %xmm2, %xmm3
        movsd   %xmm2, %xmm5
.Lrecon_store:
        movsd   %xmm3, QM_OFF(%rsp,%r10,1)
        movsd   %xmm5, QP_OFF(%rsp,%r10,1)

        addq    $8, %r10
        jmp     .Lrecon_loop
.Lrecon_done:

        movsd   QM_OFF(%rsp), %xmm0
        movsd   SMALLDENS_OFF(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, QM_OFF(%rsp)

        movsd   QM_OFF+32(%rsp), %xmm0
        movsd   SMALLPRES_OFF(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, QM_OFF+32(%rsp)

        movsd   QP_OFF(%rsp), %xmm0
        movsd   SMALLDENS_OFF(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, QP_OFF(%rsp)

        movsd   QP_OFF+32(%rsp), %xmm0
        movsd   SMALLPRES_OFF(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, QP_OFF+32(%rsp)

        /* ---------------- face (riemann + viscosity) ---------------- */
        cmpq    $0, %rbx
        jl      .Lskip_face

        movq    $0, %r10
        testq   %r9, %r9
        jz      .Lhll_flag_done
        movq    (%r14,%rbx,8), %rcx
        movq    8(%r14,%rbx,8), %rdx
        orq     %rdx, %rcx
        setnz   %r10b
.Lhll_flag_done:

        movsd   PREVP_OFF(%rsp), %xmm0
        movsd   QM_OFF(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   PREVP_OFF+32(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   QM_OFF+32(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   TINY_OFF(%rsp), %xmm1
        comisd  %xmm1, %xmm0
        jb      .Lriemann_zero

        movsd   PREVP_OFF+40(%rsp), %xmm2
        mulsd   PREVP_OFF+32(%rsp), %xmm2
        divsd   PREVP_OFF(%rsp), %xmm2
        sqrtsd  %xmm2, %xmm2

        movsd   QM_OFF+40(%rsp), %xmm3
        mulsd   QM_OFF+32(%rsp), %xmm3
        divsd   QM_OFF(%rsp), %xmm3
        sqrtsd  %xmm3, %xmm3

        movsd   PREVP_OFF+8(%rsp), %xmm4
        movsd   %xmm4, %xmm5
        subsd   %xmm2, %xmm5
        movsd   QM_OFF+8(%rsp), %xmm6
        movsd   %xmm6, %xmm7
        subsd   %xmm3, %xmm7
        minsd   %xmm7, %xmm5

        movsd   %xmm4, %xmm8
        addsd   %xmm2, %xmm8
        movsd   %xmm6, %xmm9
        addsd   %xmm3, %xmm9
        maxsd   %xmm9, %xmm8

        movsd   %xmm5, SL_OFF(%rsp)
        movsd   %xmm8, SR_OFF(%rsp)

        CONS PREVP_OFF, UL_OFF
        CONS QM_OFF, UR_OFF
        PHYS PREVP_OFF, UL_OFF, FL_OFF
        PHYS QM_OFF, UR_OFF, FR_OFF

        testq   %r10, %r10
        jnz     .Ldo_hll

        xorpd   %xmm1, %xmm1
        movsd   SL_OFF(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jae     .Luse_fl_hllc
        movsd   SR_OFF(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Luse_fr_hllc
        jmp     .Lcompute_star

.Luse_fl_hllc:
        movsd   FL_OFF(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp)
        movsd   FL_OFF+8(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+8(%rsp)
        movsd   FL_OFF+16(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+16(%rsp)
        movsd   FL_OFF+24(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+24(%rsp)
        movsd   FL_OFF+32(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+32(%rsp)
        jmp     .Lriemann_done

.Luse_fr_hllc:
        movsd   FR_OFF(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp)
        movsd   FR_OFF+8(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+8(%rsp)
        movsd   FR_OFF+16(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+16(%rsp)
        movsd   FR_OFF+24(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+24(%rsp)
        movsd   FR_OFF+32(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+32(%rsp)
        jmp     .Lriemann_done

.Lcompute_star:
        movsd   PREVP_OFF(%rsp), %xmm0
        movsd   SL_OFF(%rsp), %xmm1
        movsd   PREVP_OFF+8(%rsp), %xmm2
        movsd   %xmm1, %xmm3
        subsd   %xmm2, %xmm3
        mulsd   %xmm3, %xmm0
        movsd   %xmm0, %xmm13

        movsd   QM_OFF(%rsp), %xmm0
        movsd   SR_OFF(%rsp), %xmm1
        movsd   QM_OFF+8(%rsp), %xmm4
        movsd   %xmm1, %xmm3
        subsd   %xmm4, %xmm3
        mulsd   %xmm3, %xmm0
        movsd   %xmm0, %xmm14

        movsd   %xmm14, %xmm0
        mulsd   %xmm4, %xmm0
        movsd   %xmm13, %xmm1
        mulsd   %xmm2, %xmm1
        subsd   %xmm1, %xmm0
        addsd   PREVP_OFF+32(%rsp), %xmm0
        subsd   QM_OFF+32(%rsp), %xmm0
        movsd   %xmm14, %xmm1
        subsd   %xmm13, %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, %xmm15

        movsd   %xmm15, %xmm0
        subsd   %xmm2, %xmm0
        mulsd   %xmm13, %xmm0
        addsd   PREVP_OFF+32(%rsp), %xmm0
        movsd   %xmm0, %xmm9

        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm15
        jae     .Lstar_left
        jmp     .Lstar_right

.Lstar_left:
        movsd   SL_OFF(%rsp), %xmm0
        movsd   PREVP_OFF+8(%rsp), %xmm1
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        movsd   %xmm0, %xmm3
        subsd   %xmm15, %xmm3
        movsd   PREVP_OFF(%rsp), %xmm4
        movsd   %xmm4, %xmm5
        mulsd   %xmm2, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, US_OFF(%rsp)
        movsd   UL_OFF+16(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm3, %xmm6
        movsd   %xmm6, US_OFF+16(%rsp)
        movsd   UL_OFF+24(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm3, %xmm6
        movsd   %xmm6, US_OFF+24(%rsp)
        movsd   %xmm5, %xmm6
        mulsd   %xmm15, %xmm6
        movsd   %xmm6, US_OFF+8(%rsp)
        movsd   UL_OFF+32(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm9, %xmm7
        mulsd   %xmm15, %xmm7
        addsd   %xmm7, %xmm6
        movsd   PREVP_OFF+32(%rsp), %xmm7
        mulsd   %xmm1, %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm3, %xmm6
        movsd   %xmm6, US_OFF+32(%rsp)

        movq    $0, %r8
.Lstar_left_loop:
        cmpq    $40, %r8
        jge     .Lriemann_done
        movsd   US_OFF(%rsp,%r8,1), %xmm0
        movsd   UL_OFF(%rsp,%r8,1), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   SL_OFF(%rsp), %xmm0
        addsd   FL_OFF(%rsp,%r8,1), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp,%r8,1)
        addq    $8, %r8
        jmp     .Lstar_left_loop

.Lstar_right:
        movsd   SR_OFF(%rsp), %xmm0
        movsd   QM_OFF+8(%rsp), %xmm1
        movsd   %xmm0, %xmm2
        subsd   %xmm1, %xmm2
        movsd   %xmm0, %xmm3
        subsd   %xmm15, %xmm3
        movsd   QM_OFF(%rsp), %xmm4
        movsd   %xmm4, %xmm5
        mulsd   %xmm2, %xmm5
        divsd   %xmm3, %xmm5
        movsd   %xmm5, US_OFF(%rsp)
        movsd   UR_OFF+16(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm3, %xmm6
        movsd   %xmm6, US_OFF+16(%rsp)
        movsd   UR_OFF+24(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        divsd   %xmm3, %xmm6
        movsd   %xmm6, US_OFF+24(%rsp)
        movsd   %xmm5, %xmm6
        mulsd   %xmm15, %xmm6
        movsd   %xmm6, US_OFF+8(%rsp)
        movsd   UR_OFF+32(%rsp), %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm9, %xmm7
        mulsd   %xmm15, %xmm7
        addsd   %xmm7, %xmm6
        movsd   QM_OFF+32(%rsp), %xmm7
        mulsd   %xmm1, %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm3, %xmm6
        movsd   %xmm6, US_OFF+32(%rsp)

        movq    $0, %r8
.Lstar_right_loop:
        cmpq    $40, %r8
        jge     .Lriemann_done
        movsd   US_OFF(%rsp,%r8,1), %xmm0
        movsd   UR_OFF(%rsp,%r8,1), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   SR_OFF(%rsp), %xmm0
        addsd   FR_OFF(%rsp,%r8,1), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp,%r8,1)
        addq    $8, %r8
        jmp     .Lstar_right_loop

.Ldo_hll:
        xorpd   %xmm1, %xmm1
        movsd   SL_OFF(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        ja      .Luse_fl_hll
        movsd   SR_OFF(%rsp), %xmm0
        comisd  %xmm1, %xmm0
        jb      .Luse_fr_hll

        movsd   SR_OFF(%rsp), %xmm9
        movsd   SL_OFF(%rsp), %xmm10
        movsd   %xmm9, %xmm11
        mulsd   %xmm10, %xmm11
        movsd   %xmm9, %xmm12
        subsd   %xmm10, %xmm12
        movq    $0, %r8
.Lhll_blend_loop:
        cmpq    $40, %r8
        jge     .Lhll_blend_done
        movsd   FL_OFF(%rsp,%r8,1), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   FR_OFF(%rsp,%r8,1), %xmm1
        mulsd   %xmm10, %xmm1
        subsd   %xmm1, %xmm0
        movsd   UR_OFF(%rsp,%r8,1), %xmm2
        movsd   UL_OFF(%rsp,%r8,1), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm11, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm12, %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp,%r8,1)
        addq    $8, %r8
        jmp     .Lhll_blend_loop
.Lhll_blend_done:
        jmp     .Lriemann_done

.Luse_fl_hll:
        movsd   FL_OFF(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp)
        movsd   FL_OFF+8(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+8(%rsp)
        movsd   FL_OFF+16(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+16(%rsp)
        movsd   FL_OFF+24(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+24(%rsp)
        movsd   FL_OFF+32(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+32(%rsp)
        jmp     .Lriemann_done

.Luse_fr_hll:
        movsd   FR_OFF(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp)
        movsd   FR_OFF+8(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+8(%rsp)
        movsd   FR_OFF+16(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+16(%rsp)
        movsd   FR_OFF+24(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+24(%rsp)
        movsd   FR_OFF+32(%rsp), %xmm0
        movsd   %xmm0, FOUT_OFF+32(%rsp)
        jmp     .Lriemann_done

.Lriemann_zero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp)
        movsd   %xmm0, FOUT_OFF+8(%rsp)
        movsd   %xmm0, FOUT_OFF+16(%rsp)
        movsd   %xmm0, FOUT_OFF+24(%rsp)
        movsd   %xmm0, FOUT_OFF+32(%rsp)

.Lriemann_done:
        movsd   CVISC_OFF(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        je      .Lskip_viscosity

        movsd   -48(%r11), %xmm2
        movsd   8(%r11), %xmm3
        subsd   %xmm3, %xmm2
        xorpd   %xmm4, %xmm4
        maxsd   %xmm4, %xmm2
        mulsd   %xmm0, %xmm2

        movsd   -56(%r11), %xmm5
        movsd   -48(%r11), %xmm6
        movsd   -40(%r11), %xmm7
        movsd   -32(%r11), %xmm8
        movsd   -8(%r11), %xmm10
        movsd   %xmm5, UA_OFF(%rsp)
        movsd   %xmm5, %xmm11
        mulsd   %xmm6, %xmm11
        movsd   %xmm11, UA_OFF+8(%rsp)
        movsd   %xmm5, %xmm11
        mulsd   %xmm7, %xmm11
        movsd   %xmm11, UA_OFF+16(%rsp)
        movsd   %xmm5, %xmm11
        mulsd   %xmm8, %xmm11
        movsd   %xmm11, UA_OFF+24(%rsp)
        movsd   %xmm6, %xmm11
        mulsd   %xmm6, %xmm11
        movsd   %xmm7, %xmm12
        mulsd   %xmm7, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm8, %xmm12
        mulsd   %xmm8, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm5, %xmm11
        mulsd   const_050(%rip), %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, UA_OFF+32(%rsp)

        movsd   (%r11), %xmm5
        movsd   8(%r11), %xmm6
        movsd   16(%r11), %xmm7
        movsd   24(%r11), %xmm8
        movsd   48(%r11), %xmm10
        movsd   %xmm5, UB_OFF(%rsp)
        movsd   %xmm5, %xmm11
        mulsd   %xmm6, %xmm11
        movsd   %xmm11, UB_OFF+8(%rsp)
        movsd   %xmm5, %xmm11
        mulsd   %xmm7, %xmm11
        movsd   %xmm11, UB_OFF+16(%rsp)
        movsd   %xmm5, %xmm11
        mulsd   %xmm8, %xmm11
        movsd   %xmm11, UB_OFF+24(%rsp)
        movsd   %xmm6, %xmm11
        mulsd   %xmm6, %xmm11
        movsd   %xmm7, %xmm12
        mulsd   %xmm7, %xmm12
        addsd   %xmm12, %xmm11
        movsd   %xmm8, %xmm12
        mulsd   %xmm8, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm5, %xmm11
        mulsd   const_050(%rip), %xmm11
        addsd   %xmm10, %xmm11
        movsd   %xmm11, UB_OFF+32(%rsp)

        movq    $0, %r8
.Lvisc_loop:
        cmpq    $40, %r8
        jge     .Lvisc_done
        movsd   UA_OFF(%rsp,%r8,1), %xmm0
        movsd   UB_OFF(%rsp,%r8,1), %xmm1
        subsd   %xmm1, %xmm0
        mulsd   %xmm2, %xmm0
        addsd   FOUT_OFF(%rsp,%r8,1), %xmm0
        movsd   %xmm0, FOUT_OFF(%rsp,%r8,1)
        addq    $8, %r8
        jmp     .Lvisc_loop
.Lvisc_done:
.Lskip_viscosity:
        movq    %rbx, %rax
        imulq   $40, %rax
        addq    %r15, %rax
        movsd   FOUT_OFF(%rsp), %xmm0
        movsd   %xmm0, (%rax)
        movsd   FOUT_OFF+8(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   FOUT_OFF+16(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   FOUT_OFF+24(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   FOUT_OFF+32(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)

.Lskip_face:
        movq    $0, %r8
.Lcopy_prevp_loop:
        cmpq    $56, %r8
        jge     .Lcopy_prevp_done
        movsd   QP_OFF(%rsp,%r8,1), %xmm0
        movsd   %xmm0, PREVP_OFF(%rsp,%r8,1)
        addq    $8, %r8
        jmp     .Lcopy_prevp_loop
.Lcopy_prevp_done:

        incq    %rbx
        jmp     .Lloop

.Lloopend:
        addq    $FRAME_SIZE, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size ni_faceflux, .-ni_faceflux

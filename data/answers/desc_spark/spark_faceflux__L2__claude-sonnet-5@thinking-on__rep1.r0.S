/* spark_faceflux: x86-64 SysV, AT&T syntax, SSE2 only. */

        .section .rodata
        .align 16
ABSMASK:        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
THIRD:          .double 0.3333333333333333
SIXTH:          .double 0.16666666666666666
C5_6:           .double 0.8333333333333334
C7_6:           .double 1.1666666666666667
C11_6:          .double 1.8333333333333333
C2:             .double 2.0
C3:             .double 3.0
C4:             .double 4.0
C13_12:         .double 1.0833333333333333
C025:           .double 0.25
ONE:            .double 1.0
ZERO:           .double 0.0
HALF:           .double 0.5
EPS36:          .double 1e-36
ETA:            .double 1e-99
C085:           .double 0.85
C075:           .double 0.75
INV010:         .double 10.0
INV050:         .double 2.0
GP1:            .double 0.1
GP2:            .double 0.6
GP3:            .double 0.3
GM1:            .double 0.3
GM2:            .double 0.6
GM3:            .double 0.1

        /* Loop-A (flattening / WENO) scratch offsets, reuse of work area */
        .equ WA_P1,0
        .equ WA_P2,8
        .equ WA_P3,16
        .equ WA_M1,24
        .equ WA_M2,32
        .equ WA_M3,40
        .equ WA_B1,48
        .equ WA_B2,56
        .equ WA_B3,64
        .equ WA_T5,72
        .equ WA_AP1,80
        .equ WA_AP2,88
        .equ WA_AP3,96
        .equ WA_AM1,104
        .equ WA_AM2,112
        .equ WA_AM3,120

        /* Loop-B (Riemann / face) scratch offsets, reuse of same work area */
        .equ FB_RHOL,0
        .equ FB_UL,8
        .equ FB_VL,16
        .equ FB_WL,24
        .equ FB_PL,32
        .equ FB_GL,40
        .equ FB_EPSL,48
        .equ FB_RHOR,56
        .equ FB_UR,64
        .equ FB_VR,72
        .equ FB_WR,80
        .equ FB_PR,88
        .equ FB_GR,96
        .equ FB_EPSR,104
        .equ FB_EL,112
        .equ FB_ER,120
        .equ FB_SL,128
        .equ FB_SR,136
        .equ FB_QST,144
        .equ FB_PST,152
        .equ FB_NL,160
        .equ FB_NR,168
        .equ FB_DL,176
        .equ FB_DR,184
        .equ FB_FLv,192
        .equ FB_FRv,232
        .equ FB_ULv,272
        .equ FB_URv,312
        .equ FB_USLv,352
        .equ FB_USRv,392
        .equ FB_HFLAG,432
        .equ FB_VNU,448
        .equ FB_EVA,456
        .equ FB_EVB,464
        .equ WORKSIZE,480

/* FTILDE base : computes f~_j for the cell whose field-0 pointer is in \base.
   Result in %xmm0. Clobbers %xmm0-%xmm6. */
        .macro FTILDE base
        movsd -80(\base), %xmm0
        movsd -24(\base), %xmm1
        movsd 32(\base), %xmm2
        movsd 88(\base), %xmm3
        movsd 144(\base), %xmm4
        movapd %xmm3, %xmm5
        subsd %xmm1, %xmm5
        andpd ABSMASK(%rip), %xmm5
        movapd %xmm4, %xmm6
        subsd %xmm0, %xmm6
        andpd ABSMASK(%rip), %xmm6
        movsd ETA(%rip), %xmm0
        maxsd %xmm0, %xmm6
        movapd %xmm5, %xmm0
        divsd %xmm6, %xmm0
        movsd 40(\base), %xmm6
        mulsd %xmm2, %xmm6
        movapd %xmm5, %xmm1
        divsd %xmm6, %xmm1
        movsd C085(%rip), %xmm2
        subsd %xmm0, %xmm2
        mulsd INV010(%rip), %xmm2
        minsd ONE(%rip), %xmm2
        maxsd ZERO(%rip), %xmm2
        movsd C075(%rip), %xmm3
        subsd %xmm1, %xmm3
        mulsd INV050(%rip), %xmm3
        minsd ONE(%rip), %xmm3
        maxsd ZERO(%rip), %xmm3
        maxsd %xmm3, %xmm2
        movsd -48(\base), %xmm3
        movsd 64(\base), %xmm4
        comisd %xmm3, %xmm4
        jb .Lft_true\@
        movsd ONE(%rip), %xmm0
        jmp .Lft_done\@
.Lft_true\@:
        movapd %xmm2, %xmm0
.Lft_done\@:
        .endm

        .text
        .globl spark_faceflux
spark_faceflux:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15
        mov %rsp, %r10

        movapd %xmm0, %xmm12
        movapd %xmm1, %xmm13
        movapd %xmm2, %xmm14
        movapd %xmm3, %xmm15

        mov %rdi, %rbx
        mov %rsi, %r12
        mov %rdx, %rbp
        mov %r8, %r15

        lea 2(%rbx), %rax
        imul $112, %rax
        add $15, %rax
        and $-16, %rax
        sub %rax, %rsp
        mov %rsp, %r13

        mov %r13, %r14
        lea 2(%rbx), %rdx
        imul $56, %rdx
        add %rdx, %r14

        sub $WORKSIZE, %rsp
        mov %rsp, %r11

        /* ---------------- Loop A: flattening + WENO reconstruction ---------------- */
        mov $0, %r9
.LloopA:
        lea 2(%rbx), %rax
        cmp %rax, %r9
        jge .LloopA_end

        lea 3(%r9), %r8
        imul $56, %r8
        add %r12, %r8

        mov %r8, %rax
        sub $56, %rax
        mov %r8, %rdx
        add $56, %rdx

        FTILDE %rax
        movapd %xmm0, %xmm9
        FTILDE %r8
        minsd %xmm0, %xmm9
        FTILDE %rdx
        minsd %xmm0, %xmm9

        mov %r9, %rax
        imul $56, %rax
        add %r13, %rax
        mov %r9, %rdx
        imul $56, %rdx
        add %r14, %rdx

        mov $0, %rsi
.LvarLoop:
        cmp $7, %rsi
        jge .LvarLoop_end

        movsd -112(%r8,%rsi,8), %xmm0
        movsd -56(%r8,%rsi,8), %xmm1
        movsd (%r8,%rsi,8), %xmm2
        movsd 56(%r8,%rsi,8), %xmm3
        movsd 112(%r8,%rsi,8), %xmm4

        movsd THIRD(%rip), %xmm5
        mulsd %xmm0, %xmm5
        movsd C7_6(%rip), %xmm6
        mulsd %xmm1, %xmm6
        subsd %xmm6, %xmm5
        movsd C11_6(%rip), %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movsd %xmm5, WA_P1(%r11)

        movsd C5_6(%rip), %xmm5
        mulsd %xmm2, %xmm5
        movsd SIXTH(%rip), %xmm6
        mulsd %xmm1, %xmm6
        subsd %xmm6, %xmm5
        movsd THIRD(%rip), %xmm6
        mulsd %xmm3, %xmm6
        addsd %xmm6, %xmm5
        movsd %xmm5, WA_P2(%r11)

        movsd THIRD(%rip), %xmm5
        mulsd %xmm2, %xmm5
        movsd C5_6(%rip), %xmm6
        mulsd %xmm3, %xmm6
        addsd %xmm6, %xmm5
        movsd SIXTH(%rip), %xmm6
        mulsd %xmm4, %xmm6
        subsd %xmm6, %xmm5
        movsd %xmm5, WA_P3(%r11)

        movsd C5_6(%rip), %xmm5
        mulsd %xmm1, %xmm5
        movsd SIXTH(%rip), %xmm6
        mulsd %xmm0, %xmm6
        subsd %xmm6, %xmm5
        movsd THIRD(%rip), %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movsd %xmm5, WA_M1(%r11)

        movsd THIRD(%rip), %xmm5
        mulsd %xmm1, %xmm5
        movsd C5_6(%rip), %xmm6
        mulsd %xmm2, %xmm6
        addsd %xmm6, %xmm5
        movsd SIXTH(%rip), %xmm6
        mulsd %xmm3, %xmm6
        subsd %xmm6, %xmm5
        movsd %xmm5, WA_M2(%r11)

        movsd C11_6(%rip), %xmm5
        mulsd %xmm2, %xmm5
        movsd C7_6(%rip), %xmm6
        mulsd %xmm3, %xmm6
        subsd %xmm6, %xmm5
        movsd THIRD(%rip), %xmm6
        mulsd %xmm4, %xmm6
        addsd %xmm6, %xmm5
        movsd %xmm5, WA_M3(%r11)

        movsd %xmm0, %xmm5
        movsd C2(%rip), %xmm6
        mulsd %xmm1, %xmm6
        subsd %xmm6, %xmm5
        addsd %xmm2, %xmm5
        movsd %xmm0, %xmm7
        movsd C4(%rip), %xmm8
        mulsd %xmm1, %xmm8
        subsd %xmm8, %xmm7
        movsd C3(%rip), %xmm8
        mulsd %xmm2, %xmm8
        addsd %xmm8, %xmm7
        mulsd %xmm5, %xmm5
        movsd C13_12(%rip), %xmm6
        mulsd %xmm5, %xmm6
        mulsd %xmm7, %xmm7
        movsd C025(%rip), %xmm8
        mulsd %xmm7, %xmm8
        addsd %xmm8, %xmm6
        movsd %xmm6, WA_B1(%r11)

        movsd %xmm1, %xmm5
        movsd C2(%rip), %xmm6
        mulsd %xmm2, %xmm6
        subsd %xmm6, %xmm5
        addsd %xmm3, %xmm5
        movsd %xmm1, %xmm7
        subsd %xmm3, %xmm7
        mulsd %xmm5, %xmm5
        movsd C13_12(%rip), %xmm6
        mulsd %xmm5, %xmm6
        mulsd %xmm7, %xmm7
        movsd C025(%rip), %xmm8
        mulsd %xmm7, %xmm8
        addsd %xmm8, %xmm6
        movsd %xmm6, WA_B2(%r11)

        movsd %xmm2, %xmm5
        movsd C2(%rip), %xmm6
        mulsd %xmm3, %xmm6
        subsd %xmm6, %xmm5
        addsd %xmm4, %xmm5
        movsd C3(%rip), %xmm7
        mulsd %xmm2, %xmm7
        movsd C4(%rip), %xmm8
        mulsd %xmm3, %xmm8
        subsd %xmm8, %xmm7
        addsd %xmm4, %xmm7
        mulsd %xmm5, %xmm5
        movsd C13_12(%rip), %xmm6
        mulsd %xmm5, %xmm6
        mulsd %xmm7, %xmm7
        movsd C025(%rip), %xmm8
        mulsd %xmm7, %xmm8
        addsd %xmm8, %xmm6
        movsd %xmm6, WA_B3(%r11)

        movsd WA_B1(%r11), %xmm5
        movsd WA_B3(%r11), %xmm6
        subsd %xmm6, %xmm5
        andpd ABSMASK(%rip), %xmm5
        movsd %xmm5, WA_T5(%r11)

        movsd WA_B1(%r11), %xmm5
        addsd EPS36(%rip), %xmm5
        movsd WA_T5(%r11), %xmm6
        divsd %xmm5, %xmm6
        movsd ONE(%rip), %xmm7
        addsd %xmm6, %xmm7
        movsd GP1(%rip), %xmm5
        mulsd %xmm7, %xmm5
        movsd %xmm5, WA_AP1(%r11)
        movsd GM1(%rip), %xmm6
        mulsd %xmm7, %xmm6
        movsd %xmm6, WA_AM1(%r11)

        movsd WA_B2(%r11), %xmm5
        addsd EPS36(%rip), %xmm5
        movsd WA_T5(%r11), %xmm6
        divsd %xmm5, %xmm6
        movsd ONE(%rip), %xmm7
        addsd %xmm6, %xmm7
        movsd GP2(%rip), %xmm5
        mulsd %xmm7, %xmm5
        movsd %xmm5, WA_AP2(%r11)
        movsd GM2(%rip), %xmm6
        mulsd %xmm7, %xmm6
        movsd %xmm6, WA_AM2(%r11)

        movsd WA_B3(%r11), %xmm5
        addsd EPS36(%rip), %xmm5
        movsd WA_T5(%r11), %xmm6
        divsd %xmm5, %xmm6
        movsd ONE(%rip), %xmm7
        addsd %xmm6, %xmm7
        movsd GP3(%rip), %xmm5
        mulsd %xmm7, %xmm5
        movsd %xmm5, WA_AP3(%r11)
        movsd GM3(%rip), %xmm6
        mulsd %xmm7, %xmm6
        movsd %xmm6, WA_AM3(%r11)

        movsd WA_AP1(%r11), %xmm0
        movsd WA_P1(%r11), %xmm1
        mulsd %xmm1, %xmm0
        movsd WA_AP2(%r11), %xmm1
        movsd WA_P2(%r11), %xmm5
        mulsd %xmm5, %xmm1
        addsd %xmm1, %xmm0
        movsd WA_AP3(%r11), %xmm1
        movsd WA_P3(%r11), %xmm5
        mulsd %xmm5, %xmm1
        addsd %xmm1, %xmm0
        movsd WA_AP1(%r11), %xmm1
        movsd WA_AP2(%r11), %xmm5
        addsd %xmm5, %xmm1
        movsd WA_AP3(%r11), %xmm5
        addsd %xmm5, %xmm1
        divsd %xmm1, %xmm0

        movapd %xmm9, %xmm3
        mulsd %xmm0, %xmm3
        movsd ONE(%rip), %xmm4
        subsd %xmm9, %xmm4
        mulsd %xmm2, %xmm4
        addsd %xmm4, %xmm3

        movsd WA_AM1(%r11), %xmm0
        movsd WA_M1(%r11), %xmm1
        mulsd %xmm1, %xmm0
        movsd WA_AM2(%r11), %xmm1
        movsd WA_M2(%r11), %xmm5
        mulsd %xmm5, %xmm1
        addsd %xmm1, %xmm0
        movsd WA_AM3(%r11), %xmm1
        movsd WA_M3(%r11), %xmm5
        mulsd %xmm5, %xmm1
        addsd %xmm1, %xmm0
        movsd WA_AM1(%r11), %xmm1
        movsd WA_AM2(%r11), %xmm5
        addsd %xmm5, %xmm1
        movsd WA_AM3(%r11), %xmm5
        addsd %xmm5, %xmm1
        divsd %xmm1, %xmm0

        movapd %xmm9, %xmm1
        mulsd %xmm0, %xmm1
        movsd ONE(%rip), %xmm4
        subsd %xmm9, %xmm4
        mulsd %xmm2, %xmm4
        addsd %xmm4, %xmm1

        movapd %xmm3, %xmm0
        subsd %xmm2, %xmm0
        movapd %xmm2, %xmm4
        subsd %xmm1, %xmm4
        mulsd %xmm4, %xmm0
        pxor %xmm4, %xmm4
        comisd %xmm4, %xmm0
        ja .Lmono_ok
        movapd %xmm2, %xmm3
        movapd %xmm2, %xmm1
.Lmono_ok:
        movsd %xmm3, (%rax,%rsi,8)
        movsd %xmm1, (%rdx,%rsi,8)

        inc %rsi
        jmp .LvarLoop
.LvarLoop_end:

        inc %r9
        jmp .LloopA
.LloopA_end:

        /* ---------------- Loop B: face fluxes ---------------- */
        mov $0, %r9
.LloopB:
        lea 1(%rbx), %rax
        cmp %rax, %r9
        jge .LloopB_end

        mov %r9, %r8
        imul $40, %r8
        add %r15, %r8

        mov %r9, %rax
        imul $56, %rax
        add %r13, %rax
        movsd (%rax), %xmm0
        movsd %xmm0, FB_RHOL(%r11)
        movsd 8(%rax), %xmm0
        movsd %xmm0, FB_UL(%r11)
        movsd 16(%rax), %xmm0
        movsd %xmm0, FB_VL(%r11)
        movsd 24(%rax), %xmm0
        movsd %xmm0, FB_WL(%r11)
        movsd 32(%rax), %xmm0
        movsd %xmm0, FB_PL(%r11)
        movsd 40(%rax), %xmm0
        movsd %xmm0, FB_GL(%r11)
        movsd 48(%rax), %xmm0
        movsd %xmm0, FB_EPSL(%r11)

        lea 1(%r9), %rdx
        imul $56, %rdx
        add %r14, %rdx
        movsd (%rdx), %xmm0
        movsd %xmm0, FB_RHOR(%r11)
        movsd 8(%rdx), %xmm0
        movsd %xmm0, FB_UR(%r11)
        movsd 16(%rdx), %xmm0
        movsd %xmm0, FB_VR(%r11)
        movsd 24(%rdx), %xmm0
        movsd %xmm0, FB_WR(%r11)
        movsd 32(%rdx), %xmm0
        movsd %xmm0, FB_PR(%r11)
        movsd 40(%rdx), %xmm0
        movsd %xmm0, FB_GR(%r11)
        movsd 48(%rdx), %xmm0
        movsd %xmm0, FB_EPSR(%r11)

        movsd FB_RHOL(%r11), %xmm0
        maxsd %xmm13, %xmm0
        movsd %xmm0, FB_RHOL(%r11)
        movsd FB_PL(%r11), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, FB_PL(%r11)
        movsd FB_RHOR(%r11), %xmm0
        maxsd %xmm13, %xmm0
        movsd %xmm0, FB_RHOR(%r11)
        movsd FB_PR(%r11), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, FB_PR(%r11)

        movq (%rbp,%r9,8), %rax
        lea 1(%r9), %rdx
        movq (%rbp,%rdx,8), %rdx
        or %rdx, %rax
        movq %rax, FB_HFLAG(%r11)

        movsd FB_RHOL(%r11), %xmm0
        comisd %xmm12, %xmm0
        jb .Lzero_flux
        movsd FB_PL(%r11), %xmm0
        comisd %xmm12, %xmm0
        jb .Lzero_flux
        movsd FB_RHOR(%r11), %xmm0
        comisd %xmm12, %xmm0
        jb .Lzero_flux
        movsd FB_PR(%r11), %xmm0
        comisd %xmm12, %xmm0
        jb .Lzero_flux
        jmp .LfullSolve

.Lzero_flux:
        pxor %xmm0, %xmm0
        movsd %xmm0, (%r8)
        movsd %xmm0, 8(%r8)
        movsd %xmm0, 16(%r8)
        movsd %xmm0, 24(%r8)
        movsd %xmm0, 32(%r8)
        jmp .LviscAdd

.LfullSolve:
        movsd FB_GL(%r11), %xmm5
        mulsd FB_PL(%r11), %xmm5
        divsd FB_RHOL(%r11), %xmm5
        sqrtsd %xmm5, %xmm5

        movsd FB_GR(%r11), %xmm6
        mulsd FB_PR(%r11), %xmm6
        divsd FB_RHOR(%r11), %xmm6
        sqrtsd %xmm6, %xmm6

        movsd FB_UL(%r11), %xmm0
        subsd %xmm5, %xmm0
        movsd FB_UR(%r11), %xmm1
        subsd %xmm6, %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, FB_SL(%r11)

        movsd FB_UL(%r11), %xmm0
        addsd %xmm5, %xmm0
        movsd FB_UR(%r11), %xmm1
        addsd %xmm6, %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, FB_SR(%r11)

        movsd FB_UL(%r11), %xmm0
        mulsd %xmm0, %xmm0
        movsd FB_VL(%r11), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd FB_WL(%r11), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd FB_RHOL(%r11), %xmm0
        mulsd HALF(%rip), %xmm0
        addsd FB_EPSL(%r11), %xmm0
        movsd %xmm0, FB_EL(%r11)

        movsd FB_UR(%r11), %xmm0
        mulsd %xmm0, %xmm0
        movsd FB_VR(%r11), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd FB_WR(%r11), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd FB_RHOR(%r11), %xmm0
        mulsd HALF(%rip), %xmm0
        addsd FB_EPSR(%r11), %xmm0
        movsd %xmm0, FB_ER(%r11)

        movsd FB_SL(%r11), %xmm0
        subsd FB_UL(%r11), %xmm0
        movsd %xmm0, FB_NL(%r11)
        movsd FB_SR(%r11), %xmm0
        subsd FB_UR(%r11), %xmm0
        movsd %xmm0, FB_NR(%r11)

        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_UR(%r11), %xmm0
        mulsd FB_NR(%r11), %xmm0
        movsd FB_RHOL(%r11), %xmm1
        mulsd FB_UL(%r11), %xmm1
        mulsd FB_NL(%r11), %xmm1
        subsd %xmm1, %xmm0
        addsd FB_PL(%r11), %xmm0
        subsd FB_PR(%r11), %xmm0
        movsd FB_RHOR(%r11), %xmm1
        mulsd FB_NR(%r11), %xmm1
        movsd FB_RHOL(%r11), %xmm2
        mulsd FB_NL(%r11), %xmm2
        subsd %xmm2, %xmm1
        divsd %xmm1, %xmm0
        movsd %xmm0, FB_QST(%r11)

        movsd FB_QST(%r11), %xmm0
        subsd FB_UL(%r11), %xmm0
        movsd FB_RHOL(%r11), %xmm1
        mulsd FB_NL(%r11), %xmm1
        mulsd %xmm0, %xmm1
        addsd FB_PL(%r11), %xmm1
        movsd %xmm1, FB_PST(%r11)

        movsd FB_SL(%r11), %xmm0
        subsd FB_QST(%r11), %xmm0
        movsd %xmm0, FB_DL(%r11)
        movsd FB_SR(%r11), %xmm0
        subsd FB_QST(%r11), %xmm0
        movsd %xmm0, FB_DR(%r11)

        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_UL(%r11), %xmm0
        movsd %xmm0, FB_FLv(%r11)
        movsd FB_RHOL(%r11), %xmm0
        movsd FB_UL(%r11), %xmm1
        mulsd %xmm1, %xmm0
        mulsd %xmm1, %xmm0
        addsd FB_PL(%r11), %xmm0
        movsd %xmm0, (FB_FLv+8)(%r11)
        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_UL(%r11), %xmm0
        mulsd FB_VL(%r11), %xmm0
        movsd %xmm0, (FB_FLv+16)(%r11)
        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_UL(%r11), %xmm0
        mulsd FB_WL(%r11), %xmm0
        movsd %xmm0, (FB_FLv+24)(%r11)
        movsd FB_EL(%r11), %xmm0
        addsd FB_PL(%r11), %xmm0
        mulsd FB_UL(%r11), %xmm0
        movsd %xmm0, (FB_FLv+32)(%r11)

        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_UR(%r11), %xmm0
        movsd %xmm0, FB_FRv(%r11)
        movsd FB_RHOR(%r11), %xmm0
        movsd FB_UR(%r11), %xmm1
        mulsd %xmm1, %xmm0
        mulsd %xmm1, %xmm0
        addsd FB_PR(%r11), %xmm0
        movsd %xmm0, (FB_FRv+8)(%r11)
        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_UR(%r11), %xmm0
        mulsd FB_VR(%r11), %xmm0
        movsd %xmm0, (FB_FRv+16)(%r11)
        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_UR(%r11), %xmm0
        mulsd FB_WR(%r11), %xmm0
        movsd %xmm0, (FB_FRv+24)(%r11)
        movsd FB_ER(%r11), %xmm0
        addsd FB_PR(%r11), %xmm0
        mulsd FB_UR(%r11), %xmm0
        movsd %xmm0, (FB_FRv+32)(%r11)

        movsd FB_RHOL(%r11), %xmm0
        movsd %xmm0, FB_ULv(%r11)
        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_UL(%r11), %xmm0
        movsd %xmm0, (FB_ULv+8)(%r11)
        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_VL(%r11), %xmm0
        movsd %xmm0, (FB_ULv+16)(%r11)
        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_WL(%r11), %xmm0
        movsd %xmm0, (FB_ULv+24)(%r11)
        movsd FB_EL(%r11), %xmm0
        movsd %xmm0, (FB_ULv+32)(%r11)

        movsd FB_RHOR(%r11), %xmm0
        movsd %xmm0, FB_URv(%r11)
        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_UR(%r11), %xmm0
        movsd %xmm0, (FB_URv+8)(%r11)
        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_VR(%r11), %xmm0
        movsd %xmm0, (FB_URv+16)(%r11)
        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_WR(%r11), %xmm0
        movsd %xmm0, (FB_URv+24)(%r11)
        movsd FB_ER(%r11), %xmm0
        movsd %xmm0, (FB_URv+32)(%r11)

        movsd FB_RHOL(%r11), %xmm0
        mulsd FB_NL(%r11), %xmm0
        divsd FB_DL(%r11), %xmm0
        movsd %xmm0, FB_USLv(%r11)
        movsd %xmm0, %xmm1
        mulsd FB_QST(%r11), %xmm1
        movsd %xmm1, (FB_USLv+8)(%r11)
        movsd %xmm0, %xmm1
        mulsd FB_VL(%r11), %xmm1
        movsd %xmm1, (FB_USLv+16)(%r11)
        movsd %xmm0, %xmm1
        mulsd FB_WL(%r11), %xmm1
        movsd %xmm1, (FB_USLv+24)(%r11)
        movsd FB_EL(%r11), %xmm1
        mulsd FB_NL(%r11), %xmm1
        movsd FB_PST(%r11), %xmm2
        mulsd FB_QST(%r11), %xmm2
        addsd %xmm2, %xmm1
        movsd FB_PL(%r11), %xmm2
        mulsd FB_UL(%r11), %xmm2
        subsd %xmm2, %xmm1
        divsd FB_DL(%r11), %xmm1
        movsd %xmm1, (FB_USLv+32)(%r11)

        movsd FB_RHOR(%r11), %xmm0
        mulsd FB_NR(%r11), %xmm0
        divsd FB_DR(%r11), %xmm0
        movsd %xmm0, FB_USRv(%r11)
        movsd %xmm0, %xmm1
        mulsd FB_QST(%r11), %xmm1
        movsd %xmm1, (FB_USRv+8)(%r11)
        movsd %xmm0, %xmm1
        mulsd FB_VR(%r11), %xmm1
        movsd %xmm1, (FB_USRv+16)(%r11)
        movsd %xmm0, %xmm1
        mulsd FB_WR(%r11), %xmm1
        movsd %xmm1, (FB_USRv+24)(%r11)
        movsd FB_ER(%r11), %xmm1
        mulsd FB_NR(%r11), %xmm1
        movsd FB_PST(%r11), %xmm2
        mulsd FB_QST(%r11), %xmm2
        addsd %xmm2, %xmm1
        movsd FB_PR(%r11), %xmm2
        mulsd FB_UR(%r11), %xmm2
        subsd %xmm2, %xmm1
        divsd FB_DR(%r11), %xmm1
        movsd %xmm1, (FB_USRv+32)(%r11)

        cmp $0, %rcx
        je .LuseHLLC
        movq FB_HFLAG(%r11), %rax
        test %rax, %rax
        jz .LuseHLLC
        jmp .LuseHLL

.LuseHLLC:
        movsd FB_SL(%r11), %xmm0
        pxor %xmm1, %xmm1
        comisd %xmm1, %xmm0
        jae .Lcase1
        movsd FB_QST(%r11), %xmm0
        comisd %xmm1, %xmm0
        jae .Lcase2
        movsd FB_SR(%r11), %xmm0
        comisd %xmm1, %xmm0
        jae .Lcase3
        jmp .Lcase4

.Lcase1:
        lea FB_FLv(%r11), %rax
        pxor %xmm8, %xmm8
        lea FB_ULv(%r11), %rsi
        lea FB_ULv(%r11), %rdx
        jmp .Lstore
.Lcase2:
        lea FB_FLv(%r11), %rax
        movsd FB_SL(%r11), %xmm8
        lea FB_USLv(%r11), %rsi
        lea FB_ULv(%r11), %rdx
        jmp .Lstore
.Lcase3:
        lea FB_FRv(%r11), %rax
        movsd FB_SR(%r11), %xmm8
        lea FB_USRv(%r11), %rsi
        lea FB_URv(%r11), %rdx
        jmp .Lstore
.Lcase4:
        lea FB_FRv(%r11), %rax
        pxor %xmm8, %xmm8
        lea FB_URv(%r11), %rsi
        lea FB_URv(%r11), %rdx

.Lstore:
        movsd (%rax), %xmm0
        movsd (%rsi), %xmm1
        subsd (%rdx), %xmm1
        mulsd %xmm8, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, (%r8)

        movsd 8(%rax), %xmm0
        movsd 8(%rsi), %xmm1
        subsd 8(%rdx), %xmm1
        mulsd %xmm8, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 8(%r8)

        movsd 16(%rax), %xmm0
        movsd 16(%rsi), %xmm1
        subsd 16(%rdx), %xmm1
        mulsd %xmm8, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 16(%r8)

        movsd 24(%rax), %xmm0
        movsd 24(%rsi), %xmm1
        subsd 24(%rdx), %xmm1
        mulsd %xmm8, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 24(%r8)

        movsd 32(%rax), %xmm0
        movsd 32(%rsi), %xmm1
        subsd 32(%rdx), %xmm1
        mulsd %xmm8, %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 32(%r8)
        jmp .LviscAdd

.LuseHLL:
        movsd FB_SL(%r11), %xmm0
        pxor %xmm1, %xmm1
        comisd %xmm1, %xmm0
        ja .LhllFL
        movsd FB_SR(%r11), %xmm0
        comisd %xmm1, %xmm0
        jb .LhllFR

        movsd FB_SR(%r11), %xmm0
        movsd FB_SL(%r11), %xmm1
        movapd %xmm0, %xmm2
        subsd %xmm1, %xmm2
        movsd %xmm2, FB_HFLAG(%r11)
        movapd %xmm0, %xmm2
        mulsd %xmm1, %xmm2
        movsd %xmm2, (FB_HFLAG+8)(%r11)

        movsd FB_SR(%r11), %xmm3
        mulsd FB_FLv(%r11), %xmm3
        movsd FB_SL(%r11), %xmm4
        mulsd FB_FRv(%r11), %xmm4
        subsd %xmm4, %xmm3
        movsd FB_URv(%r11), %xmm4
        subsd FB_ULv(%r11), %xmm4
        mulsd (FB_HFLAG+8)(%r11), %xmm4
        addsd %xmm4, %xmm3
        divsd FB_HFLAG(%r11), %xmm3
        movsd %xmm3, (%r8)

        movsd FB_SR(%r11), %xmm3
        mulsd (FB_FLv+8)(%r11), %xmm3
        movsd FB_SL(%r11), %xmm4
        mulsd (FB_FRv+8)(%r11), %xmm4
        subsd %xmm4, %xmm3
        movsd (FB_URv+8)(%r11), %xmm4
        subsd (FB_ULv+8)(%r11), %xmm4
        mulsd (FB_HFLAG+8)(%r11), %xmm4
        addsd %xmm4, %xmm3
        divsd FB_HFLAG(%r11), %xmm3
        movsd %xmm3, 8(%r8)

        movsd FB_SR(%r11), %xmm3
        mulsd (FB_FLv+16)(%r11), %xmm3
        movsd FB_SL(%r11), %xmm4
        mulsd (FB_FRv+16)(%r11), %xmm4
        subsd %xmm4, %xmm3
        movsd (FB_URv+16)(%r11), %xmm4
        subsd (FB_ULv+16)(%r11), %xmm4
        mulsd (FB_HFLAG+8)(%r11), %xmm4
        addsd %xmm4, %xmm3
        divsd FB_HFLAG(%r11), %xmm3
        movsd %xmm3, 16(%r8)

        movsd FB_SR(%r11), %xmm3
        mulsd (FB_FLv+24)(%r11), %xmm3
        movsd FB_SL(%r11), %xmm4
        mulsd (FB_FRv+24)(%r11), %xmm4
        subsd %xmm4, %xmm3
        movsd (FB_URv+24)(%r11), %xmm4
        subsd (FB_ULv+24)(%r11), %xmm4
        mulsd (FB_HFLAG+8)(%r11), %xmm4
        addsd %xmm4, %xmm3
        divsd FB_HFLAG(%r11), %xmm3
        movsd %xmm3, 24(%r8)

        movsd FB_SR(%r11), %xmm3
        mulsd (FB_FLv+32)(%r11), %xmm3
        movsd FB_SL(%r11), %xmm4
        mulsd (FB_FRv+32)(%r11), %xmm4
        subsd %xmm4, %xmm3
        movsd (FB_URv+32)(%r11), %xmm4
        subsd (FB_ULv+32)(%r11), %xmm4
        mulsd (FB_HFLAG+8)(%r11), %xmm4
        addsd %xmm4, %xmm3
        divsd FB_HFLAG(%r11), %xmm3
        movsd %xmm3, 32(%r8)
        jmp .LviscAdd

.LhllFL:
        movsd FB_FLv(%r11), %xmm0
        movsd %xmm0, (%r8)
        movsd (FB_FLv+8)(%r11), %xmm0
        movsd %xmm0, 8(%r8)
        movsd (FB_FLv+16)(%r11), %xmm0
        movsd %xmm0, 16(%r8)
        movsd (FB_FLv+24)(%r11), %xmm0
        movsd %xmm0, 24(%r8)
        movsd (FB_FLv+32)(%r11), %xmm0
        movsd %xmm0, 32(%r8)
        jmp .LviscAdd

.LhllFR:
        movsd FB_FRv(%r11), %xmm0
        movsd %xmm0, (%r8)
        movsd (FB_FRv+8)(%r11), %xmm0
        movsd %xmm0, 8(%r8)
        movsd (FB_FRv+16)(%r11), %xmm0
        movsd %xmm0, 16(%r8)
        movsd (FB_FRv+24)(%r11), %xmm0
        movsd %xmm0, 24(%r8)
        movsd (FB_FRv+32)(%r11), %xmm0
        movsd %xmm0, 32(%r8)

.LviscAdd:
        lea 3(%r9), %rax
        imul $56, %rax
        add %r12, %rax
        lea 4(%r9), %rdx
        imul $56, %rdx
        add %r12, %rdx

        movsd 8(%rax), %xmm0
        movsd 8(%rdx), %xmm1
        subsd %xmm1, %xmm0
        pxor %xmm2, %xmm2
        maxsd %xmm2, %xmm0
        mulsd %xmm15, %xmm0
        movsd %xmm0, FB_VNU(%r11)

        movsd 8(%rax), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%rax), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%rax), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd (%rax), %xmm0
        mulsd HALF(%rip), %xmm0
        addsd 48(%rax), %xmm0
        movsd %xmm0, FB_EVA(%r11)

        movsd 8(%rdx), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%rdx), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%rdx), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd (%rdx), %xmm0
        mulsd HALF(%rip), %xmm0
        addsd 48(%rdx), %xmm0
        movsd %xmm0, FB_EVB(%r11)

        movsd FB_VNU(%r11), %xmm8

        movsd (%rax), %xmm0
        subsd (%rdx), %xmm0
        mulsd %xmm8, %xmm0
        addsd (%r8), %xmm0
        movsd %xmm0, (%r8)

        movsd (%rax), %xmm0
        mulsd 8(%rax), %xmm0
        movsd (%rdx), %xmm1
        mulsd 8(%rdx), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm8, %xmm0
        addsd 8(%r8), %xmm0
        movsd %xmm0, 8(%r8)

        movsd (%rax), %xmm0
        mulsd 16(%rax), %xmm0
        movsd (%rdx), %xmm1
        mulsd 16(%rdx), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm8, %xmm0
        addsd 16(%r8), %xmm0
        movsd %xmm0, 16(%r8)

        movsd (%rax), %xmm0
        mulsd 24(%rax), %xmm0
        movsd (%rdx), %xmm1
        mulsd 24(%rdx), %xmm1
        subsd %xmm1, %xmm0
        mulsd %xmm8, %xmm0
        addsd 24(%r8), %xmm0
        movsd %xmm0, 24(%r8)

        movsd FB_EVA(%r11), %xmm0
        subsd FB_EVB(%r11), %xmm0
        mulsd %xmm8, %xmm0
        addsd 32(%r8), %xmm0
        movsd %xmm0, 32(%r8)

        inc %r9
        jmp .LloopB
.LloopB_end:

        mov %r10, %rsp
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret

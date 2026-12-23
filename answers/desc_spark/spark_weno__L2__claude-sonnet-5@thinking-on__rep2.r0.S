/* spark_weno.S - WENO-Z reconstruction (AT&T syntax, x86-64 SysV) */

        .section .rodata
        .align 16
ABSMASK:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
C1_3:   .double 0.3333333333333333
C7_6:   .double 1.1666666666666667
C11_6:  .double 1.8333333333333333
C1_6:   .double 0.1666666666666667
C5_6:   .double 0.8333333333333333
C13_12: .double 1.0833333333333333
C1_4:   .double 0.25
CEPS:   .double 1e-36
CONE:   .double 1.0
GP1:    .double 0.1
GP2:    .double 0.6
GP3:    .double 0.3
GM1:    .double 0.3
GM2:    .double 0.6
GM3:    .double 0.1

        /* stack frame offsets for scratch doubles */
        .equ QM2,    0
        .equ QM1,    8
        .equ QI,     16
        .equ QP1,    24
        .equ QP2,    32
        .equ BETA1,  40
        .equ BETA2,  48
        .equ BETA3,  56
        .equ TAU5,   64
        .equ P1,     72
        .equ P2,     80
        .equ P3,     88
        .equ M1,     96
        .equ M2,     104
        .equ M3,     112
        .equ OMP1,   120
        .equ OMP2,   128
        .equ OMP3,   136
        .equ OMM1,   144
        .equ OMM2,   152
        .equ OMM3,   160
        .equ UPW,    168
        .equ UMW,    176
        .equ F,      184
        .equ UPLUS,  192
        .equ UMINUS, 200
        .equ TMP0,   208

        .macro RECON off, clamp
        movsd   -112+\off(%r9), %xmm0
        movsd   %xmm0, QM2(%rsp)
        movsd   -56+\off(%r9), %xmm0
        movsd   %xmm0, QM1(%rsp)
        movsd   \off(%r9), %xmm0
        movsd   %xmm0, QI(%rsp)
        movsd   56+\off(%r9), %xmm0
        movsd   %xmm0, QP1(%rsp)
        movsd   112+\off(%r9), %xmm0
        movsd   %xmm0, QP2(%rsp)

        /* beta1 */
        movsd   QM1(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        movsd   QM2(%rsp), %xmm0
        subsd   %xmm1, %xmm0
        addsd   QI(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   C13_12(%rip), %xmm0
        movsd   %xmm0, TMP0(%rsp)

        movsd   QM1(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm1
        movsd   QM2(%rsp), %xmm0
        subsd   %xmm1, %xmm0
        movsd   QI(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        addsd   QI(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   C1_4(%rip), %xmm0
        addsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, BETA1(%rsp)

        /* beta2 */
        movsd   QI(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        movsd   QM1(%rsp), %xmm0
        subsd   %xmm1, %xmm0
        addsd   QP1(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   C13_12(%rip), %xmm0
        movsd   %xmm0, TMP0(%rsp)

        movsd   QM1(%rsp), %xmm0
        subsd   QP1(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   C1_4(%rip), %xmm0
        addsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, BETA2(%rsp)

        /* beta3 */
        movsd   QP1(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        movsd   QI(%rsp), %xmm0
        subsd   %xmm1, %xmm0
        addsd   QP2(%rsp), %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   C13_12(%rip), %xmm0
        movsd   %xmm0, TMP0(%rsp)

        movsd   QI(%rsp), %xmm1
        addsd   %xmm1, %xmm1
        addsd   QI(%rsp), %xmm1
        movsd   QP1(%rsp), %xmm0
        addsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm0
        subsd   %xmm0, %xmm1
        addsd   QP2(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   C1_4(%rip), %xmm1
        addsd   TMP0(%rsp), %xmm1
        movsd   %xmm1, BETA3(%rsp)

        /* tau5 */
        movsd   BETA1(%rsp), %xmm0
        subsd   BETA3(%rsp), %xmm0
        andpd   ABSMASK(%rip), %xmm0
        movsd   %xmm0, TAU5(%rsp)

        /* alphaP / omegaP */
        movsd   BETA1(%rsp), %xmm0
        addsd   CEPS(%rip), %xmm0
        movsd   TAU5(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   CONE(%rip), %xmm1
        mulsd   GP1(%rip), %xmm1
        movsd   %xmm1, OMP1(%rsp)

        movsd   BETA2(%rsp), %xmm0
        addsd   CEPS(%rip), %xmm0
        movsd   TAU5(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   CONE(%rip), %xmm1
        mulsd   GP2(%rip), %xmm1
        movsd   %xmm1, OMP2(%rsp)

        movsd   BETA3(%rsp), %xmm0
        addsd   CEPS(%rip), %xmm0
        movsd   TAU5(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   CONE(%rip), %xmm1
        mulsd   GP3(%rip), %xmm1
        movsd   %xmm1, OMP3(%rsp)

        movsd   OMP1(%rsp), %xmm0
        addsd   OMP2(%rsp), %xmm0
        addsd   OMP3(%rsp), %xmm0
        movsd   %xmm0, TMP0(%rsp)

        movsd   OMP1(%rsp), %xmm0
        divsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, OMP1(%rsp)
        movsd   OMP2(%rsp), %xmm0
        divsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, OMP2(%rsp)
        movsd   OMP3(%rsp), %xmm0
        divsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, OMP3(%rsp)

        /* alphaM / omegaM */
        movsd   BETA1(%rsp), %xmm0
        addsd   CEPS(%rip), %xmm0
        movsd   TAU5(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   CONE(%rip), %xmm1
        mulsd   GM1(%rip), %xmm1
        movsd   %xmm1, OMM1(%rsp)

        movsd   BETA2(%rsp), %xmm0
        addsd   CEPS(%rip), %xmm0
        movsd   TAU5(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   CONE(%rip), %xmm1
        mulsd   GM2(%rip), %xmm1
        movsd   %xmm1, OMM2(%rsp)

        movsd   BETA3(%rsp), %xmm0
        addsd   CEPS(%rip), %xmm0
        movsd   TAU5(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   CONE(%rip), %xmm1
        mulsd   GM3(%rip), %xmm1
        movsd   %xmm1, OMM3(%rsp)

        movsd   OMM1(%rsp), %xmm0
        addsd   OMM2(%rsp), %xmm0
        addsd   OMM3(%rsp), %xmm0
        movsd   %xmm0, TMP0(%rsp)

        movsd   OMM1(%rsp), %xmm0
        divsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, OMM1(%rsp)
        movsd   OMM2(%rsp), %xmm0
        divsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, OMM2(%rsp)
        movsd   OMM3(%rsp), %xmm0
        divsd   TMP0(%rsp), %xmm0
        movsd   %xmm0, OMM3(%rsp)

        /* P1,P2,P3 */
        movsd   QM2(%rsp), %xmm0
        mulsd   C1_3(%rip), %xmm0
        movsd   QM1(%rsp), %xmm1
        mulsd   C7_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   QI(%rsp), %xmm1
        mulsd   C11_6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, P1(%rsp)

        movsd   QM1(%rsp), %xmm0
        mulsd   C1_6(%rip), %xmm0
        movsd   QI(%rsp), %xmm1
        mulsd   C5_6(%rip), %xmm1
        movsd   QP1(%rsp), %xmm2
        mulsd   C1_3(%rip), %xmm2
        addsd   %xmm2, %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, P2(%rsp)

        movsd   QI(%rsp), %xmm0
        mulsd   C1_3(%rip), %xmm0
        movsd   QP1(%rsp), %xmm1
        mulsd   C5_6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   QP2(%rsp), %xmm1
        mulsd   C1_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm0, P3(%rsp)

        /* M1,M2,M3 */
        movsd   QM2(%rsp), %xmm0
        mulsd   C1_6(%rip), %xmm0
        movsd   QM1(%rsp), %xmm1
        mulsd   C5_6(%rip), %xmm1
        movsd   QI(%rsp), %xmm2
        mulsd   C1_3(%rip), %xmm2
        addsd   %xmm2, %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, M1(%rsp)

        movsd   QM1(%rsp), %xmm0
        mulsd   C1_3(%rip), %xmm0
        movsd   QI(%rsp), %xmm1
        mulsd   C5_6(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   QP1(%rsp), %xmm1
        mulsd   C1_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm0, M2(%rsp)

        movsd   QI(%rsp), %xmm0
        mulsd   C11_6(%rip), %xmm0
        movsd   QP1(%rsp), %xmm1
        mulsd   C7_6(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   QP2(%rsp), %xmm1
        mulsd   C1_3(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, M3(%rsp)

        /* weighted sums */
        movsd   OMP1(%rsp), %xmm0
        mulsd   P1(%rsp), %xmm0
        movsd   OMP2(%rsp), %xmm1
        mulsd   P2(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   OMP3(%rsp), %xmm1
        mulsd   P3(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, UPW(%rsp)

        movsd   OMM1(%rsp), %xmm0
        mulsd   M1(%rsp), %xmm0
        movsd   OMM2(%rsp), %xmm1
        mulsd   M2(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   OMM3(%rsp), %xmm1
        mulsd   M3(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, UMW(%rsp)

        /* f */
        movsd   (%r10), %xmm0
        movsd   %xmm0, F(%rsp)

        /* uplus */
        movsd   CONE(%rip), %xmm1
        subsd   %xmm0, %xmm1
        mulsd   QI(%rsp), %xmm1
        movsd   UPW(%rsp), %xmm0
        mulsd   F(%rsp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, UPLUS(%rsp)

        /* uminus */
        movsd   F(%rsp), %xmm0
        movsd   CONE(%rip), %xmm1
        subsd   %xmm0, %xmm1
        mulsd   QI(%rsp), %xmm1
        movsd   UMW(%rsp), %xmm0
        mulsd   F(%rsp), %xmm0
        addsd   %xmm1, %xmm0
        movsd   %xmm0, UMINUS(%rsp)

        /* monotonicity reset */
        movsd   UPLUS(%rsp), %xmm0
        subsd   QI(%rsp), %xmm0
        movsd   QI(%rsp), %xmm1
        subsd   UMINUS(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        ja      .Lskip_\@
        movsd   QI(%rsp), %xmm0
        movsd   %xmm0, UPLUS(%rsp)
        movsd   %xmm0, UMINUS(%rsp)
.Lskip_\@:

        movsd   UMINUS(%rsp), %xmm0
        .if \clamp == 1
        maxsd   %xmm14, %xmm0
        .endif
        .if \clamp == 2
        maxsd   %xmm15, %xmm0
        .endif
        movsd   %xmm0, \off(%r11)

        movsd   UPLUS(%rsp), %xmm0
        .if \clamp == 1
        maxsd   %xmm14, %xmm0
        .endif
        .if \clamp == 2
        maxsd   %xmm15, %xmm0
        .endif
        movsd   %xmm0, \off(%r8)
        .endm

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        sub     $320, %rsp

        movsd   %xmm0, %xmm14      /* smalldens */
        movsd   %xmm1, %xmm15      /* smallpres */

        lea     112(%rsi), %r9     /* q cell pointer (i=0) */
        mov     %rdx, %r10         /* flat pointer (i=0) */
        mov     %rcx, %r11         /* qm pointer (i=0) */
        /* r8 already holds qp pointer (i=0) */

        xor     %rax, %rax

.Lloop_i:
        cmp     %rdi, %rax
        jge     .Ldone

        RECON 0, 1
        RECON 8, 0
        RECON 16, 0
        RECON 24, 0
        RECON 32, 2
        RECON 40, 0
        RECON 48, 0

        add     $56, %r9
        add     $8,  %r10
        add     $56, %r11
        add     $56, %r8
        inc     %rax
        jmp     .Lloop_i

.Ldone:
        add     $320, %rsp
        ret
        .size spark_weno, .-spark_weno

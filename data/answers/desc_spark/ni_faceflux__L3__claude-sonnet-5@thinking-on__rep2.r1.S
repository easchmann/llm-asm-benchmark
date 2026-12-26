/* ni_faceflux - x86-64 SysV, AT&T syntax, SSE2 only */

    .section .rodata
    .align 16
ABS_MASK:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
EPS99:      .double 1e-99
EPS36:      .double 1e-36
CONE:       .double 1.0
C085:       .double 0.85
C10:        .double 10.0
C075:       .double 0.75
C2:         .double 2.0
C13_12:     .double 1.0833333333333333
C1_4:       .double 0.25
C4:         .double 4.0
C3:         .double 3.0
C1_6:       .double 0.16666666666666666
C7:         .double 7.0
C11:        .double 11.0
C5:         .double 5.0
C0_1:       .double 0.1
C0_6:       .double 0.6
C0_3:       .double 0.3
HALF:       .double 0.5

/* stack frame offsets (relative to %rbp)
   NOTE: rbp-8 .. rbp-40 are reserved for the five pushed callee-saved
   registers (rbx, r12, r13, r14, r15). All locals below must stay
   strictly below rbp-40 to avoid clobbering the saved registers. */
.equ TINY,      -48
.equ SMALLDENS, -56
.equ SMALLPRES, -64
.equ CVISC,     -72
.equ HYBRID,    -80
.equ CHI,       -88
.equ CSNDL,     -96
.equ CSNDR,     -104
.equ SL,        -112
.equ SR,        -120
.equ UL0,       -128
.equ UL1,       -136
.equ UL2,       -144
.equ UL3,       -152
.equ UL4,       -160
.equ UR0,       -168
.equ UR1,       -176
.equ UR2,       -184
.equ UR3,       -192
.equ UR4,       -200
.equ FL0,       -208
.equ FL1,       -216
.equ FL2,       -224
.equ FL3,       -232
.equ FL4,       -240
.equ FR0,       -248
.equ FR1,       -256
.equ FR2,       -264
.equ FR3,       -272
.equ FR4,       -280
.equ MLV,       -288
.equ MRV,       -296
.equ QS,        -304
.equ PS,        -312
.equ STAR0,     -320
.equ STAR1,     -328
.equ STAR2,     -336
.equ STAR3,     -344
.equ STAR4,     -352

/* RECON voff, clamp : reconstructs one variable for cell c (pc=%r9, sp=%r11) */
    .macro RECON voff, clamp
    movsd -112+\voff(%r9), %xmm0
    movsd  -56+\voff(%r9), %xmm1
    movsd      \voff(%r9), %xmm2
    movsd   56+\voff(%r9), %xmm3
    movsd  112+\voff(%r9), %xmm4

    /* b1 */
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C13_12(%rip), %xmm6
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd C4(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm8
    mulsd C3(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd C1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm5

    /* b2 */
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C13_12(%rip), %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd C1_4(%rip), %xmm7
    addsd %xmm7, %xmm6

    /* b3 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd C13_12(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd C3(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd C4(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd C1_4(%rip), %xmm8
    addsd %xmm8, %xmm7

    /* tau, c1,c2,c3 */
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd ABS_MASK(%rip), %xmm8

    movsd %xmm5, %xmm9
    addsd EPS36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd CONE(%rip), %xmm10

    movsd %xmm6, %xmm9
    addsd EPS36(%rip), %xmm9
    movsd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd CONE(%rip), %xmm11

    movsd %xmm7, %xmm9
    addsd EPS36(%rip), %xmm9
    movsd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd CONE(%rip), %xmm12

    /* right weights + denR */
    movsd %xmm10, %xmm5
    mulsd C0_1(%rip), %xmm5
    movsd %xmm11, %xmm6
    mulsd C0_6(%rip), %xmm6
    movsd %xmm12, %xmm7
    mulsd C0_3(%rip), %xmm7
    movsd %xmm5, %xmm13
    addsd %xmm6, %xmm13
    addsd %xmm7, %xmm13

    /* numR */
    movsd %xmm0, %xmm9
    mulsd C2(%rip), %xmm9
    movsd %xmm1, %xmm14
    mulsd C7(%rip), %xmm14
    subsd %xmm14, %xmm9
    movsd %xmm2, %xmm14
    mulsd C11(%rip), %xmm14
    addsd %xmm14, %xmm9
    mulsd C1_6(%rip), %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm9, %xmm15

    movsd %xmm2, %xmm9
    mulsd C5(%rip), %xmm9
    movsd %xmm3, %xmm14
    addsd %xmm14, %xmm14
    addsd %xmm14, %xmm9
    subsd %xmm1, %xmm9
    mulsd C1_6(%rip), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm15

    movsd %xmm2, %xmm9
    addsd %xmm9, %xmm9
    movsd %xmm3, %xmm14
    mulsd C5(%rip), %xmm14
    addsd %xmm14, %xmm9
    subsd %xmm4, %xmm9
    mulsd C1_6(%rip), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm15

    divsd %xmm13, %xmm15   /* rightraw */

    /* left weights + denL */
    movsd %xmm10, %xmm5
    mulsd C0_3(%rip), %xmm5
    movsd %xmm11, %xmm6
    mulsd C0_6(%rip), %xmm6
    movsd %xmm12, %xmm7
    mulsd C0_1(%rip), %xmm7
    movsd %xmm5, %xmm13
    addsd %xmm6, %xmm13
    addsd %xmm7, %xmm13

    /* numL */
    movsd %xmm1, %xmm9
    mulsd C5(%rip), %xmm9
    movsd %xmm2, %xmm14
    addsd %xmm14, %xmm14
    addsd %xmm14, %xmm9
    subsd %xmm0, %xmm9
    mulsd C1_6(%rip), %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm9, %xmm10

    movsd %xmm1, %xmm9
    addsd %xmm9, %xmm9
    movsd %xmm2, %xmm14
    mulsd C5(%rip), %xmm14
    addsd %xmm14, %xmm9
    subsd %xmm3, %xmm9
    mulsd C1_6(%rip), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm10

    movsd %xmm2, %xmm9
    mulsd C11(%rip), %xmm9
    movsd %xmm3, %xmm14
    mulsd C7(%rip), %xmm14
    subsd %xmm14, %xmm9
    movsd %xmm4, %xmm14
    addsd %xmm14, %xmm14
    addsd %xmm14, %xmm9
    mulsd C1_6(%rip), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm10

    divsd %xmm13, %xmm10   /* leftraw */

    /* mix with chi */
    movsd CHI(%rbp), %xmm11
    movsd %xmm11, %xmm12
    mulsd %xmm15, %xmm12
    movsd CONE(%rip), %xmm13
    subsd %xmm11, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm12        /* right mixed */

    movsd %xmm11, %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm9         /* left mixed */

    /* monotonic check */
    movsd %xmm12, %xmm14
    subsd %xmm2, %xmm14
    movsd %xmm2, %xmm0
    subsd %xmm9, %xmm0
    mulsd %xmm0, %xmm14
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm14
    ja .Lrecon_keep_\@
    movsd %xmm2, %xmm12
    movsd %xmm2, %xmm9
.Lrecon_keep_\@:

.if \clamp == 1
    maxsd SMALLDENS(%rbp), %xmm12
    maxsd SMALLDENS(%rbp), %xmm9
.endif
.if \clamp == 2
    maxsd SMALLPRES(%rbp), %xmm12
    maxsd SMALLPRES(%rbp), %xmm9
.endif

    movsd %xmm9, \voff(%r11)
    movsd %xmm12, 56+\voff(%r11)
    .endm

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp

    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %r8,  %rbx
    movsd %xmm0, TINY(%rbp)
    movsd %xmm1, SMALLDENS(%rbp)
    movsd %xmm2, SMALLPRES(%rbp)
    movsd %xmm3, CVISC(%rbp)
    mov %rcx, HYBRID(%rbp)

    mov %r12, %rax
    add $2, %rax
    imul $112, %rax, %rax
    sub %rax, %rsp
    mov %rsp, %r15

    /* ---- loop 1: flattening + reconstruction ---- */
    mov %r12, %r8
    add $2, %r8
    xor %r10, %r10
    lea 112(%r13), %r9
    mov %r15, %r11

.Lloop1_start:
    cmp %r8, %r10
    jge .Lloop1_end

    movsd -80(%r9), %xmm0
    movsd -24(%r9), %xmm1
    movsd  32(%r9), %xmm2
    movsd  88(%r9), %xmm3
    movsd 144(%r9), %xmm4

    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd ABS_MASK(%rip), %xmm5

    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd ABS_MASK(%rip), %xmm6
    movsd EPS99(%rip), %xmm7
    maxsd %xmm7, %xmm6

    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8

    movsd 40(%r9), %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm5, %xmm10
    divsd %xmm9, %xmm10

    movsd 64(%r9), %xmm11
    movsd  8(%r9), %xmm12
    comisd %xmm12, %xmm11
    jb .Lflat_true

    movsd CONE(%rip), %xmm13
    jmp .Lflat_store

.Lflat_true:
    movsd C085(%rip), %xmm13
    subsd %xmm8, %xmm13
    mulsd C10(%rip), %xmm13
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm13
    movsd CONE(%rip), %xmm6
    minsd %xmm6, %xmm13

    movsd C075(%rip), %xmm7
    subsd %xmm10, %xmm7
    mulsd C2(%rip), %xmm7
    minsd %xmm6, %xmm7

    maxsd %xmm7, %xmm13
    minsd %xmm6, %xmm13

.Lflat_store:
    movsd %xmm13, CHI(%rbp)

    RECON 0, 1
    RECON 8, 0
    RECON 16, 0
    RECON 24, 0
    RECON 32, 2
    RECON 40, 0
    RECON 48, 0

    add $1, %r10
    add $56, %r9
    add $112, %r11
    jmp .Lloop1_start
.Lloop1_end:

    /* ---- loop 2: Riemann solver + viscosity ---- */
    mov %r12, %r8
    add $1, %r8
    xor %rcx, %rcx
    lea 56(%r15), %r9
    lea 112(%r13), %r10
    mov %r14, %r11

.Lloop2_start:
    cmp %r8, %rcx
    jge .Lloop2_end

    movsd   (%r9), %xmm0
    movsd 56(%r9), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r9), %xmm1
    minsd %xmm1, %xmm0
    movsd 88(%r9), %xmm1
    minsd %xmm1, %xmm0
    movsd TINY(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jb .Lzero_flux

    /* sound speeds */
    movsd 40(%r9), %xmm0
    mulsd 32(%r9), %xmm0
    divsd  (%r9), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CSNDL(%rbp)

    movsd 96(%r9), %xmm0
    mulsd 88(%r9), %xmm0
    divsd 56(%r9), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, CSNDR(%rbp)

    movsd  8(%r9), %xmm0
    subsd CSNDL(%rbp), %xmm0
    movsd 64(%r9), %xmm1
    subsd CSNDR(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, SL(%rbp)

    movsd  8(%r9), %xmm0
    addsd CSNDL(%rbp), %xmm0
    movsd 64(%r9), %xmm1
    addsd CSNDR(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, SR(%rbp)

    /* UL, FL */
    movsd  (%r9), %xmm0
    movsd %xmm0, UL0(%rbp)
    movsd 8(%r9), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, UL1(%rbp)
    movsd 16(%r9), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, UL2(%rbp)
    movsd 24(%r9), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, UL3(%rbp)
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd HALF(%rip), %xmm7
    addsd 48(%r9), %xmm7
    movsd %xmm7, UL4(%rbp)

    movsd %xmm2, FL0(%rbp)
    movsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8
    addsd 32(%r9), %xmm8
    movsd %xmm8, FL1(%rbp)
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, FL2(%rbp)
    movsd %xmm6, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, FL3(%rbp)
    movsd %xmm7, %xmm8
    addsd 32(%r9), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, FL4(%rbp)

    /* UR, FR */
    movsd 56(%r9), %xmm0
    movsd %xmm0, UR0(%rbp)
    movsd 64(%r9), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, UR1(%rbp)
    movsd 72(%r9), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, UR2(%rbp)
    movsd 80(%r9), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, UR3(%rbp)
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd HALF(%rip), %xmm7
    addsd 104(%r9), %xmm7
    movsd %xmm7, UR4(%rbp)

    movsd %xmm2, FR0(%rbp)
    movsd %xmm2, %xmm8
    mulsd %xmm1, %xmm8
    addsd 88(%r9), %xmm8
    movsd %xmm8, FR1(%rbp)
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, FR2(%rbp)
    movsd %xmm6, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, FR3(%rbp)
    movsd %xmm7, %xmm8
    addsd 88(%r9), %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, FR4(%rbp)

    mov HYBRID(%rbp), %rax
    test %rax, %rax
    jz .Lotherwise

    mov   (%r11), %rax
    mov  8(%r11), %rdx
    or %rdx, %rax
    jz .Lotherwise

    movsd SL(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lcopy_FL
    movsd SR(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lcopy_FR
    jmp .Lhyb_mid

.Lotherwise:
    movsd SL(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lcopy_FL
    movsd SR(%rbp), %xmm0
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lcopy_FR
    jmp .Lother_mid

.Lcopy_FL:
    movsd FL0(%rbp), %xmm0
    movsd %xmm0,  (%rbx)
    movsd FL1(%rbp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd FL2(%rbp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd FL3(%rbp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd FL4(%rbp), %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lvisc

.Lcopy_FR:
    movsd FR0(%rbp), %xmm0
    movsd %xmm0,  (%rbx)
    movsd FR1(%rbp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd FR2(%rbp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd FR3(%rbp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd FR4(%rbp), %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lvisc

.Lhyb_mid:
    movsd SR(%rbp), %xmm10
    movsd SL(%rbp), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13

    movsd FL0(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    movsd FR0(%rbp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd UR0(%rbp), %xmm2
    subsd UL0(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, (%rbx)

    movsd FL1(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    movsd FR1(%rbp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd UR1(%rbp), %xmm2
    subsd UL1(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 8(%rbx)

    movsd FL2(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    movsd FR2(%rbp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd UR2(%rbp), %xmm2
    subsd UL2(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 16(%rbx)

    movsd FL3(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    movsd FR3(%rbp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd UR3(%rbp), %xmm2
    subsd UL3(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 24(%rbx)

    movsd FL4(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    movsd FR4(%rbp), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd UR4(%rbp), %xmm2
    subsd UL4(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lvisc

.Lother_mid:
    movsd SL(%rbp), %xmm0
    subsd 8(%r9), %xmm0
    mulsd  (%r9), %xmm0
    movsd %xmm0, MLV(%rbp)

    movsd SR(%rbp), %xmm1
    subsd 64(%r9), %xmm1
    mulsd 56(%r9), %xmm1
    movsd %xmm1, MRV(%rbp)

    movsd %xmm1, %xmm2
    mulsd 64(%r9), %xmm2
    movsd %xmm0, %xmm3
    mulsd 8(%r9), %xmm3
    subsd %xmm3, %xmm2
    addsd 32(%r9), %xmm2
    subsd 88(%r9), %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3
    divsd %xmm3, %xmm2
    movsd %xmm2, QS(%rbp)

    movsd %xmm2, %xmm4
    subsd 8(%r9), %xmm4
    mulsd %xmm0, %xmm4
    addsd 32(%r9), %xmm4
    movsd %xmm4, PS(%rbp)

    pxor %xmm5, %xmm5
    comisd %xmm5, %xmm2
    jae .Lother_star_left
    jmp .Lother_star_right

.Lother_star_left:
    movsd SL(%rbp), %xmm0
    movsd %xmm0, %xmm1
    subsd 8(%r9), %xmm1
    movsd %xmm0, %xmm2
    subsd QS(%rbp), %xmm2
    movsd (%r9), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, STAR0(%rbp)
    movsd %xmm3, %xmm4
    mulsd QS(%rbp), %xmm4
    movsd %xmm4, STAR1(%rbp)
    movsd %xmm3, %xmm4
    mulsd 16(%r9), %xmm4
    movsd %xmm4, STAR2(%rbp)
    movsd %xmm3, %xmm4
    mulsd 24(%r9), %xmm4
    movsd %xmm4, STAR3(%rbp)
    movsd UL4(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    movsd PS(%rbp), %xmm5
    mulsd QS(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd 32(%r9), %xmm5
    mulsd 8(%r9), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, STAR4(%rbp)

    movsd STAR0(%rbp), %xmm0
    subsd UL0(%rbp), %xmm0
    mulsd SL(%rbp), %xmm0
    addsd FL0(%rbp), %xmm0
    movsd %xmm0, (%rbx)
    movsd STAR1(%rbp), %xmm0
    subsd UL1(%rbp), %xmm0
    mulsd SL(%rbp), %xmm0
    addsd FL1(%rbp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd STAR2(%rbp), %xmm0
    subsd UL2(%rbp), %xmm0
    mulsd SL(%rbp), %xmm0
    addsd FL2(%rbp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd STAR3(%rbp), %xmm0
    subsd UL3(%rbp), %xmm0
    mulsd SL(%rbp), %xmm0
    addsd FL3(%rbp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd STAR4(%rbp), %xmm0
    subsd UL4(%rbp), %xmm0
    mulsd SL(%rbp), %xmm0
    addsd FL4(%rbp), %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lvisc

.Lother_star_right:
    movsd SR(%rbp), %xmm0
    movsd %xmm0, %xmm1
    subsd 64(%r9), %xmm1
    movsd %xmm0, %xmm2
    subsd QS(%rbp), %xmm2
    movsd 56(%r9), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, STAR0(%rbp)
    movsd %xmm3, %xmm4
    mulsd QS(%rbp), %xmm4
    movsd %xmm4, STAR1(%rbp)
    movsd %xmm3, %xmm4
    mulsd 72(%r9), %xmm4
    movsd %xmm4, STAR2(%rbp)
    movsd %xmm3, %xmm4
    mulsd 80(%r9), %xmm4
    movsd %xmm4, STAR3(%rbp)
    movsd UR4(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    movsd PS(%rbp), %xmm5
    mulsd QS(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd 88(%r9), %xmm5
    mulsd 64(%r9), %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, STAR4(%rbp)

    movsd STAR0(%rbp), %xmm0
    subsd UR0(%rbp), %xmm0
    mulsd SR(%rbp), %xmm0
    addsd FR0(%rbp), %xmm0
    movsd %xmm0, (%rbx)
    movsd STAR1(%rbp), %xmm0
    subsd UR1(%rbp), %xmm0
    mulsd SR(%rbp), %xmm0
    addsd FR1(%rbp), %xmm0
    movsd %xmm0, 8(%rbx)
    movsd STAR2(%rbp), %xmm0
    subsd UR2(%rbp), %xmm0
    mulsd SR(%rbp), %xmm0
    addsd FR2(%rbp), %xmm0
    movsd %xmm0, 16(%rbx)
    movsd STAR3(%rbp), %xmm0
    subsd UR3(%rbp), %xmm0
    mulsd SR(%rbp), %xmm0
    addsd FR3(%rbp), %xmm0
    movsd %xmm0, 24(%rbx)
    movsd STAR4(%rbp), %xmm0
    subsd UR4(%rbp), %xmm0
    mulsd SR(%rbp), %xmm0
    addsd FR4(%rbp), %xmm0
    movsd %xmm0, 32(%rbx)
    jmp .Lvisc

.Lzero_flux:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)

.Lvisc:
    movsd 8(%r10), %xmm5
    movsd 64(%r10), %xmm6
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    pxor %xmm8, %xmm8
    maxsd %xmm8, %xmm7
    movsd CVISC(%rbp), %xmm9
    mulsd %xmm7, %xmm9

    movsd  (%r10), %xmm0
    movsd 56(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0
    movsd (%rbx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)

    movsd  (%r10), %xmm0
    mulsd 8(%r10), %xmm0
    movsd 56(%r10), %xmm1
    mulsd 64(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0
    movsd 8(%rbx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rbx)

    movsd  (%r10), %xmm0
    mulsd 16(%r10), %xmm0
    movsd 56(%r10), %xmm1
    mulsd 72(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0
    movsd 16(%rbx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%rbx)

    movsd  (%r10), %xmm0
    mulsd 24(%r10), %xmm0
    movsd 56(%r10), %xmm1
    mulsd 80(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0
    movsd 24(%rbx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%rbx)

    movsd 8(%r10), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r10), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd  (%r10), %xmm0
    mulsd HALF(%rip), %xmm0
    addsd 48(%r10), %xmm0

    movsd 64(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 72(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 80(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 56(%r10), %xmm1
    mulsd HALF(%rip), %xmm1
    addsd 104(%r10), %xmm1

    subsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0
    movsd 32(%rbx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%rbx)

    add $1, %rcx
    add $112, %r9
    add $56, %r10
    add $8, %r11
    add $40, %rbx
    jmp .Lloop2_start
.Lloop2_end:

    lea -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size ni_faceflux, .-ni_faceflux

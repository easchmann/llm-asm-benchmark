    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .text

    .equ TINY,   0
    .equ CL,     8
    .equ CR,    16
    .equ SL,    24
    .equ SR,    32
    .equ QS,    40
    .equ PS,    48
    .equ SS,    56
    .equ DD,    64
    .equ RATIO, 72
    .equ UL,    80
    .equ UR,   120
    .equ FL,   160
    .equ FR,   200
    .equ US,   240
    .equ TMP,  280
    .equ FRAME, 296

/* Test one state variable for 0 < value < tiny. */
    .macro CHECK_TINY base, off
    movsd   \off(\base), %xmm0
    comisd  %xmm15, %xmm0
    jbe     1f
    comisd  TINY(%rsp), %xmm0
    jb      .Lzero_face
1:
    .endm

/* Construct U and F for one state.
   base = state pointer, uoff/foff = stack offsets of U and F. */
    .macro MAKE_UF base, uoff, foff
    /* rho and the three momentum components */
    movsd   0(\base), %xmm0
    movsd   %xmm0, \uoff(%rsp)

    movsd   8(\base), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, \uoff+8(%rsp)
    movsd   %xmm1, \foff(%rsp)

    movsd   16(\base), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, \uoff+16(%rsp)

    movsd   24(\base), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, \uoff+24(%rsp)

    /* E = 0.5*rho*(u^2+v^2+w^2) + re */
    movsd   8(\base), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(\base), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(\base), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .LC_half(%rip), %xmm2
    addsd   48(\base), %xmm2
    movsd   %xmm2, \uoff+32(%rsp)

    /* F[1] = rho*u*u + p */
    movsd   \foff(%rsp), %xmm1
    mulsd   8(\base), %xmm1
    addsd   32(\base), %xmm1
    movsd   %xmm1, \foff+8(%rsp)

    /* F[2] = rho*u*v */
    movsd   \foff(%rsp), %xmm1
    mulsd   16(\base), %xmm1
    movsd   %xmm1, \foff+16(%rsp)

    /* F[3] = rho*u*w */
    movsd   \foff(%rsp), %xmm1
    mulsd   24(\base), %xmm1
    movsd   %xmm1, \foff+24(%rsp)

    /* F[4] = (E+p)*u */
    addsd   32(\base), %xmm2
    mulsd   8(\base), %xmm2
    movsd   %xmm2, \foff+32(%rsp)
    .endm

    .globl spark_riemann
    .type  spark_riemann, @function
    .p2align 4
spark_riemann:
    /*
     * rdi = n, subsequently the number of remaining faces
     * rsi = qm, subsequently the current R state
     * rdx = qp, subsequently the current L state
     * rcx = current left shock entry
     * r8  = hybrid
     * r9  = current output flux
     * xmm0 = tiny on entry
     */
    subq    $FRAME, %rsp
    movsd   %xmm0, TINY(%rsp)
    xorpd   %xmm15, %xmm15

    incq    %rdi                    /* n+1 faces */
    addq    $56, %rsi               /* qm state of cell 0 */

.Lface_loop:
    /* rdx = qp cell f-1, rsi = qm cell f. */
    CHECK_TINY %rdx, 0
    CHECK_TINY %rsi, 0
    CHECK_TINY %rdx, 32
    CHECK_TINY %rsi, 32

    /* Sound speeds. */
    movsd   40(%rdx), %xmm0
    mulsd   32(%rdx), %xmm0
    divsd   0(%rdx), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CL(%rsp)

    movsd   40(%rsi), %xmm0
    mulsd   32(%rsi), %xmm0
    divsd   0(%rsi), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, CR(%rsp)

    /* SL = min(uL-cL, uR-cR). */
    movsd   8(%rdx), %xmm0
    subsd   CL(%rsp), %xmm0
    movsd   8(%rsi), %xmm1
    subsd   CR(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SL(%rsp)

    /* SR = max(uL+cL, uR+cR). */
    movsd   8(%rdx), %xmm0
    addsd   CL(%rsp), %xmm0
    movsd   8(%rsi), %xmm1
    addsd   CR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SR(%rsp)

    MAKE_UF %rdx, UL, FL
    MAKE_UF %rsi, UR, FR

    /* Select HLLE only when hybrid and an adjacent shock are present. */
    testq   %r8, %r8
    je      .Lhllc
    cmpq    $0, 0(%rcx)
    jne     .Lhlle
    cmpq    $0, 8(%rcx)
    je      .Lhllc

.Lhlle:
    movsd   SL(%rsp), %xmm0
    comisd  %xmm15, %xmm0
    ja      .Lcopy_fl               /* SL > 0 */

    movsd   SR(%rsp), %xmm0
    comisd  %xmm15, %xmm0
    jb      .Lcopy_fr               /* SR < 0 */

    /*
     * F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
     * xmm0 = SR*SL, xmm2 = SR-SL, xmm3 = SR, xmm4 = SL.
     */
    movsd   SR(%rsp), %xmm3
    movsd   SL(%rsp), %xmm4
    movsd   %xmm3, %xmm2
    subsd   %xmm4, %xmm2
    movsd   %xmm3, %xmm0
    mulsd   %xmm4, %xmm0

    xorl    %r10d, %r10d
.Lhlle_component_loop:
    movsd   FL(%rsp,%r10,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   FR(%rsp,%r10,8), %xmm5
    mulsd   %xmm4, %xmm5
    subsd   %xmm5, %xmm1

    movsd   UR(%rsp,%r10,8), %xmm5
    subsd   UL(%rsp,%r10,8), %xmm5
    mulsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm1
    divsd   %xmm2, %xmm1
    movsd   %xmm1, 0(%r9,%r10,8)

    incq    %r10
    cmpq    $5, %r10
    jb      .Lhlle_component_loop
    jmp     .Lface_done

.Lhllc:
    movsd   SL(%rsp), %xmm0
    comisd  %xmm15, %xmm0
    jae     .Lcopy_fl               /* SL >= 0 */

    /*
     * qs numerator and denominator.
     * xmm0 = SR-uR, xmm1 = denominator, xmm2 = numerator,
     * xmm3 = SL-uL, xmm4 = rhoL*(SL-uL).
     */
    movsd   SR(%rsp), %xmm0
    subsd   8(%rsi), %xmm0
    movsd   0(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   UR+8(%rsp), %xmm2
    mulsd   %xmm0, %xmm2

    movsd   SL(%rsp), %xmm3
    subsd   8(%rdx), %xmm3
    movsd   0(%rdx), %xmm4
    mulsd   %xmm3, %xmm4
    subsd   %xmm4, %xmm1

    movsd   UL+8(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm2
    addsd   32(%rdx), %xmm2
    subsd   32(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, QS(%rsp)

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd   %xmm2, %xmm0
    subsd   8(%rdx), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   32(%rdx), %xmm0
    movsd   %xmm0, PS(%rsp)

    movsd   QS(%rsp), %xmm0
    comisd  %xmm15, %xmm0
    jae     .Lstar_left             /* qs >= 0 */

    movsd   SR(%rsp), %xmm0
    comisd  %xmm15, %xmm0
    jae     .Lstar_right            /* qs < 0 and SR >= 0 */
    jmp     .Lcopy_fr

.Lstar_left:
    movq    %rdx, %r10              /* selected state K = L */
    leaq    UL(%rsp), %r11
    movsd   SL(%rsp), %xmm0
    jmp     .Lstar_make

.Lstar_right:
    movq    %rsi, %r10              /* selected state K = R */
    leaq    UR(%rsp), %r11
    movsd   SR(%rsp), %xmm0

.Lstar_make:
    /* xmm0 = S; r10 = K state; r11 = selected U, selected F is +80. */
    movsd   %xmm0, SS(%rsp)
    subsd   QS(%rsp), %xmm0
    movsd   %xmm0, DD(%rsp)         /* d = S-qs */

    /* ratio = rhoK*(S-uK)/d; TMP = S-uK. */
    movsd   SS(%rsp), %xmm0
    subsd   8(%r10), %xmm0
    movsd   %xmm0, TMP(%rsp)
    mulsd   0(%r10), %xmm0
    divsd   DD(%rsp), %xmm0
    movsd   %xmm0, RATIO(%rsp)
    movsd   %xmm0, US(%rsp)

    movsd   RATIO(%rsp), %xmm1
    mulsd   QS(%rsp), %xmm1
    movsd   %xmm1, US+8(%rsp)

    movsd   RATIO(%rsp), %xmm1
    mulsd   16(%r10), %xmm1
    movsd   %xmm1, US+16(%rsp)

    movsd   RATIO(%rsp), %xmm1
    mulsd   24(%r10), %xmm1
    movsd   %xmm1, US+24(%rsp)

    /* Us[4] = E*(S-u)/d + (ps*qs-p*u)/d. */
    movsd   32(%r11), %xmm0
    mulsd   TMP(%rsp), %xmm0
    divsd   DD(%rsp), %xmm0

    movsd   PS(%rsp), %xmm1
    mulsd   QS(%rsp), %xmm1
    movsd   32(%r10), %xmm2
    mulsd   8(%r10), %xmm2
    subsd   %xmm2, %xmm1
    divsd   DD(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, US+32(%rsp)

    /* F = FK + S*(Us-UK). */
    movsd   SS(%rsp), %xmm0
    xorl    %r10d, %r10d
.Lhllc_component_loop:
    movsd   US(%rsp,%r10,8), %xmm1
    subsd   0(%r11,%r10,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   80(%r11,%r10,8), %xmm1
    movsd   %xmm1, 0(%r9,%r10,8)
    incq    %r10
    cmpq    $5, %r10
    jb      .Lhllc_component_loop
    jmp     .Lface_done

.Lcopy_fl:
    xorl    %r10d, %r10d
.Lcopy_fl_loop:
    movsd   FL(%rsp,%r10,8), %xmm0
    movsd   %xmm0, 0(%r9,%r10,8)
    incq    %r10
    cmpq    $5, %r10
    jb      .Lcopy_fl_loop
    jmp     .Lface_done

.Lcopy_fr:
    xorl    %r10d, %r10d
.Lcopy_fr_loop:
    movsd   FR(%rsp,%r10,8), %xmm0
    movsd   %xmm0, 0(%r9,%r10,8)
    incq    %r10
    cmpq    $5, %r10
    jb      .Lcopy_fr_loop
    jmp     .Lface_done

.Lzero_face:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lface_done:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $8, %rcx
    addq    $40, %r9
    subq    $1, %rdi
    jnz     .Lface_loop

    addq    $FRAME, %rsp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits

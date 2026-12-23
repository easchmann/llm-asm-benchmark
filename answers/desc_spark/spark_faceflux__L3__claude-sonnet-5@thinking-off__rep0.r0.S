/* call-id: 176051 */
.section .rodata
.align 16
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Lone:       .double 1.0
.Lzero:      .double 0.0
.Ltiny99:    .double 1e-99
.Lc085:      .double 0.85
.Lc075:      .double 0.75
.Linv010:    .double 10.0
.Linv050:    .double 2.0
.Lw1310_12:  .double 1.0833333333333333
.Lquarter:   .double 0.25
.Lw1r:       .double 0.1
.Lw2r:       .double 0.6
.Lw3r:       .double 0.3
.Lw1l:       .double 0.3
.Lw2l:       .double 0.6
.Lw3l:       .double 0.1
.Leps36:     .double 1e-36
.Lsixth:     .double 0.16666666666666666
.Lhalf:      .double 0.5
.Ltwo:       .double 2.0
.Lneg7:      .double -7.0
.Lneg4:      .double -4.0
.Lneg1:      .double -1.0
.Lthree:     .double 3.0
.Lfive:      .double 5.0
.Leleven:    .double 11.0

.text
.equ QS, 56
.equ FS, 40

.equ L_N,        -8
.equ L_Q,        -16
.equ L_SHOCK,    -24
.equ L_HYBRID,   -32
.equ L_TINY,     -40
.equ L_SMALLD,   -48
.equ L_SMALLP,   -56
.equ L_CVISC,    -64
.equ L_FLUX,     -72
.equ L_CELLCNT,  -80
.equ L_CHI,      -88
.equ L_LBUF,     -96
.equ L_RBUF,     -104
.equ L_S0,       -112
.equ L_S1,       -120
.equ L_S2,       -128
.equ L_S3,       -136
.equ L_S4,       -144
.equ L_B1,       -152
.equ L_B2,       -160
.equ L_B3,       -168
.equ L_TAU,      -176
.equ L_C1,       -184
.equ L_C2,       -192
.equ L_C3,       -200
.equ L_PR1,      -208
.equ L_PR2,      -216
.equ L_PR3,      -224
.equ L_W1,       -232
.equ L_W2,       -240
.equ L_W3,       -248
.equ L_WSUM,     -256
.equ L_RIGHTV,   -264
.equ L_LEFTV,    -272
.equ L_C,        -280
.equ L_V,        -288
.equ L_CHIVAL,   -296
.equ L_T0,       -304
.equ L_T1,       -312
.equ L_T2,       -320
.equ L_T3,       -328
.equ L_FRAMESZ,  352

.globl spark_faceflux
.type spark_faceflux,@function
spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $L_FRAMESZ, %rsp
    and  $-16, %rsp

    mov  %rdi, L_N(%rbp)
    mov  %rsi, L_Q(%rbp)
    mov  %rdx, L_SHOCK(%rbp)
    mov  %rcx, L_HYBRID(%rbp)
    movsd %xmm0, L_TINY(%rbp)
    movsd %xmm1, L_SMALLD(%rbp)
    movsd %xmm2, L_SMALLP(%rbp)
    movsd %xmm3, L_CVISC(%rbp)
    mov  %r8,  L_FLUX(%rbp)

    mov  %rdi, %rax
    add  $2, %rax
    mov  %rax, L_CELLCNT(%rbp)

    mov  %rax, %rcx
    mov  %rcx, %r8
    shl  $3, %r8
    mov  %rcx, %r9
    imul $56, %r9, %r9
    mov  %r8, %r10
    add  %r9, %r10
    add  %r9, %r10
    add  $16, %r10
    and  $-16, %r10
    sub  %r10, %rsp
    mov  %rsp, %r10
    lea  (%r10,%r8), %r11
    lea  (%r11,%r9), %rax
    mov  %r10, L_CHI(%rbp)
    mov  %r11, L_LBUF(%rbp)
    mov  %rax, L_RBUF(%rbp)

    /* ============ Step 1: flattening coefficients ============ */
    mov  L_N(%rbp), %r15
    mov  $-1, %r12
.Lflat_cloop:
    cmp  %r15, %r12
    jg   .Lflat_cdone

    mov  %r12, %rdi
    dec  %rdi
    call .Lflatval
    movsd %xmm0, L_T0(%rbp)

    mov  %r12, %rdi
    call .Lflatval
    movsd L_T0(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, L_T0(%rbp)

    mov  %r12, %rdi
    inc  %rdi
    call .Lflatval
    movsd L_T0(%rbp), %xmm1
    minsd %xmm0, %xmm1

    mov  L_CHI(%rbp), %rbx
    lea  1(%r12), %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    movsd %xmm1, (%rbx,%rcx)

    inc  %r12
    jmp  .Lflat_cloop
.Lflat_cdone:

    /* ============ Step 2: reconstruction ============ */
    mov  L_N(%rbp), %r15
    mov  $-1, %r12
.Lrec_cloop:
    cmp  %r15, %r12
    jg   .Lrec_cdone
    mov  %r12, L_C(%rbp)

    xor  %r13, %r13
.Lrec_vloop:
    cmp  $7, %r13
    jge  .Lrec_vdone
    mov  %r13, L_V(%rbp)

    mov  L_Q(%rbp), %r14
    mov  L_C(%rbp), %rax
    add  $2, %rax
    mov  L_V(%rbp), %r9

    mov  %rax, %rcx
    imul $QS, %rcx, %rcx
    lea  (%r14,%rcx), %rdx
    movsd (%rdx,%r9,8), %xmm0
    movsd %xmm0, L_S0(%rbp)

    lea  1(%rax), %rsi
    imul $QS, %rsi, %rsi
    lea  (%r14,%rsi), %rdx
    movsd (%rdx,%r9,8), %xmm0
    movsd %xmm0, L_S1(%rbp)

    lea  2(%rax), %rsi
    imul $QS, %rsi, %rsi
    lea  (%r14,%rsi), %rdx
    movsd (%rdx,%r9,8), %xmm0
    movsd %xmm0, L_S2(%rbp)

    lea  3(%rax), %rsi
    imul $QS, %rsi, %rsi
    lea  (%r14,%rsi), %rdx
    movsd (%rdx,%r9,8), %xmm0
    movsd %xmm0, L_S3(%rbp)

    lea  4(%rax), %rsi
    imul $QS, %rsi, %rsi
    lea  (%r14,%rsi), %rdx
    movsd (%rdx,%r9,8), %xmm0
    movsd %xmm0, L_S4(%rbp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd L_S0(%rbp), %xmm0
    movsd L_S1(%rbp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd L_S2(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lw1310_12(%rip), %xmm0
    movsd %xmm0, L_T0(%rbp)

    movsd L_S0(%rbp), %xmm0
    movsd L_S1(%rbp), %xmm1
    mulsd .Lneg4(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd L_S2(%rbp), %xmm1
    mulsd .Lthree(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lquarter(%rip), %xmm0
    addsd L_T0(%rbp), %xmm0
    movsd %xmm0, L_B1(%rbp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd L_S1(%rbp), %xmm0
    movsd L_S2(%rbp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd L_S3(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lw1310_12(%rip), %xmm0
    movsd %xmm0, L_T0(%rbp)

    movsd L_S1(%rbp), %xmm0
    subsd L_S3(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lquarter(%rip), %xmm0
    addsd L_T0(%rbp), %xmm0
    movsd %xmm0, L_B2(%rbp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd L_S2(%rbp), %xmm0
    movsd L_S3(%rbp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd L_S4(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lw1310_12(%rip), %xmm0
    movsd %xmm0, L_T0(%rbp)

    movsd L_S2(%rbp), %xmm0
    mulsd .Lthree(%rip), %xmm0
    movsd L_S3(%rbp), %xmm1
    mulsd .Lneg4(%rip), %xmm1
    addsd %xmm1, %xmm0
    addsd L_S4(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lquarter(%rip), %xmm0
    addsd L_T0(%rbp), %xmm0
    movsd %xmm0, L_B3(%rbp)

    /* tau = |b1-b3| */
    movsd L_B1(%rbp), %xmm0
    subsd L_B3(%rbp), %xmm0
    andpd .Labsmask(%rip), %xmm0
    movsd %xmm0, L_TAU(%rbp)

    /* c1,c2,c3 */
    movsd L_B1(%rbp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd L_TAU(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, L_C1(%rbp)

    movsd L_B2(%rbp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd L_TAU(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, L_C2(%rbp)

    movsd L_B3(%rbp), %xmm0
    addsd .Leps36(%rip), %xmm0
    movsd L_TAU(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, L_C3(%rbp)

    /* pr1=(2s0-7s1+11s2)/6, pr2=(-s1+5s2+2s3)/6, pr3=(2s2+5s3-s4)/6 */
    movsd L_S0(%rbp), %xmm0
    addsd %xmm0, %xmm0
    movsd L_S1(%rbp), %xmm1
    mulsd .Lneg7(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd L_S2(%rbp), %xmm1
    mulsd .Leleven(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lsixth(%rip), %xmm0
    movsd %xmm0, L_PR1(%rbp)

    movsd L_S1(%rbp), %xmm0
    mulsd .Lneg1(%rip), %xmm0
    movsd L_S2(%rbp), %xmm1
    mulsd .Lfive(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd L_S3(%rbp), %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lsixth(%rip), %xmm0
    movsd %xmm0, L_PR2(%rbp)

    movsd L_S2(%rbp), %xmm0
    addsd %xmm0, %xmm0
    movsd L_S3(%rbp), %xmm1
    mulsd .Lfive(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd L_S4(%rbp), %xmm0
    mulsd .Lsixth(%rip), %xmm0
    movsd %xmm0, L_PR3(%rbp)

    /* RIGHT weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize, combine */
    movsd L_C1(%rbp), %xmm0
    mulsd .Lw1r(%rip), %xmm0
    movsd %xmm0, L_W1(%rbp)
    movsd L_C2(%rbp), %xmm0
    mulsd .Lw2r(%rip), %xmm0
    movsd %xmm0, L_W2(%rbp)
    movsd L_C3(%rbp), %xmm0
    mulsd .Lw3r(%rip), %xmm0
    movsd %xmm0, L_W3(%rbp)
    movsd L_W1(%rbp), %xmm0
    addsd L_W2(%rbp), %xmm0
    addsd L_W3(%rbp), %xmm0
    movsd %xmm0, L_WSUM(%rbp)

    movsd L_PR1(%rbp), %xmm0
    mulsd L_W1(%rbp), %xmm0
    movsd L_PR2(%rbp), %xmm1
    mulsd L_W2(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd L_PR3(%rbp), %xmm1
    mulsd L_W3(%rbp), %xmm1
    addsd %xmm1, %xmm0
    divsd L_WSUM(%rbp), %xmm0
    movsd %xmm0, L_RIGHTV(%rbp)

    /* second set of polynomials for LEFT:
       pl1=(-s0+5s1+2s2)/6, pl2=(2s1+5s2-s3)/6, pl3=(11s2-7s3+2s4)/6 */
    movsd L_S0(%rbp), %xmm0
    mulsd .Lneg1(%rip), %xmm0
    movsd L_S1(%rbp), %xmm1
    mulsd .Lfive(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd L_S2(%rbp), %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lsixth(%rip), %xmm0
    movsd %xmm0, L_PR1(%rbp)             /* reuse PR1 slot for pl1 */

    movsd L_S1(%rbp), %xmm0
    addsd %xmm0, %xmm0
    movsd L_S2(%rbp), %xmm1
    mulsd .Lfive(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd L_S3(%rbp), %xmm0
    mulsd .Lsixth(%rip), %xmm0
    movsd %xmm0, L_PR2(%rbp)              /* pl2 */

    movsd L_S2(%rbp), %xmm0
    mulsd .Leleven(%rip), %xmm0
    movsd L_S3(%rbp), %xmm1
    mulsd .Lneg7(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd L_S4(%rbp), %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lsixth(%rip), %xmm0
    movsd %xmm0, L_PR3(%rbp)              /* pl3 */

    /* LEFT weights: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd L_C1(%rbp), %xmm0
    mulsd .Lw1l(%rip), %xmm0
    movsd %xmm0, L_W1(%rbp)
    movsd L_C2(%rbp), %xmm0
    mulsd .Lw2l(%rip), %xmm0
    movsd %xmm0, L_W2(%rbp)
    movsd L_C3(%rbp), %xmm0
    mulsd .Lw3l(%rip), %xmm0
    movsd %xmm0, L_W3(%rbp)
    movsd L_W1(%rbp), %xmm0
    addsd L_W2(%rbp), %xmm0
    addsd L_W3(%rbp), %xmm0
    movsd %xmm0, L_WSUM(%rbp)

    movsd L_PR1(%rbp), %xmm0
    mulsd L_W1(%rbp), %xmm0
    movsd L_PR2(%rbp), %xmm1
    mulsd L_W2(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd L_PR3(%rbp), %xmm1
    mulsd L_W3(%rbp), %xmm1
    addsd %xmm1, %xmm0
    divsd L_WSUM(%rbp), %xmm0
    movsd %xmm0, L_LEFTV(%rbp)

    /* mix with chi[c] : value = chi*value + (1-chi)*s2 */
    mov  L_CHI(%rbp), %rbx
    mov  L_C(%rbp), %rax
    inc  %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    movsd (%rbx,%rcx), %xmm0
    movsd %xmm0, L_CHIVAL(%rbp)

    movsd L_RIGHTV(%rbp), %xmm0
    mulsd L_CHIVAL(%rbp), %xmm0
    movsd .Lone(%rip), %xmm1
    subsd L_CHIVAL(%rbp), %xmm1
    movsd L_S2(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, L_RIGHTV(%rbp)

    movsd L_LEFTV(%rbp), %xmm0
    mulsd L_CHIVAL(%rbp), %xmm0
    movsd .Lone(%rip), %xmm1
    subsd L_CHIVAL(%rbp), %xmm1
    movsd L_S2(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, L_LEFTV(%rbp)

    /* if (right-s2)*(s2-left) <= 0, both become s2 */
    movsd L_RIGHTV(%rbp), %xmm0
    subsd L_S2(%rbp), %xmm0
    movsd L_S2(%rbp), %xmm1
    subsd L_LEFTV(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja   .Lrec_nomix
    movsd L_S2(%rbp), %xmm0
    movsd %xmm0, L_RIGHTV(%rbp)
    movsd %xmm0, L_LEFTV(%rbp)
.Lrec_nomix:

    /* clamp density(v==0) to smalldens, pressure(v==4) to smallpres */
    mov  L_V(%rbp), %rax
    cmp  $0, %rax
    jne  .Lrec_notdens
    movsd L_RIGHTV(%rbp), %xmm0
    maxsd L_SMALLD(%rbp), %xmm0
    movsd %xmm0, L_RIGHTV(%rbp)
    movsd L_LEFTV(%rbp), %xmm0
    maxsd L_SMALLD(%rbp), %xmm0
    movsd %xmm0, L_LEFTV(%rbp)
.Lrec_notdens:
    mov  L_V(%rbp), %rax
    cmp  $4, %rax
    jne  .Lrec_notpres
    movsd L_RIGHTV(%rbp), %xmm0
    maxsd L_SMALLP(%rbp), %xmm0
    movsd %xmm0, L_RIGHTV(%rbp)
    movsd L_LEFTV(%rbp), %xmm0
    maxsd L_SMALLP(%rbp), %xmm0
    movsd %xmm0, L_LEFTV(%rbp)
.Lrec_notpres:

    /* store into Lbuf/Rbuf at index (c+1)*7+v */
    mov  L_C(%rbp), %rax
    inc  %rax
    imul $7, %rax, %rax
    add  L_V(%rbp), %rax
    mov  %rax, %rcx
    shl  $3, %rcx

    mov  L_LBUF(%rbp), %rbx
    movsd L_LEFTV(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rcx)

    mov  L_RBUF(%rbp), %rbx
    movsd L_RIGHTV(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rcx)

    mov  L_V(%rbp), %r13
    inc  %r13
    mov  L_C(%rbp), %r12
    jmp  .Lrec_vloop
.Lrec_vdone:
    mov  L_C(%rbp), %r12
    inc  %r12
    jmp  .Lrec_cloop
.Lrec_cdone:

    /* ============ Step 3 & 4: Riemann solver + viscosity per face ============ */
    mov  L_N(%rbp), %r15
    mov  $0, %r12                       /* face f */
.Lface_loop:
    cmp  %r15, %r12
    jg   .Lface_done

    /* Left state = Rbuf at cell idx (f-1+1)=f ; Right state = Lbuf at cell idx (f+1) */
    mov  L_RBUF(%rbp), %rbx
    mov  %r12, %rax
    imul $7, %rax, %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    lea  (%rbx,%rcx), %r8                /* left state base (7 doubles) */

    mov  L_LBUF(%rbp), %rbx
    mov  %r12, %rax
    inc  %rax
    imul $7, %rax, %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    lea  (%rbx,%rcx), %r9                /* right state base (7 doubles) */

    /* load densities/pressures */
    movsd 0(%r8), %xmm0      /* rhoL */
    movsd 32(%r8), %xmm1     /* pL */
    movsd 0(%r9), %xmm2      /* rhoR */
    movsd 32(%r9), %xmm3     /* pR */

    /* zero-flux condition: any of the four values is >0 and < tiny */
    mov  L_FLUX(%rbp), %rbx
    mov  %r12, %rax
    imul $FS, %rax, %rax
    lea  (%rbx,%rax), %r14              /* flux dest for this face */

    movsd L_TINY(%rbp), %xmm9

    xorpd %xmm10, %xmm10
    movsd %xmm0, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchk2
    comisd %xmm9, %xmm4
    jae  .Lchk2
    mov  $1, %r11
    jmp  .Lzeroflux_check_done
.Lchk2:
    movsd %xmm1, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchk3
    comisd %xmm9, %xmm4
    jae  .Lchk3
    mov  $1, %r11
    jmp  .Lzeroflux_check_done
.Lchk3:
    movsd %xmm2, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchk4
    comisd %xmm9, %xmm4
    jae  .Lchk4
    mov  $1, %r11
    jmp  .Lzeroflux_check_done
.Lchk4:
    movsd %xmm3, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchknone
    comisd %xmm9, %xmm4
    jae  .Lchknone
    mov  $1, %r11
    jmp  .Lzeroflux_check_done
.Lchknone:
    mov  $0, %r11
.Lzeroflux_check_done:

    cmp  $1, %r11
    jne  .Lface_doriemann
    /* zero flux from Riemann part; still add viscosity later */
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)
    jmp  .Lface_viscosity

.Lface_doriemann:
    /* Left side quantities */
    movsd 0(%r8), %xmm0       /* rhoL */
    movsd 8(%r8), %xmm1        /* uL */
    movsd 16(%r8), %xmm2        /* vL */
    movsd 24(%r8), %xmm3         /* wL */
    movsd 32(%r8), %xmm4          /* pL */
    movsd 40(%r8), %xmm5           /* gammaL */
    movsd 48(%r8), %xmm6             /* eintL (internal energy per volume) */

    movsd %xmm0, L_T0(%rbp)         /* rhoL */
    movsd %xmm1, L_T1(%rbp)         /* uL */
    movsd %xmm2, L_T2(%rbp)         /* vL */
    movsd %xmm3, L_T3(%rbp)         /* wL */
    movsd %xmm4, L_B1(%rbp)          /* pL */
    movsd %xmm5, L_B2(%rbp)          /* gammaL */
    movsd %xmm6, L_B3(%rbp)          /* eintL */

    movsd 0(%r9), %xmm0        /* rhoR */
    movsd 8(%r9), %xmm1         /* uR */
    movsd 16(%r9), %xmm2          /* vR */
    movsd 24(%r9), %xmm3           /* wR */
    movsd 32(%r9), %xmm4            /* pR */
    movsd 40(%r9), %xmm5             /* gammaR */
    movsd 48(%r9), %xmm6               /* eintR */

    movsd %xmm0, L_C1(%rbp)         /* rhoR */
    movsd %xmm1, L_C2(%rbp)         /* uR */
    movsd %xmm2, L_C3(%rbp)         /* vR */
    movsd %xmm3, L_TAU(%rbp)         /* wR */
    movsd %xmm4, L_PR1(%rbp)          /* pR */
    movsd %xmm5, L_PR2(%rbp)          /* gammaR */
    movsd %xmm6, L_PR3(%rbp)          /* eintR */

    /* soundspeed left: sqrt(gammaL*pL/rhoL) */
    movsd L_B2(%rbp), %xmm0
    mulsd L_B1(%rbp), %xmm0
    divsd L_T0(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, L_W1(%rbp)           /* csL */

    movsd L_PR2(%rbp), %xmm0
    mulsd L_PR1(%rbp), %xmm0
    divsd L_C1(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, L_W2(%rbp)            /* csR */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eintL */
    movsd L_T1(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd L_T2(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd L_T3(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    mulsd L_T0(%rbp), %xmm0
    addsd L_B3(%rbp), %xmm0
    movsd %xmm0, L_W3(%rbp)              /* EL */

    movsd L_C2(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd L_C3(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd L_TAU(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    mulsd L_C1(%rbp), %xmm0
    addsd L_PR3(%rbp), %xmm0
    movsd %xmm0, L_WSUM(%rbp)             /* ER */

    /* conserved: UL=(rhoL,rhoL*uL,rhoL*vL,rhoL*wL,EL); store at stack block */
    /* physical flux left: FL=(rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    /* We'll compute and store UL,FL,UR,FR into a local array of 5 doubles each */
    sub  $160, %rsp           /* UL,FL,UR,FR : 4*5*8=160 bytes */
    mov  %rsp, %r10

    movsd L_T0(%rbp), %xmm0
    movsd %xmm0, 0(%r10)                /* UL[0]=rhoL */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, 8(%r10)                 /* UL[1]=rhoL*uL */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T2(%rbp), %xmm0
    movsd %xmm0, 16(%r10)                 /* UL[2] */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T3(%rbp), %xmm0
    movsd %xmm0, 24(%r10)                  /* UL[3] */
    movsd L_W3(%rbp), %xmm0
    movsd %xmm0, 32(%r10)                   /* UL[4]=EL */

    /* FL */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, 40(%r10)                   /* FL[0] */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    addsd L_B1(%rbp), %xmm0
    movsd %xmm0, 48(%r10)                    /* FL[1] */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    mulsd L_T2(%rbp), %xmm0
    movsd %xmm0, 56(%r10)                    /* FL[2] */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    mulsd L_T3(%rbp), %xmm0
    movsd %xmm0, 64(%r10)                     /* FL[3] */
    movsd L_W3(%rbp), %xmm0
    addsd L_B1(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, 72(%r10)                      /* FL[4] */

    /* UR */
    movsd L_C1(%rbp), %xmm0
    movsd %xmm0, 80(%r10)
    movsd L_C1(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    movsd %xmm0, 88(%r10)
    movsd L_C1(%rbp), %xmm0
    mulsd L_C3(%rbp), %xmm0
    movsd %xmm0, 96(%r10)
    movsd L_C1(%rbp), %xmm0
    mulsd L_TAU(%rbp), %xmm0
    movsd %xmm0, 104(%r10)
    movsd L_WSUM(%rbp), %xmm0
    movsd %xmm0, 112(%r10)

    /* FR */
    movsd L_C1(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    movsd %xmm0, 120(%r10)
    movsd L_C1(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    addsd L_PR1(%rbp), %xmm0
    movsd %xmm0, 128(%r10)
    movsd L_C1(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    mulsd L_C3(%rbp), %xmm0
    movsd %xmm0, 136(%r10)
    movsd L_C1(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    mulsd L_TAU(%rbp), %xmm0
    movsd %xmm0, 144(%r10)
    movsd L_WSUM(%rbp), %xmm0
    addsd L_PR1(%rbp), %xmm0
    mulsd L_C2(%rbp), %xmm0
    movsd %xmm0, 152(%r10)

    /* SL = min(uL-csL, uR-csR) ; SR = max(uL+csL, uR+csR) */
    movsd L_T1(%rbp), %xmm0
    subsd L_W1(%rbp), %xmm0
    movsd L_C2(%rbp), %xmm1
    subsd L_W2(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, L_PR1(%rbp)              /* SL (reuse slot, pR no longer needed) */

    movsd L_T1(%rbp), %xmm0
    addsd L_W1(%rbp), %xmm0
    movsd L_C2(%rbp), %xmm1
    addsd L_W2(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, L_PR2(%rbp)              /* SR (reuse slot) */

    /* determine shock flag for f-1 and f */
    mov  L_SHOCK(%rbp), %rbx
    mov  %r12, %rax             /* f */
    mov  %rax, %rcx
    shl  $3, %rcx
    mov  (%rbx,%rcx), %rdx        /* shock[f+1-... ] need index mapping: shock[i+1]=cell i.
                                     cell f-1 => index (f-1)+1=f ; cell f => index f+1 */
    /* shock[f] -> cell f-1 flag */
    mov  (%rbx,%rcx), %r13          /* r13 = shock value at index f (cell f-1) */
    lea  1(%r12), %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    mov  (%rbx,%rcx), %rax          /* shock value at index f+1 (cell f) */
    or   %rax, %r13                  /* nonzero if either flagged */

    mov  L_HYBRID(%rbp), %rax
    test %rax, %rax
    jz   .Lriemann_normal
    test %r13, %r13
    jz   .Lriemann_normal

    /* HYBRID shock branch: HLL */
    movsd L_PR1(%rbp), %xmm0      /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja   .Lhll_useleft
    movsd L_PR2(%rbp), %xmm0      /* SR */
    comisd %xmm1, %xmm0
    jb   .Lhll_useright
    /* HLL average */
    mov  %r10, %rbx               /* base of UL/FL/UR/FR block */
    xor  %r11, %r11
.Lhll_loop:
    cmp  $5, %r11
    jge  .Lhll_loopdone
    mov  %r11, %rax
    shl  $3, %rax
    movsd 40(%rbx,%rax), %xmm0     /* FL[i] */
    mulsd L_PR2(%rbp), %xmm0        /* SR*FL[i] */
    movsd 120(%rbx,%rax), %xmm1      /* FR[i] */
    mulsd L_PR1(%rbp), %xmm1          /* SL*FR[i] */
    subsd %xmm1, %xmm0
    movsd 80(%rbx,%rax), %xmm1          /* UR[i] */
    subsd 0(%rbx,%rax), %xmm1             /* UR-UL */
    mulsd L_PR2(%rbp), %xmm1
    mulsd L_PR1(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd L_PR2(%rbp), %xmm1
    subsd L_PR1(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lhll_loop
.Lhll_loopdone:
    jmp  .Lface_viscosity

.Lhll_useleft:
    mov  $0, %r11
.Lhll_copyloop1:
    cmp  $5, %r11
    jge  .Lface_viscosity
    mov  %r11, %rax
    shl  $3, %rax
    movsd 40(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lhll_copyloop1
.Lhll_useright:
    mov  $0, %r11
.Lhll_copyloop2:
    cmp  $5, %r11
    jge  .Lface_viscosity
    mov  %r11, %rax
    shl  $3, %rax
    movsd 120(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lhll_copyloop2

.Lriemann_normal:
    movsd L_PR1(%rbp), %xmm0        /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae  .Lnorm_useleftflux
    /* compute qs and ps */
    movsd L_PR2(%rbp), %xmm0        /* SR */
    subsd L_C2(%rbp), %xmm0          /* SR-uR */
    mulsd L_C1(%rbp), %xmm0           /* rhoR*(SR-uR) */
    mulsd L_C2(%rbp), %xmm0            /* rhoR*uR*(SR-uR) */
    movsd %xmm0, L_W3(%rbp)              /* termA */

    movsd L_PR1(%rbp), %xmm0
    subsd L_T1(%rbp), %xmm0
    mulsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, L_WSUM(%rbp)             /* termB = rhoL*uL*(SL-uL) */

    movsd L_W3(%rbp), %xmm0
    subsd L_WSUM(%rbp), %xmm0
    addsd L_B1(%rbp), %xmm0
    subsd L_PR1(%rbp)... 

/* call-id: 995912 */
.section .rodata
.align 16
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
.Lone:       .double 1.0
.Lzero:      .double 0.0
.Ltiny99:    .double 1e-99
.Lc085:      .double 0.85
.Lc075:      .double 0.75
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
.Linv01:     .double 10.0
.Linv005:    .double 0.5

.text
.equ QS, 56
.equ FS, 40

/* frame-relative local slots (rbp-based) */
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
.equ L_SL,       -336
.equ L_SR,       -344
.equ L_QS,       -352
.equ L_PS,       -360
.equ L_FRAMESZ,  384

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

    /* allocate: CHI array: (n+2) doubles ; LBUF/RBUF: (n+2)*7 doubles each */
    mov  %rax, %rcx
    mov  %rcx, %r8
    shl  $3, %r8                 /* chi bytes */
    mov  %rcx, %r9
    imul $56, %r9, %r9            /* lbuf/rbuf bytes each */
    mov  %r8, %r10
    add  %r9, %r10
    add  %r9, %r10
    add  $32, %r10
    and  $-16, %r10
    sub  %r10, %rsp
    mov  %rsp, %r10
    lea  (%r10,%r8), %r11
    lea  (%r11,%r9), %rax
    mov  %r10, L_CHI(%rbp)
    mov  %r11, L_LBUF(%rbp)
    mov  %rax, L_RBUF(%rbp)

    /* ============ Step 1: flattening coefficients ============ */
    /* chi array indexed by (cell+1), covering cell -1..n => index 0..n+1 */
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

    jmp  .Lstep2_start

/* -------------------------------------------------------------
   .Lflatval: compute the value for a given j (passed in rdi)
   used inside flatten formula.
   returns value in xmm0
   j+1 velocities, j-1 velocities, pressures at j+2,j-2,j+1,j-1,j
   ------------------------------------------------------------- */
.Lflatval:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov  %rdi, %r12                  /* j */
    mov  L_Q(%rbp), %r14

    /* helper: cell index -> q pointer = r14 + (idx+4)*QS */
    /* pressure at j-2 */
    lea  -2(%r12), %rax
    add  $4, %rax
    imul $QS, %rax, %rax
    lea  (%r14,%rax), %rbx
    movsd 32(%rbx), %xmm0
    movsd %xmm0, L_T1(%rbp)              /* p(j-2) */

    lea  2(%r12), %rax
    add  $4, %rax
    imul $QS, %rax, %rax
    lea  (%r14,%rax), %rbx
    movsd 32(%rbx), %xmm0
    movsd %xmm0, L_T2(%rbp)              /* p(j+2) */

    lea  -1(%r12), %rax
    add  $4, %rax
    imul $QS, %rax, %rax
    lea  (%r14,%rax), %rbx
    movsd 32(%rbx), %xmm0
    movsd %xmm0, L_T3(%rbp)              /* p(j-1) */
    movsd 8(%rbx), %xmm1
    movsd %xmm1, L_SL(%rbp)               /* u(j-1) */

    lea  1(%r12), %rax
    add  $4, %rax
    imul $QS, %rax, %rax
    lea  (%r14,%rax), %rbx
    movsd 32(%rbx), %xmm0
    movsd %xmm0, L_SR(%rbp)               /* p(j+1) */
    movsd 8(%rbx), %xmm1
    movsd %xmm1, L_QS(%rbp)                /* u(j+1) */

    lea  0(%r12), %rax
    add  $4, %rax
    imul $QS, %rax, %rax
    lea  (%r14,%rax), %rbx
    movsd 32(%rbx), %xmm0
    movsd %xmm0, L_PS(%rbp)                 /* p(j) */
    movsd 40(%rbx), %xmm1
    movsd %xmm1, L_B1(%rbp)                  /* gamma(j) */

    /* d = |p(j+1)-p(j-1)| */
    movsd L_SR(%rbp), %xmm0
    subsd L_T3(%rbp), %xmm0
    andpd .Labsmask(%rip), %xmm0
    movsd %xmm0, L_B2(%rbp)                    /* d */

    /* denom = |p(j+2)-p(j-2)|, clamp to >=1e-99 */
    movsd L_T2(%rbp), %xmm0
    subsd L_T1(%rbp), %xmm0
    andpd .Labsmask(%rip), %xmm0
    maxsd .Ltiny99(%rip), %xmm0
    movsd %xmm0, L_B3(%rbp)                      /* denom */

    /* beta = d/denom */
    movsd L_B2(%rbp), %xmm0
    divsd L_B3(%rbp), %xmm0
    movsd %xmm0, L_TAU(%rbp)                       /* beta */

    /* z = d/(gamma*p(j)) */
    movsd L_B1(%rbp), %xmm0
    mulsd L_PS(%rbp), %xmm0
    movsd L_B2(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, L_C1(%rbp)                         /* z */

    /* val_beta = clamp((0.85-beta)/0.10, 0, 1) */
    movsd .Lc085(%rip), %xmm0
    subsd L_TAU(%rbp), %xmm0
    divsd .Linv01(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, L_C2(%rbp)                          /* val_beta clamped */

    /* val_z = min((0.75-z)/0.50, 1)  -- "capped at 1" only; no lower clamp spec'd but natural floor isn't required */
    movsd .Lc075(%rip), %xmm0
    subsd L_C1(%rbp), %xmm0
    divsd .Ltwo(%rip), %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, L_C3(%rbp)                           /* val_z */

    /* if u(j+1) < u(j-1): value = max(val_beta, val_z); else value = 1 */
    movsd L_QS(%rbp), %xmm0
    movsd L_SL(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe  .Lflatval_one
    movsd L_C2(%rbp), %xmm0
    maxsd L_C3(%rbp), %xmm0
    jmp  .Lflatval_done
.Lflatval_one:
    movsd .Lone(%rip), %xmm0
.Lflatval_done:
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.Lstep2_start:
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

    /* pl1=(-s0+5s1+2s2)/6, pl2=(2s1+5s2-s3)/6, pl3=(11s2-7s3+2s4)/6 */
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

    /* Left state = Rbuf at cell idx f (c=f-1 -> idx f) ; Right state = Lbuf at cell idx f+1 */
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

    mov  L_FLUX(%rbp), %rbx
    mov  %r12, %rax
    imul $FS, %rax, %rax
    lea  (%rbx,%rax), %r14              /* flux dest for this face */

    /* load densities/pressures */
    movsd 0(%r8), %xmm0      /* rhoL */
    movsd 32(%r8), %xmm1     /* pL */
    movsd 0(%r9), %xmm2      /* rhoR */
    movsd 32(%r9), %xmm3     /* pR */

    movsd L_TINY(%rbp), %xmm9
    xorpd %xmm10, %xmm10

    mov  $0, %r11
    movsd %xmm0, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchk2
    comisd %xmm9, %xmm4
    jae  .Lchk2
    mov  $1, %r11
.Lchk2:
    cmp  $1, %r11
    je   .Lzeroflux_check_done
    movsd %xmm1, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchk3
    comisd %xmm9, %xmm4
    jae  .Lchk3
    mov  $1, %r11
.Lchk3:
    cmp  $1, %r11
    je   .Lzeroflux_check_done
    movsd %xmm2, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lchk4
    comisd %xmm9, %xmm4
    jae  .Lchk4
    mov  $1, %r11
.Lchk4:
    cmp  $1, %r11
    je   .Lzeroflux_check_done
    movsd %xmm3, %xmm4
    comisd %xmm10, %xmm4
    jbe  .Lzeroflux_check_done
    comisd %xmm9, %xmm4
    jae  .Lzeroflux_check_done
    mov  $1, %r11
.Lzeroflux_check_done:

    cmp  $1, %r11
    jne  .Lface_doriemann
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
    movsd 48(%r8), %xmm6             /* eintL */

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

    /* build UL,FL,UR,FR into local stack block of 160 bytes */
    sub  $192, %rsp
    and  $-16, %rsp
    mov  %rsp, %r10

    /* UL */
    movsd L_T0(%rbp), %xmm0
    movsd %xmm0, 0(%r10)
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, 8(%r10)
    movsd L_T0(%rbp), %xmm0
    mulsd L_T2(%rbp), %xmm0
    movsd %xmm0, 16(%r10)
    movsd L_T0(%rbp), %xmm0
    mulsd L_T3(%rbp), %xmm0
    movsd %xmm0, 24(%r10)
    movsd L_W3(%rbp), %xmm0
    movsd %xmm0, 32(%r10)

    /* FL */
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, 40(%r10)
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    addsd L_B1(%rbp), %xmm0
    movsd %xmm0, 48(%r10)
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    mulsd L_T2(%rbp), %xmm0
    movsd %xmm0, 56(%r10)
    movsd L_T0(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    mulsd L_T3(%rbp), %xmm0
    movsd %xmm0, 64(%r10)
    movsd L_W3(%rbp), %xmm0
    addsd L_B1(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd %xmm0, 72(%r10)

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
    movsd %xmm0, L_SL(%rbp)

    movsd L_T1(%rbp), %xmm0
    addsd L_W1(%rbp), %xmm0
    movsd L_C2(%rbp), %xmm1
    addsd L_W2(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, L_SR(%rbp)

    /* shock flags: shock[f] = cell f-1 flag ; shock[f+1] = cell f flag */
    mov  L_SHOCK(%rbp), %rbx
    mov  %r12, %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    mov  (%rbx,%rcx), %r13
    lea  1(%r12), %rax
    mov  %rax, %rcx
    shl  $3, %rcx
    mov  (%rbx,%rcx), %rax
    or   %rax, %r13

    mov  L_HYBRID(%rbp), %rax
    test %rax, %rax
    jz   .Lriemann_normal
    test %r13, %r13
    jz   .Lriemann_normal

    /* HYBRID shock branch: HLL */
    movsd L_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja   .Lhll_useleft
    movsd L_SR(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jb   .Lhll_useright
    mov  $0, %r11
.Lhll_loop:
    cmp  $5, %r11
    jge  .Lhll_loopdone
    mov  %r11, %rax
    shl  $3, %rax
    movsd 40(%r10,%rax), %xmm0     /* FL[i] */
    mulsd L_SR(%rbp), %xmm0
    movsd 120(%r10,%rax), %xmm1      /* FR[i] */
    mulsd L_SL(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd 80(%r10,%rax), %xmm1          /* UR[i] */
    subsd 0(%r10,%rax), %xmm1             /* UR-UL */
    mulsd L_SR(%rbp), %xmm1
    mulsd L_SL(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd L_SR(%rbp), %xmm1
    subsd L_SL(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lhll_loop
.Lhll_loopdone:
    mov  %r10, %rsp
    jmp  .Lface_viscosity

.Lhll_useleft:
    mov  $0, %r11
.Lhll_copyloop1:
    cmp  $5, %r11
    jge  .Lhll_done1
    mov  %r11, %rax
    shl  $3, %rax
    movsd 40(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lhll_copyloop1
.Lhll_done1:
    mov  %r10, %rsp
    jmp  .Lface_viscosity

.Lhll_useright:
    mov  $0, %r11
.Lhll_copyloop2:
    cmp  $5, %r11
    jge  .Lhll_done2
    mov  %r11, %rax
    shl  $3, %rax
    movsd 120(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lhll_copyloop2
.Lhll_done2:
    mov  %r10, %rsp
    jmp  .Lface_viscosity

.Lriemann_normal:
    movsd L_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb   .Lnorm_needqs
    /* SL >= 0 : use left flux directly */
    mov  $0, %r11
.Lnorm_copyleft:
    cmp  $5, %r11
    jge  .Lnorm_copyleft_done
    mov  %r11, %rax
    shl  $3, %rax
    movsd 40(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lnorm_copyleft
.Lnorm_copyleft_done:
    mov  %r10, %rsp
    jmp  .Lface_viscosity

.Lnorm_needqs:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd L_SR(%rbp), %xmm0
    subsd L_C2(%rbp), %xmm0          /* SR-uR */
    movsd %xmm0, L_W3(%rbp)            /* SR-uR */
    mulsd L_C1(%rbp), %xmm0            /* rhoR*(SR-uR) */
    mulsd L_C2(%rbp), %xmm0             /* rhoR*uR*(SR-uR) = termA */
    movsd %xmm0, L_WSUM(%rbp)

    movsd L_SL(%rbp), %xmm0
    subsd L_T1(%rbp), %xmm0            /* SL-uL */
    movsd %xmm0, L_C3(%rbp)              /* reuse: SL-uL  (vL no longer needed? we still need vL later!) */
    /* NOTE: vL (L_T2) and vR (L_C3) are needed later for star state; do NOT clobber L_C3 (vR).
       Use different temp slots instead. */
    jmp  .Lnorm_fix

.Lnorm_fix:
    /* redo properly without clobbering vR (L_C3) */
    movsd L_SL(%rbp), %xmm0
    subsd L_T1(%rbp), %xmm0            /* SL-uL */
    mulsd L_T0(%rbp), %xmm0             /* rhoL*(SL-uL) */
    movsd %xmm0, L_PR1(%rbp)              /* termC = rhoL*(SL-uL)  -- WARNING clobbers pR! */
    /* pR already consumed above into termA? No: termA used rhoR,uR,SR only. pR still needed for qs numerator.
       So save pR first before overwriting L_PR1. */
    jmp  .Lnorm_fix2

.Lnorm_fix2:
    /* Start again cleanly using fresh temp slots that are safe to clobber:
       L_B1=pL (needed later for ps, keep)
       L_PR1=pR (needed for qs numerator, keep until used)
       Use L_T3(wL) ... no, wL needed later too for star-state v,w components? Actually wL needed only if left chosen; wR needed only if right chosen.
       We'll use the stack block beyond offset 160 (we allocated 192) for scratch. */
    mov  %r10, %rbx
    /* scratch at offset 160,168,176,184 */
    movsd L_SR(%rbp), %xmm0
    subsd L_C2(%rbp), %xmm0             /* SR-uR */
    movsd %xmm0, 160(%rbx)                /* scratch0 = SR-uR */
    movsd L_SL(%rbp), %xmm1
    subsd L_T1(%rbp), %xmm1               /* SL-uL */
    movsd %xmm1, 168(%rbx)                  /* scratch1 = SL-uL */

    movsd L_C1(%rbp), %xmm0
    mulsd 160(%rbx), %xmm0                  /* rhoR*(SR-uR) */
    mulsd L_C2(%rbp), %xmm0                   /* *uR -> termA */
    movsd %xmm0, 176(%rbx)                      /* scratch2 = termA */

    movsd L_T0(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0                        /* rhoL*(SL-uL) */
    mulsd L_T1(%rbp), %xmm0                         /* *uL -> termB */
    movsd %xmm0, 184(%rbx)                            /* scratch3 = termB */

    movsd 176(%rbx), %xmm0                              /* termA */
    subsd 184(%rbx), %xmm0                                /* termA-termB */
    addsd L_B1(%rbp), %xmm0                                 /* +pL */
    subsd L_PR1(%rbp), %xmm0                                  /* -pR */
    movsd %xmm0, L_QS(%rbp)                                     /* numerator (temp store) */

    movsd L_C1(%rbp), %xmm0
    mulsd 160(%rbx), %xmm0                /* rhoR*(SR-uR) */
    movsd L_T0(%rbp), %xmm1
    mulsd 168(%rbx), %xmm1                  /* rhoL*(SL-uL) */
    subsd %xmm1, %xmm0                       /* denom */
    movsd L_QS(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, L_QS(%rbp)                    /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    movsd L_QS(%rbp), %xmm0
    subsd L_T1(%rbp), %xmm0
    movsd L_T0(%rbp), %xmm1
    mulsd 168(%rbx), %xmm1
    mulsd %xmm1, %xmm0
    addsd L_B1(%rbp), %xmm0
    movsd %xmm0, L_PS(%rbp)                     /* ps */

    movsd L_QS(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb   .Lnorm_qsneg

    /* qs >= 0: use left star with S=SL */
    movsd L_SL(%rbp), %xmm0
    subsd L_T1(%rbp), %xmm0                /* S-u */
    movsd L_QS(%rbp), %xmm1
    movsd L_SL(%rbp), %xmm2
    subsd %xmm1, %xmm2                       /* S-qs */
    movsd %xmm2, 160(%rbx)                     /* scratch0 = S-qs */
    divsd %xmm2, %xmm0
    movsd %xmm0, 168(%rbx)                      /* scratch1 = r */

    /* star = (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs)) */
    movsd L_T0(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0
    movsd %xmm0, 176(%rbx)                       /* rho* */

    movsd 176(%rbx), %xmm0
    mulsd L_QS(%rbp), %xmm0
    movsd %xmm0, 184(%rbx)                        /* rho*u* = rho*r*qs */

    movsd L_T0(%rbp), %xmm0
    mulsd L_T2(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0
    movsd %xmm0, L_C1(%rbp)                         /* reuse rhoR slot: rho*v* (rhoR no longer needed on this path) */

    movsd L_T0(%rbp), %xmm0
    mulsd L_T3(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0
    movsd %xmm0, L_TAU(%rbp)                          /* reuse wR slot: rho*w* */

    movsd L_PS(%rbp), %xmm0
    mulsd L_QS(%rbp), %xmm0
    movsd L_B1(%rbp), %xmm1
    mulsd L_T1(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd 160(%rbx), %xmm0
    movsd L_W3(%rbp), %xmm1
    mulsd 168(%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, L_C2(%rbp)                              /* reuse uR slot: E* */

    /* flux = FL + S*(star - UL) , S = SL */
    mov  $0, %r11
.Lnorm_leftstar_loop:
    cmp  $5, %r11
    jge  .Lnorm_leftstar_done
    mov  %r11, %rax
    cmp  $0, %rax
    je   .Lls_rho
    cmp  $1, %rax
    je   .Lls_mx
    cmp  $2, %rax
    je   .Lls_my
    cmp  $3, %rax
    je   .Lls_mz
    movsd L_C2(%rbp), %xmm0                 /* E* */
    jmp  .Lls_have
.Lls_rho:
    movsd 176(%rbx), %xmm0
    jmp  .Lls_have
.Lls_mx:
    movsd 184(%rbx), %xmm0
    jmp  .Lls_have
.Lls_my:
    movsd L_C1(%rbp), %xmm0
    jmp  .Lls_have
.Lls_mz:
    movsd L_TAU(%rbp), %xmm0
.Lls_have:
    mov  %r11, %rax
    shl  $3, %rax
    subsd 0(%r10,%rax), %xmm0               /* star - UL */
    mulsd L_SL(%rbp), %xmm0
    addsd 40(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lnorm_leftstar_loop
.Lnorm_leftstar_done:
    mov  %r10, %rsp
    jmp  .Lface_viscosity

.Lnorm_qsneg:
    movsd L_SR(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb   .Lnorm_useright_flux

    /* right star with S=SR */
    movsd L_SR(%rbp), %xmm0
    subsd L_C2(%rbp), %xmm0                 /* S-u = SR-uR */
    movsd L_QS(%rbp), %xmm1
    movsd L_SR(%rbp), %xmm2
    subsd %xmm1, %xmm2                        /* S-qs */
    movsd %xmm2, 160(%rbx)                      /* scratch0 = S-qs */
    divsd %xmm2, %xmm0
    movsd %xmm0, 168(%rbx)                       /* scratch1 = r */

    movsd L_C1(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0
    movsd %xmm0, 176(%rbx)                         /* rho* */

    movsd 176(%rbx), %xmm0
    mulsd L_QS(%rbp), %xmm0
    movsd %xmm0, 184(%rbx)                          /* rho*u* */

    movsd L_C1(%rbp), %xmm0
    mulsd L_C3(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0
    movsd %xmm0, L_T0(%rbp)                           /* reuse rhoL slot: rho*v* */

    movsd L_C1(%rbp), %xmm0
    mulsd L_TAU(%rbp), %xmm0
    mulsd 168(%rbx), %xmm0
    movsd %xmm0, L_T1(%rbp)                            /* reuse uL slot: rho*w* */

    movsd L_PS(%rbp), %xmm0
    mulsd L_QS(%rbp), %xmm0
    movsd L_PR1(%rbp), %xmm1
    mulsd L_C2(%rbp), %xmm1
    subsd %xmm1, %xmm0
    divsd 160(%rbx), %xmm0
    movsd L_WSUM(%rbp), %xmm1
    mulsd 168(%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, L_T2(%rbp)                              /* reuse vL slot: E* */

    mov  $0, %r11
.Lnorm_rightstar_loop:
    cmp  $5, %r11
    jge  .Lnorm_rightstar_done
    mov  %r11, %rax
    cmp  $0, %rax
    je   .Lrs_rho
    cmp  $1, %rax
    je   .Lrs_mx
    cmp  $2, %rax
    je   .Lrs_my
    cmp  $3, %rax
    je   .Lrs_mz
    movsd L_T2(%rbp), %xmm0
    jmp  .Lrs_have
.Lrs_rho:
    movsd 176(%rbx), %xmm0
    jmp  .Lrs_have
.Lrs_mx:
    movsd 184(%rbx), %xmm0
    jmp  .Lrs_have
.Lrs_my:
    movsd L_T0(%rbp), %xmm0
    jmp  .Lrs_have
.Lrs_mz:
    movsd L_T1(%rbp), %xmm0
.Lrs_have:
    mov  %r11, %rax
    shl  $3, %rax
    subsd 80(%r10,%rax), %xmm0               /* star - UR */
    mulsd L_SR(%rbp), %xmm0
    addsd 120(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lnorm_rightstar_loop
.Lnorm_rightstar_done:
    mov  %r10, %rsp
    jmp  .Lface_viscosity

.Lnorm_useright_flux:
    mov  $0, %r11
.Lnorm_copyright:
    cmp  $5, %r11
    jge  .Lnorm_copyright_done
    mov  %r11, %rax
    shl  $3, %rax
    movsd 120(%r10,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc  %r11
    jmp  .Lnorm_copyright
.Lnorm_copyright_done:
    mov  %r10, %rsp

.Lface_viscosity:
    /* nu = cvisc * max(uA-uB, 0), A=cell f-1, B=cell f, using q (not reconstructed) */
    mov  L_Q(%rbp), %rbx
    mov  %r12, %rax                 /* f */
    add  $3, %rax                   /* cell f-1 -> idx (f-1+4)=f+3 */
    imul $QS, %rax, %rax
    lea  (%rbx,%rax), %r8            /* cellA pointer */

    mov  %r12, %rax
    add  $4, %rax                    /* cell f -> idx f+4 */
    imul $QS, %rax, %rax
    lea  (%rbx,%rax), %r9             /* cellB pointer */

    movsd 8(%r8), %xmm0       /* uA */
    movsd 8(%r9), %xmm1        /* uB */
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd L_CVISC(%rbp), %xmm0
    movsd %xmm0, L_C1(%rbp)      /* nu */

    /* conserved A: (rhoA, rhoA*uA, rhoA*vA, rhoA*wA, rhoA*(uA^2+vA^2+wA^2)/2 + eintA) */
    movsd 0(%r8), %xmm0        /* rhoA */
    movsd %xmm0, L_C2(%rbp)
    movsd 8(%r8), %xmm0
    movsd 16(%r8), %xmm1
    movsd 24(%r8), %xmm2
    movsd %xmm0, L_T0(%rbp)       /* uA */
    movsd %xmm1, L_T1(%rbp)        /* vA */
    movsd %xmm2, L_T2(%rbp)         /* wA */

    movsd 0(%r9), %xmm0        /* rhoB */
    movsd %xmm0, L_C3(%rbp)
    movsd 8(%r9), %xmm0
    movsd 16(%r9), %xmm1
    movsd 24(%r9), %xmm2
    movsd %xmm0, L_T3(%rbp)       /* uB */
    movsd %xmm1, L_PR1(%rbp)       /* vB */
    movsd %xmm2, L_PR2(%rbp)        /* wB */

    /* mass flux += nu*(rhoA-rhoB) */
    movsd L_C2(%rbp), %xmm0
    subsd L_C3(%rbp), %xmm0
    mulsd L_C1(%rbp), %xmm0
    addsd 0(%r14), %xmm0
    movsd %xmm0, 0(%r14)

    /* xmom += nu*(rhoA*uA - rhoB*uB) */
    movsd L_C2(%rbp), %xmm0
    mulsd L_T0(%rbp), %xmm0
    movsd L_C3(%rbp), %xmm1
    mulsd L_T3(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd L_C1(%rbp), %xmm0
    addsd 8(%r14), %xmm0
    movsd %xmm0, 8(%r14)

    /* ymom += nu*(rhoA*vA - rhoB*vB) */
    movsd L_C2(%rbp), %xmm0
    mulsd L_T1(%rbp), %xmm0
    movsd L_C3(%rbp), %xmm1
    mulsd L_PR1(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd L_C1(%rbp), %xmm0
    addsd 16(%r14), %xmm0
    movsd %xmm0, 16(%r14)

    /* zmom += nu*(rhoA*wA - rhoB*wB) */
    movsd L_C2(%rbp), %xmm0
    mulsd L_T2(%rbp), %xmm0
    movsd L_C3(%rbp), %xmm1
    mulsd L_PR2(%rbp), %xmm1
    subsd %xmm1, %xmm0
    mulsd L_C1(%rbp), %xmm0
    addsd 24(%r14), %xmm0
    movsd %xmm0, 24(%r14)

    /* energy A: rhoA*(uA^2+vA^2+wA^2)/2 + eintA */
    movsd L_T0(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd L_T1(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd L_T2(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    mulsd L_C2(%rbp), %xmm0
    movsd 48(%r8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, L_WSUM(%rbp)       /* EA */

    movsd L_T3(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd L_PR1(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd L_PR2(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    mulsd L_C3(%rbp), %xmm0
    movsd 48(%r9), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, L_W1(%rbp)          /* EB */

    movsd L_WSUM(%rbp), %xmm0
    subsd L_W1(%rbp), %xmm0
    mulsd L_C1(%rbp), %xmm0
    addsd 32(%r14), %xmm0
    movsd %xmm0, 32(%r14)

    inc  %r12
    jmp  .Lface_loop
.Lface_done:

    mov  L_CELLCNT(%rbp), %rax
    mov  %rax, %rax
    /* restore stack: we used a dynamic sub earlier for CHI/LBUF/RBUF region which is
       released by leave via rbp-based frame; nothing else to free explicitly. */

    mov  %rbp, %rsp
    sub  $L_FRAMESZ, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    mov  %rbp, %rsp
    pop  %rbp
    ret
.size spark_faceflux, .-spark_faceflux

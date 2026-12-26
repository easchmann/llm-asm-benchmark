/* call-id: 585556 */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/*
 * Frame layout (relative to %rbp, which is set after prologue and fixed):
 *  All saved args and pointers are stored below %rbp (negative offsets).
 *  Scratch arrays (flat, left, right) are allocated on the stack once,
 *  with their base pointers also stored below %rbp.
 *  A fixed-size scratch area for per-iteration temporaries is allocated
 *  below everything else, at a constant offset from %rbp, so no nested
 *  stack-pointer arithmetic is needed inside loops.
 */

.set ARG_N,         -8
.set ARG_Q,         -16
.set ARG_SHOCK,     -24
.set ARG_HYBRID,    -32
.set ARG_TINY,      -40
.set ARG_SMALLDENS, -48
.set ARG_SMALLPRES, -56
.set ARG_CVISC,     -64
.set ARG_FLUX,      -72
.set PTR_FLAT,      -80
.set PTR_LEFT,      -88
.set PTR_RIGHT,     -96

/* Scratch area for step 2 (face states): 112 bytes, placed at SCRATCH2 */
.set SCRATCH2,      -224   /* 112 bytes: -224 .. -113 */

/* Scratch area for step 3/4 (riemann + viscosity): big area */
.set SCRATCH3,      -1024  /* 400 bytes used: -1024 .. -625 */

.set FRAME_FIXED,   1024

spark_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp
    sub     $FRAME_FIXED, %rsp

    mov     %rdi, ARG_N(%rbp)
    mov     %rsi, ARG_Q(%rbp)
    mov     %rdx, ARG_SHOCK(%rbp)
    mov     %rcx, ARG_HYBRID(%rbp)
    movsd   %xmm0, ARG_TINY(%rbp)
    movsd   %xmm1, ARG_SMALLDENS(%rbp)
    movsd   %xmm2, ARG_SMALLPRES(%rbp)
    movsd   %xmm3, ARG_CVISC(%rbp)
    mov     %r8, ARG_FLUX(%rbp)

    mov     ARG_N(%rbp), %rax
    add     $2, %rax
    mov     %rax, %r12              /* r12 = n+2, number of flat/left/right entries */

    mov     %r12, %rax
    imul    $8, %rax, %r13          /* flat size in bytes */
    mov     %r12, %rax
    imul    $56, %rax, %r14         /* left/right size each, in bytes */

    /* total extra stack = r13 + r14 + r14, round up and allocate below current rsp */
    mov     %rsp, %rax
    sub     %r13, %rax
    sub     %r14, %rax
    sub     %r14, %rax
    and     $-32, %rax
    mov     %rax, %rsp

    mov     %rsp, %rbx
    mov     %rbx, PTR_FLAT(%rbp)
    add     %r13, %rbx
    mov     %rbx, PTR_LEFT(%rbp)
    add     %r14, %rbx
    mov     %rbx, PTR_RIGHT(%rbp)

    mov     ARG_Q(%rbp), %r15        /* r15 = q pointer, kept for whole function */

    /* ============ Step 1: flattening coefficient ============ */
    mov     $-1, %r9
.flat_loop:
    cmp     ARG_N(%rbp), %r9
    jg      .flat_done

    movsd   .LC_one(%rip), %xmm8
    mov     $-1, %r10
.flat_jloop:
    cmp     $1, %r10
    jg      .flat_jdone
    mov     %r9, %r11
    add     %r10, %r11

    lea     4(%r11), %rax
    imul    $56, %rax, %rax
    add     %r15, %rax               /* rax = &q[j][0] */

    movsd   56+32(%rax), %xmm0
    movsd   -56+32(%rax), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2
    andpd   .LC_absmask(%rip), %xmm2       /* d1 */

    movsd   112+32(%rax), %xmm3
    movsd   -112+32(%rax), %xmm4
    subsd   %xmm4, %xmm3
    andpd   .LC_absmask(%rip), %xmm3       /* d2 */

    movsd   .LC_tinyconst(%rip), %xmm5
    maxsd   %xmm5, %xmm3
    movapd  %xmm2, %xmm6
    divsd   %xmm3, %xmm6                   /* beta */

    movsd   32(%rax), %xmm7
    movsd   40(%rax), %xmm9
    mulsd   %xmm9, %xmm7
    movapd  %xmm2, %xmm10
    divsd   %xmm7, %xmm10                  /* z */

    movsd   .LC_085(%rip), %xmm11
    subsd   %xmm6, %xmm11
    movsd   .LC_inv010(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    xorpd   %xmm13, %xmm13
    maxsd   %xmm13, %xmm11
    movsd   .LC_one(%rip), %xmm14
    minsd   %xmm14, %xmm11                 /* g */

    movsd   56+8(%rax), %xmm0
    movsd   -56+8(%rax), %xmm1
    comisd  %xmm1, %xmm0
    jae     .flat_else
    movsd   .LC_075(%rip), %xmm2
    subsd   %xmm10, %xmm2
    movsd   .LC_inv050(%rip), %xmm3
    mulsd   %xmm3, %xmm2
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm2
    movsd   .LC_one(%rip), %xmm5
    minsd   %xmm5, %xmm2
    maxsd   %xmm2, %xmm11
    jmp     .flat_gdone
.flat_else:
    movsd   .LC_one(%rip), %xmm11
.flat_gdone:
    minsd   %xmm11, %xmm8

    inc     %r10
    jmp     .flat_jloop
.flat_jdone:
    mov     PTR_FLAT(%rbp), %rax
    lea     1(%r9), %rcx
    movsd   %xmm8, (%rax,%rcx,8)

    inc     %r9
    jmp     .flat_loop
.flat_done:

    /* ============ Step 2: face states ============ */
    mov     $-1, %r9                /* c */
.face_cloop:
    cmp     ARG_N(%rbp), %r9
    jg      .face_cdone

    xor     %r10, %r10              /* k */
.face_kloop:
    cmp     $7, %r10
    jge     .face_kdone

    lea     4(%r9), %r11
    imul    $56, %r11, %r11
    add     %r15, %r11
    mov     %r10, %rax
    shl     $3, %rax
    add     %rax, %r11              /* &cell_c[k] */

    movsd   -112(%r11), %xmm0
    movsd   -56(%r11), %xmm1
    movsd   (%r11), %xmm2
    movsd   56(%r11), %xmm3
    movsd   112(%r11), %xmm4
    movsd   %xmm0, SCRATCH2+0(%rbp)
    movsd   %xmm1, SCRATCH2+8(%rbp)
    movsd   %xmm2, SCRATCH2+16(%rbp)
    movsd   %xmm3, SCRATCH2+24(%rbp)
    movsd   %xmm4, SCRATCH2+32(%rbp)

    /* b1 */
    movsd   SCRATCH2+0(%rbp), %xmm5
    movsd   SCRATCH2+8(%rbp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   SCRATCH2+16(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   SCRATCH2+0(%rbp), %xmm7
    movsd   .LC_four(%rip), %xmm8
    movsd   SCRATCH2+8(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    subsd   %xmm9, %xmm7
    movsd   .LC_three(%rip), %xmm8
    movsd   SCRATCH2+16(%rbp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .LC_quarter(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, SCRATCH2+40(%rbp)

    /* b2 */
    movsd   SCRATCH2+8(%rbp), %xmm5
    movsd   SCRATCH2+16(%rbp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   SCRATCH2+24(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   SCRATCH2+8(%rbp), %xmm7
    subsd   SCRATCH2+24(%rbp), %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .LC_quarter(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, SCRATCH2+48(%rbp)

    /* b3 */
    movsd   SCRATCH2+16(%rbp), %xmm5
    movsd   SCRATCH2+24(%rbp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   SCRATCH2+32(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .LC_three(%rip), %xmm7
    movsd   SCRATCH2+16(%rbp), %xmm8
    mulsd   %xmm7, %xmm8
    movsd   .LC_four(%rip), %xmm7
    movsd   SCRATCH2+24(%rbp), %xmm9
    mulsd   %xmm7, %xmm9
    subsd   %xmm9, %xmm8
    addsd   SCRATCH2+32(%rbp), %xmm8
    mulsd   %xmm8, %xmm8
    movsd   .LC_quarter(%rip), %xmm7
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm5
    movsd   %xmm5, SCRATCH2+56(%rbp)

    /* tau */
    movsd   SCRATCH2+40(%rbp), %xmm13
    subsd   SCRATCH2+56(%rbp), %xmm13
    andpd   .LC_absmask(%rip), %xmm13
    movsd   %xmm13, SCRATCH2+64(%rbp)

    /* c1,c2,c3 */
    movsd   .LC_1e_36(%rip), %xmm0
    movsd   SCRATCH2+40(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   SCRATCH2+64(%rbp), %xmm2
    divsd   %xmm1, %xmm2
    movsd   .LC_one(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, SCRATCH2+72(%rbp)

    movsd   SCRATCH2+48(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   SCRATCH2+64(%rbp), %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, SCRATCH2+80(%rbp)

    movsd   SCRATCH2+56(%rbp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   SCRATCH2+64(%rbp), %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, SCRATCH2+88(%rbp)

    /* ---- right: d=(0.1,0.6,0.3) ---- */
    movsd   .LC_d1r(%rip), %xmm3
    mulsd   SCRATCH2+72(%rbp), %xmm3          /* a1 */
    movsd   .LC_d2r(%rip), %xmm4
    mulsd   SCRATCH2+80(%rbp), %xmm4          /* a2 */
    movsd   .LC_d3r(%rip), %xmm5
    mulsd   SCRATCH2+88(%rbp), %xmm5          /* a3 */
    movapd  %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6             /* sum */
    movapd  %xmm3, %xmm7
    divsd   %xmm6, %xmm7             /* w1 */
    movapd  %xmm4, %xmm8
    divsd   %xmm6, %xmm8             /* w2 */
    movapd  %xmm5, %xmm9
    divsd   %xmm6, %xmm9             /* w3 */

    /* A = 2*s0 - 7*s1 + 11*s2 */
    movsd   .LC_two(%rip), %xmm0
    mulsd   SCRATCH2+0(%rbp), %xmm0
    movsd   .LC_seven(%rip), %xmm1
    mulsd   SCRATCH2+8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC_eleven(%rip), %xmm1
    mulsd   SCRATCH2+16(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_sixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0             /* w1 * A/6 */

    /* B = -s1 + 5*s2 + 2*s3 */
    movsd   SCRATCH2+8(%rbp), %xmm2
    xorpd   .LC_signmask(%rip), %xmm2  /* -s1 */
    movsd   .LC_five(%rip), %xmm1
    mulsd   SCRATCH2+16(%rbp), %xmm1
    addsd   %xmm1, %xmm2
    movsd   .LC_two(%rip), %xmm1
    mulsd   SCRATCH2+24(%rbp), %xmm1
    addsd   %xmm1, %xmm2
    movsd   .LC_sixth(%rip), %xmm1
    mulsd   %xmm1, %xmm2
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm0

    /* C = 2*s2 + 5*s3 - s4 */
    movsd   .LC_two(%rip), %xmm1
    mulsd   SCRATCH2+16(%rbp), %xmm1
    movsd   .LC_five(%rip), %xmm2
    mulsd   SCRATCH2+24(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    subsd   SCRATCH2+32(%rbp), %xmm1
    movsd   .LC_sixth(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0             /* r raw */
    movsd   %xmm0, SCRATCH2+96(%rbp)          /* r */

    /* ---- left: d=(0.3,0.6,0.1) ---- */
    movsd   .LC_d1l(%rip), %xmm3
    mulsd   SCRATCH2+72(%rbp), %xmm3
    movsd   .LC_d2l(%rip), %xmm4
    mulsd   SCRATCH2+80(%rbp), %xmm4
    movsd   .LC_d3l(%rip), %xmm5
    mulsd   SCRATCH2+88(%rbp), %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movapd  %xmm3, %xmm7
    divsd   %xmm6, %xmm7             /* w1 */
    movapd  %xmm4, %xmm8
    divsd   %xmm6, %xmm8             /* w2 */
    movapd  %xmm5, %xmm9
    divsd   %xmm6, %xmm9             /* w3 */

    /* A = -s0 + 5*s1 + 2*s2 */
    movsd   SCRATCH2+0(%rbp), %xmm0
    xorpd   .LC_signmask(%rip), %xmm0
    movsd   .LC_five(%rip), %xmm1
    mulsd   SCRATCH2+8(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_two(%rip), %xmm1
    mulsd   SCRATCH2+16(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_sixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0

    /* B = 2*s1 + 5*s2 - s3 */
    movsd   .LC_two(%rip), %xmm1
    mulsd   SCRATCH2+8(%rbp), %xmm1
    movsd   .LC_five(%rip), %xmm2
    mulsd   SCRATCH2+16(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    subsd   SCRATCH2+24(%rbp), %xmm1
    movsd   .LC_sixth(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0

    /* C = 11*s2 - 7*s3 + 2*s4 */
    movsd   .LC_eleven(%rip), %xmm1
    mulsd   SCRATCH2+16(%rbp), %xmm1
    movsd   .LC_seven(%rip), %xmm2
    mulsd   SCRATCH2+24(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LC_two(%rip), %xmm2
    mulsd   SCRATCH2+32(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   .LC_sixth(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0             /* l raw */
    movsd   %xmm0, SCRATCH2+104(%rbp)         /* l */

    /* apply flattening: r <- flat*r + (1-flat)*s2 ; l similarly */
    mov     PTR_FLAT(%rbp), %rax
    lea     1(%r9), %rcx
    movsd   (%rax,%rcx,8), %xmm10    /* flat[c] */
    movsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm12
    subsd   %xmm10, %xmm12           /* 1-flat */

    movsd   SCRATCH2+96(%rbp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   SCRATCH2+16(%rbp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0             /* r */

    movsd   SCRATCH2+104(%rbp), %xmm2
    mulsd   %xmm10, %xmm2
    movsd   SCRATCH2+16(%rbp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm2             /* l */

    /* if (r-s2)*(s2-l) <= 0: r<-s2, l<-s2 */
    movsd   %xmm0, %xmm3
    subsd   SCRATCH2+16(%rbp), %xmm3          /* r - s2 */
    movsd   SCRATCH2+16(%rbp), %xmm4
    subsd   %xmm2, %xmm4             /* s2 - l */
    mulsd   %xmm4, %xmm3
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm3
    ja      .face_mono_ok
    movsd   SCRATCH2+16(%rbp), %xmm0
    movsd   SCRATCH2+16(%rbp), %xmm2
.face_mono_ok:

    /* store right[c][k]=xmm0, left[c][k]=xmm2 (clamp rho,p after all k done) */
    mov     PTR_RIGHT(%rbp), %rax
    lea     1(%r9), %rcx
    imul    $7, %rcx, %rcx
    add     %r10, %rcx
    movsd   %xmm0, (%rax,%rcx,8)

    mov     PTR_LEFT(%rbp), %rax
    movsd   %xmm2, (%rax,%rcx,8)

    inc     %r10
    jmp     .face_kloop
.face_kdone:
    /* clamp rho (k=0) and p (k=4) in left/right for this c */
    lea     1(%r9), %rcx
    imul    $7, %rcx, %rcx

    mov     PTR_RIGHT(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm0
    movsd   ARG_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    movsd   32(%rax,%rcx,8), %xmm0
    movsd   ARG_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax,%rcx,8)

    mov     PTR_LEFT(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm0
    movsd   ARG_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    movsd   32(%rax,%rcx,8), %xmm0
    movsd   ARG_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax,%rcx,8)

    inc     %r9
    jmp     .face_cloop
.face_cdone:

    /*
     * ============ Step 3 & 4: Riemann flux + viscosity, for f=0..n ============
     * Scratch3 layout (offsets from SCRATCH3, all within the fixed 400-byte area):
     *   0  rhoL   8  uL    16 vL    24 wL    32 pL    40 gammaL  48 reL
     *   56 rhoR   64 uR    72 vR    80 wR    88 pR    96 gammaR 104 reR
     *   112 cL  120 cR  128 SL  136 SR
     *   144 EL  152 ER
     *   160 UL0 168 UL1 176 UL2 184 UL3 192 UL4
     *   200 UR0 208 UR1 216 UR2 224 UR3 232 UR4
     *   240 FL0 248 FL1 256 FL2 264 FL3 272 FL4
     *   280 FR0 288 FR1 296 FR2 304 FR3 312 FR4
     *   320 result F0..F4 (320..360)
     *   360 misc temp area (qs,ps,S,d,Us..) up to ~400? extend to 480 to be safe.
     * We'll widen SCRATCH3 region usage; FRAME_FIXED is already 1024 so plenty of room.
     *   360 tmpA  368 tmpB  376 numerator 384 denom  392 qs
     *   400 ps    408 S     416 d
     *   424 Us0   432 Us1   440 Us2   448 Us3   456 Us4
     *   464 FK0   472 FK1   480 FK2   488 FK3   496 FK4
     *   504 UK0   512 UK1   520 UK2   528 UK3   536 UK4
     *   544 nu    552 CA0   560 CA1   568 CA2   576 CA3   584 CA4
     *   592 CB0   600 CB1   608 CB2   616 CB3   624 CB4
     */
    xor     %r9, %r9                 /* f */
.flux_floop:
    cmp     ARG_N(%rbp), %r9
    jg      .flux_fdone

    /* L = right[f-1] -> index f ; R = left[f] -> index f+1 */
    mov     PTR_RIGHT(%rbp), %r13
    mov     %r9, %rcx
    imul    $7, %rcx, %rcx
    lea     (%r13,%rcx,8), %r13      /* r13 = &L[0] */

    mov     PTR_LEFT(%rbp), %r14
    lea     1(%r9), %rcx
    imul    $7, %rcx, %rcx
    lea     (%r14,%rcx,8), %r14      /* r14 = &R[0] */

    movsd   0(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+0(%rbp)
    movsd   8(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+8(%rbp)
    movsd   16(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+16(%rbp)
    movsd   24(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+24(%rbp)
    movsd   32(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+32(%rbp)
    movsd   40(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+40(%rbp)
    movsd   48(%r13), %xmm0
    movsd   %xmm0, SCRATCH3+48(%rbp)

    movsd   0(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+56(%rbp)
    movsd   8(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+64(%rbp)
    movsd   16(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+72(%rbp)
    movsd   24(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+80(%rbp)
    movsd   32(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+88(%rbp)
    movsd   40(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+96(%rbp)
    movsd   48(%r14), %xmm0
    movsd   %xmm0, SCRATCH3+104(%rbp)

    /* tiny check */
    movsd   ARG_TINY(%rbp), %xmm12
    xorpd   %xmm13, %xmm13
    xor     %r15, %r15

    movsd   SCRATCH3+0(%rbp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     1f
    comisd  %xmm12, %xmm0
    jae     1f
    mov     $1, %r15
1:
    movsd   SCRATCH3+56(%rbp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     2f
    comisd  %xmm12, %xmm0
    jae     2f
    mov     $1, %r15
2:
    movsd   SCRATCH3+32(%rbp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     3f
    comisd  %xmm12, %xmm0
    jae     3f
    mov     $1, %r15
3:
    movsd   SCRATCH3+88(%rbp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     4f
    comisd  %xmm12, %xmm0
    jae     4f
    mov     $1, %r15
4:
    cmp     $1, %r15
    je      .flux_zero

    /* cL, cR */
    movsd   SCRATCH3+40(%rbp), %xmm0
    mulsd   SCRATCH3+32(%rbp), %xmm0
    movsd   SCRATCH3+0(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, SCRATCH3+112(%rbp)

    movsd   SCRATCH3+96(%rbp), %xmm0
    mulsd   SCRATCH3+88(%rbp), %xmm0
    movsd   SCRATCH3+56(%rbp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, SCRATCH3+120(%rbp)

    /* SL, SR */
    movsd   SCRATCH3+8(%rbp), %xmm0
    subsd   SCRATCH3+112(%rbp), %xmm0
    movsd   SCRATCH3+64(%rbp), %xmm1
    subsd   SCRATCH3+120(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, SCRATCH3+128(%rbp)

    movsd   SCRATCH3+8(%rbp), %xmm0
    addsd   SCRATCH3+112(%rbp), %xmm0
    movsd   SCRATCH3+64(%rbp), %xmm1
    addsd   SCRATCH3+120(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, SCRATCH3+136(%rbp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + reL */
    movsd   SCRATCH3+8(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   SCRATCH3+16(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   SCRATCH3+24(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_half(%rip), %xmm1
    mulsd   SCRATCH3+0(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   SCRATCH3+48(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+144(%rbp)

    /* ER */
    movsd   SCRATCH3+64(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   SCRATCH3+72(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   SCRATCH3+80(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_half(%rip), %xmm1
    mulsd   SCRATCH3+56(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   SCRATCH3+104(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+152(%rbp)

    /* U_L */
    movsd   SCRATCH3+0(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+160(%rbp)
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+168(%rbp)
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+16(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+176(%rbp)
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+24(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+184(%rbp)
    movsd   SCRATCH3+144(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+192(%rbp)

    /* U_R */
    movsd   SCRATCH3+56(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+200(%rbp)
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+208(%rbp)
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+72(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+216(%rbp)
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+80(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+224(%rbp)
    movsd   SCRATCH3+152(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+232(%rbp)

    /* F_L */
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+240(%rbp)
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    addsd   SCRATCH3+32(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+248(%rbp)
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    mulsd   SCRATCH3+16(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+256(%rbp)
    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    mulsd   SCRATCH3+24(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+264(%rbp)
    movsd   SCRATCH3+144(%rbp), %xmm0
    addsd   SCRATCH3+32(%rbp), %xmm0
    mulsd   SCRATCH3+8(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+272(%rbp)

    /* F_R */
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+280(%rbp)
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    addsd   SCRATCH3+88(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+288(%rbp)
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    mulsd   SCRATCH3+72(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+296(%rbp)
    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    mulsd   SCRATCH3+80(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+304(%rbp)
    movsd   SCRATCH3+152(%rbp), %xmm0
    addsd   SCRATCH3+88(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+312(%rbp)

    mov     ARG_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .do_hllc

    mov     ARG_SHOCK(%rbp), %rax
    mov     %r9, %rcx
    mov     (%rax,%rcx,8), %rdx
    lea     1(%r9), %rcx
    mov     (%rax,%rcx,8), %rsi
    or      %rsi, %rdx
    test    %rdx, %rdx
    jz      .do_hllc

    /* HLL */
    movsd   SCRATCH3+128(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .hll_FL
    movsd   SCRATCH3+136(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .hll_FR

    movsd   SCRATCH3+136(%rbp), %xmm14    /* SR */
    movsd   SCRATCH3+128(%rbp), %xmm15    /* SL */
    movapd  %xmm14, %xmm13
    subsd   %xmm15, %xmm13                /* SR-SL */
    mov     $0, %r8
.hll_loop:
    cmp     $5, %r8
    jge     .hll_done
    lea     SCRATCH3+240(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm0
    mulsd   %xmm14, %xmm0
    lea     SCRATCH3+280(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm1
    mulsd   %xmm15, %xmm1
    subsd   %xmm1, %xmm0
    lea     SCRATCH3+200(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm1
    lea     SCRATCH3+160(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm14, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm13, %xmm0
    lea     SCRATCH3+320(%rbp,%r8,8), %rax
    movsd   %xmm0, (%rax)
    inc     %r8
    jmp     .hll_loop
.hll_done:
    jmp     .flux_have_F

.hll_FL:
    mov     $0, %r8
.hllfl_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    lea     SCRATCH3+240(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm0
    lea     SCRATCH3+320(%rbp,%r8,8), %rax
    movsd   %xmm0, (%rax)
    inc     %r8
    jmp     .hllfl_loop

.hll_FR:
    mov     $0, %r8
.hllfr_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    lea     SCRATCH3+280(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm0
    lea     SCRATCH3+320(%rbp,%r8,8), %rax
    movsd   %xmm0, (%rax)
    inc     %r8
    jmp     .hllfr_loop

.do_hllc:
    movsd   SCRATCH3+128(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .hllc_sub

    mov     $0, %r8
.hllc_fl_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    lea     SCRATCH3+240(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm0
    lea     SCRATCH3+320(%rbp,%r8,8), %rax
    movsd   %xmm0, (%rax)
    inc     %r8
    jmp     .hllc_fl_loop

.hllc_sub:
    /* tmpA = SR-uR, tmpB = SL-uL */
    movsd   SCRATCH3+136(%rbp), %xmm0
    subsd   SCRATCH3+64(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+360(%rbp)
    movsd   SCRATCH3+128(%rbp), %xmm1
    subsd   SCRATCH3+8(%rbp), %xmm1
    movsd   %xmm1, SCRATCH3+368(%rbp)

    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+64(%rbp), %xmm0
    mulsd   SCRATCH3+360(%rbp), %xmm0
    movsd   SCRATCH3+0(%rbp), %xmm1
    mulsd   SCRATCH3+8(%rbp), %xmm1
    mulsd   SCRATCH3+368(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   SCRATCH3+32(%rbp), %xmm0
    subsd   SCRATCH3+88(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+376(%rbp)       /* numerator */

    movsd   SCRATCH3+56(%rbp), %xmm0
    mulsd   SCRATCH3+360(%rbp), %xmm0
    movsd   SCRATCH3+0(%rbp), %xmm1
    mulsd   SCRATCH3+368(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, SCRATCH3+384(%rbp)       /* denom */

    movsd   SCRATCH3+376(%rbp), %xmm0
    divsd   SCRATCH3+384(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+392(%rbp)       /* qs */

    movsd   SCRATCH3+0(%rbp), %xmm0
    mulsd   SCRATCH3+368(%rbp), %xmm0
    movsd   SCRATCH3+392(%rbp), %xmm1
    subsd   SCRATCH3+8(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   SCRATCH3+32(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+400(%rbp)       /* ps */

    xorpd   %xmm1, %xmm1
    movsd   SCRATCH3+392(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .hllc_useL

    movsd   SCRATCH3+136(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .hllc_useR

    mov     $0, %r8
.hllc_elseR_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    lea     SCRATCH3+280(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm0
    lea     SCRATCH3+320(%rbp,%r8,8), %rax
    movsd   %xmm0, (%rax)
    inc     %r8
    jmp     .hllc_elseR_loop

.hllc_useL:
    movsd   SCRATCH3+128(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+408(%rbp)
    mov     $0, %r8
    jmp     .hllc_compute
.hllc_useR:
    movsd   SCRATCH3+136(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+408(%rbp)
    mov     $1, %r8

.hllc_compute:
    movsd   SCRATCH3+408(%rbp), %xmm0
    subsd   SCRATCH3+392(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+416(%rbp)       /* d */

    cmp     $0, %r8
    je      .hllc_pick_L
    movsd   SCRATCH3+56(%rbp), %xmm1
    movsd   SCRATCH3+64(%rbp), %xmm2
    movsd   SCRATCH3+72(%rbp), %xmm3
    movsd   SCRATCH3+80(%rbp), %xmm4
    movsd   SCRATCH3+88(%rbp), %xmm5
    movsd   SCRATCH3+152(%rbp), %xmm6
    jmp     .hllc_have_side
.hllc_pick_L:
    movsd   SCRATCH3+0(%rbp), %xmm1
    movsd   SCRATCH3+8(%rbp), %xmm2
    movsd   SCRATCH3+16(%rbp), %xmm3
    movsd   SCRATCH3+24(%rbp), %xmm4
    movsd   SCRATCH3+32(%rbp), %xmm5
    movsd   SCRATCH3+144(%rbp), %xmm6
.hllc_have_side:
    /* rhoK=xmm1 uK=xmm2 vK=xmm3 wK=xmm4 pK=xmm5 EK=xmm6 */
    movsd   SCRATCH3+408(%rbp), %xmm0
    subsd   %xmm2, %xmm0                   /* S - uK */
    movsd   %xmm0, SCRATCH3+424+32(%rbp)   /* temp store S-uK at 456 slot (reuse later as needed) */

    /* Us0 */
    movapd  %xmm1, %xmm7
    mulsd   %xmm0, %xmm7
    divsd   SCRATCH3+416(%rbp), %xmm7
    movsd   %xmm7, SCRATCH3+424(%rbp)      /* Us0 */

    /* Us1 = Us0*qs */
    movsd   SCRATCH3+424(%rbp), %xmm7
    mulsd   SCRATCH3+392(%rbp), %xmm7
    movsd   %xmm7, SCRATCH3+432(%rbp)

    /* Us2 = rhoK*vK*(S-uK)/d */
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7
    mulsd   %xmm0, %xmm7
    divsd   SCRATCH3+416(%rbp), %xmm7
    movsd   %xmm7, SCRATCH3+440(%rbp)

    /* Us3 = rhoK*wK*(S-uK)/d */
    movapd  %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    mulsd   %xmm0, %xmm7
    divsd   SCRATCH3+416(%rbp), %xmm7
    movsd   %xmm7, SCRATCH3+448(%rbp)

    /* Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d */
    movapd  %xmm6, %xmm7
    mulsd   %xmm0, %xmm7
    divsd   SCRATCH3+416(%rbp), %xmm7
    movsd   SCRATCH3+400(%rbp), %xmm8
    mulsd   SCRATCH3+392(%rbp), %xmm8      /* ps*qs */
    movapd  %xmm5, %xmm9
    mulsd   %xmm2, %xmm9                   /* pK*uK */
    subsd   %xmm9, %xmm8
    divsd   SCRATCH3+416(%rbp), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, SCRATCH3+456(%rbp)      /* Us4 */

    /* FK, UK depending on side */
    cmp     $0, %r8
    je      .hllc_FKUK_L
    movsd   SCRATCH3+280(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+464(%rbp)
    movsd   SCRATCH3+288(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+472(%rbp)
    movsd   SCRATCH3+296(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+480(%rbp)
    movsd   SCRATCH3+304(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+488(%rbp)
    movsd   SCRATCH3+312(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+496(%rbp)

    movsd   SCRATCH3+200(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+504(%rbp)
    movsd   SCRATCH3+208(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+512(%rbp)
    movsd   SCRATCH3+216(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+520(%rbp)
    movsd   SCRATCH3+224(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+528(%rbp)
    movsd   SCRATCH3+232(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+536(%rbp)
    jmp     .hllc_have_FKUK
.hllc_FKUK_L:
    movsd   SCRATCH3+240(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+464(%rbp)
    movsd   SCRATCH3+248(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+472(%rbp)
    movsd   SCRATCH3+256(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+480(%rbp)
    movsd   SCRATCH3+264(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+488(%rbp)
    movsd   SCRATCH3+272(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+496(%rbp)

    movsd   SCRATCH3+160(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+504(%rbp)
    movsd   SCRATCH3+168(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+512(%rbp)
    movsd   SCRATCH3+176(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+520(%rbp)
    movsd   SCRATCH3+184(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+528(%rbp)
    movsd   SCRATCH3+192(%rbp), %xmm0
    movsd   %xmm0, SCRATCH3+536(%rbp)
.hllc_have_FKUK:

    movsd   SCRATCH3+408(%rbp), %xmm11     /* S */
    mov     $0, %rax
.hllc_assemble:
    cmp     $5, %rax
    jge     .hllc_assembled
    lea     SCRATCH3+424(%rbp,%rax,8), %rcx
    movsd   (%rcx), %xmm0                  /* Us[i] */
    lea     SCRATCH3+504(%rbp,%rax,8), %rcx
    movsd   (%rcx), %xmm1                  /* UK[i] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm11, %xmm0
    lea     SCRATCH3+464(%rbp,%rax,8), %rcx
    movsd   (%rcx), %xmm1                  /* FK[i] */
    addsd   %xmm1, %xmm0
    lea     SCRATCH3+320(%rbp,%rax,8), %rcx
    movsd   %xmm0, (%rcx)
    inc     %rax
    jmp     .hllc_assemble
.hllc_assembled:
    jmp     .flux_have_F

.flux_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, SCRATCH3+320(%rbp)
    movsd   %xmm0, SCRATCH3+328(%rbp)
    movsd   %xmm0, SCRATCH3+336(%rbp)
    movsd   %xmm0, SCRATCH3+344(%rbp)
    movsd   %xmm0, SCRATCH3+352(%rbp)

.flux_have_F:
    /* artificial viscosity */
    mov     ARG_Q(%rbp), %rax
    mov     %r9, %rcx
    add     $3, %rcx
    imul    $56, %rcx, %rcx
    add     %rax, %rcx                /* ptr to cell A = f-1 */

    lea     4(%r9), %rdx
    imul    $56, %rdx, %rdx
    add     %rax, %rdx                /* ptr to cell B = f */

    movsd   8(%rdx), %xmm0
    movsd   8(%rcx), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   .LC_signmask(%rip), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   ARG_CVISC(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, SCRATCH3+544(%rbp)       /* nu */

    /* C_A */
    movsd   0(%rcx), %xmm1
    movsd   %xmm1, SCRATCH3+552(%rbp)
    movsd   0(%rcx), %xmm1
    mulsd   8(%rcx), %xmm1
    movsd   %xmm1, SCRATCH3+560(%rbp)
    movsd   0(%rcx), %xmm1
    mulsd   16(%rcx), %xmm1
    movsd   %xmm1, SCRATCH3+568(%rbp)
    movsd   0(%rcx), %xmm1
    mulsd   24(%rcx), %xmm1
    movsd   %xmm1, SCRATCH3+576(%rbp)
    movsd   8(%rcx), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rcx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rcx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   .LC_half(%rip), %xmm2
    mulsd   0(%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   48(%rcx), %xmm1
    movsd   %xmm1, SCRATCH3+584(%rbp)

    /* C_B */
    movsd   0(%rdx), %xmm1
    movsd   %xmm1, SCRATCH3+592(%rbp)
    movsd   0(%rdx), %xmm1
    mulsd   8(%rdx), %xmm1
    movsd   %xmm1, SCRATCH3+600(%rbp)
    movsd   0(%rdx), %xmm1
    mulsd   16(%rdx), %xmm1
    movsd   %xmm1, SCRATCH3+608(%rbp)
    movsd   0(%rdx), %xmm1
    mulsd   24(%rdx), %xmm1
    movsd   %xmm1, SCRATCH3+616(%rbp)
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rdx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   .LC_half(%rip), %xmm2
    mulsd   0(%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   48(%rdx), %xmm1
    movsd   %xmm1, SCRATCH3+624(%rbp)

    mov     ARG_FLUX(%rbp), %rax
    mov     %r9, %rbx
    imul    $5, %rbx, %rbx
    lea     (%rax,%rbx,8), %rbx       /* &flux[f][0] */

    mov     $0, %r8
.visc_loop:
    cmp     $5, %r8
    jge     .visc_done
    lea     SCRATCH3+320(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm0
    lea     SCRATCH3+552(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm1
    lea     SCRATCH3+592(%rbp,%r8,8), %rax
    movsd   (%rax), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   SCRATCH3+544(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%r8,8)
    inc     %r8
    jmp     .visc_loop
.visc_done:

    inc     %r9
    jmp     .flux_floop
.flux_fdone:

    mov     %rbp, %rsp
    add     $FRAME_FIXED, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.align 16
.LC_absmask:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC_signmask:   .quad 0x8000000000000000, 0x8000000000000000
.align 8
.LC_one:        .double 1.0
.LC_tinyconst:  .double 1e-99
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_inv010:     .double 10.0
.LC_inv050:     .double 2.0
.LC_13_12:      .double 1.0833333333333333
.LC_quarter:    .double 0.25
.LC_four:       .double 4.0
.LC_three:      .double 3.0
.LC_1e_36:      .double 1e-36
.LC_d1r:        .double 0.1
.LC_d2r:        .double 0.6
.LC_d3r:        .double 0.3
.LC_d1l:        .double 0.3
.LC_d2l:        .double 0.6
.LC_d3l:        .double 0.1
.LC_two:        .double 2.0
.LC_five:       .double 5.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_sixth:      .double 0.16666666666666666
.LC_half:       .double 0.5

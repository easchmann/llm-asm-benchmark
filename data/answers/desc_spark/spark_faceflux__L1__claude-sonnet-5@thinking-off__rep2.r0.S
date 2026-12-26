/* call-id: 823243 */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/*
 * Scratch layout per (c,k) iteration, all at fixed offsets from %rsp
 * after a per-iteration sub, each 8 bytes:
 *   0: s0   8: s1  16: s2  24: s3  32: s4
 *  40: b1  48: b2  56: b3  64: tau
 *  72: c1  80: c2  88: c3
 *  96: r  104: l
 * total 112 bytes, round to 112 (already mult of 16)
 */

.set ARG_N,        -8
.set ARG_Q,        -16
.set ARG_SHOCK,    -24
.set ARG_HYBRID,   -32
.set ARG_TINY,     -40
.set ARG_SMALLDENS,-48
.set ARG_SMALLPRES,-56
.set ARG_CVISC,    -64
.set ARG_FLUX,     -72
.set PTR_FLAT,     -80
.set PTR_LEFT,     -88
.set PTR_RIGHT,    -96
.set FRAME_FIXED,  112

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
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
    mov     %rax, %r12              /* m = n+2 */

    mov     %r12, %rax
    imul    $8, %rax, %r13          /* flat size */
    mov     %r12, %rax
    imul    $56, %rax, %r14         /* left/right size each */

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

    mov     ARG_Q(%rbp), %r15

    /* ============ Step 1: flatten coefficient ============ */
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
    add     %r15, %rax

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
    sub     $112, %rsp              /* scratch area, persists across c,k loops */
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
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

    /* b1 */
    movsd   0(%rsp), %xmm5
    movsd   8(%rsp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   16(%rsp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   0(%rsp), %xmm7
    movsd   .LC_four(%rip), %xmm8
    movsd   8(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    subsd   %xmm9, %xmm7
    movsd   .LC_three(%rip), %xmm8
    movsd   16(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .LC_quarter(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, 40(%rsp)

    /* b2 */
    movsd   8(%rsp), %xmm5
    movsd   16(%rsp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   24(%rsp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   8(%rsp), %xmm7
    subsd   24(%rsp), %xmm7
    mulsd   %xmm7, %xmm7
    movsd   .LC_quarter(%rip), %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, 48(%rsp)

    /* b3 */
    movsd   16(%rsp), %xmm5
    movsd   24(%rsp), %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   32(%rsp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   .LC_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   .LC_three(%rip), %xmm7
    movsd   16(%rsp), %xmm8
    mulsd   %xmm7, %xmm8
    movsd   .LC_four(%rip), %xmm7
    movsd   24(%rsp), %xmm9
    mulsd   %xmm7, %xmm9
    subsd   %xmm9, %xmm8
    addsd   32(%rsp), %xmm8
    mulsd   %xmm8, %xmm8
    movsd   .LC_quarter(%rip), %xmm7
    mulsd   %xmm7, %xmm8
    addsd   %xmm8, %xmm5
    movsd   %xmm5, 56(%rsp)

    /* tau */
    movsd   40(%rsp), %xmm13
    subsd   56(%rsp), %xmm13
    andpd   .LC_absmask(%rip), %xmm13
    movsd   %xmm13, 64(%rsp)

    /* c1,c2,c3 */
    movsd   .LC_1e_36(%rip), %xmm0
    movsd   40(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   64(%rsp), %xmm2
    divsd   %xmm1, %xmm2
    movsd   .LC_one(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 72(%rsp)

    movsd   48(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   64(%rsp), %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 80(%rsp)

    movsd   56(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   64(%rsp), %xmm2
    divsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 88(%rsp)

    /* ---- right: d=(0.1,0.6,0.3) ---- */
    movsd   .LC_d1r(%rip), %xmm3
    mulsd   72(%rsp), %xmm3          /* a1 */
    movsd   .LC_d2r(%rip), %xmm4
    mulsd   80(%rsp), %xmm4          /* a2 */
    movsd   .LC_d3r(%rip), %xmm5
    mulsd   88(%rsp), %xmm5          /* a3 */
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
    mulsd   0(%rsp), %xmm0
    movsd   .LC_seven(%rip), %xmm1
    mulsd   8(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   .LC_eleven(%rip), %xmm1
    mulsd   16(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_sixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0             /* w1 * A/6 */

    /* B = -s1 + 5*s2 + 2*s3 */
    movsd   8(%rsp), %xmm2
    xorpd   .LC_signmask(%rip), %xmm2  /* -s1 */
    movsd   .LC_five(%rip), %xmm1
    mulsd   16(%rsp), %xmm1
    addsd   %xmm1, %xmm2
    movsd   .LC_two(%rip), %xmm1
    mulsd   24(%rsp), %xmm1
    addsd   %xmm1, %xmm2
    movsd   .LC_sixth(%rip), %xmm1
    mulsd   %xmm1, %xmm2
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm0

    /* C = 2*s2 + 5*s3 - s4 */
    movsd   .LC_two(%rip), %xmm1
    mulsd   16(%rsp), %xmm1
    movsd   .LC_five(%rip), %xmm2
    mulsd   24(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    subsd   32(%rsp), %xmm1
    movsd   .LC_sixth(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0             /* r raw */
    movsd   %xmm0, 96(%rsp)          /* r */

    /* ---- left: d=(0.3,0.6,0.1) ---- */
    movsd   .LC_d1l(%rip), %xmm3
    mulsd   72(%rsp), %xmm3
    movsd   .LC_d2l(%rip), %xmm4
    mulsd   80(%rsp), %xmm4
    movsd   .LC_d3l(%rip), %xmm5
    mulsd   88(%rsp), %xmm5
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
    movsd   0(%rsp), %xmm0
    xorpd   .LC_signmask(%rip), %xmm0
    movsd   .LC_five(%rip), %xmm1
    mulsd   8(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_two(%rip), %xmm1
    mulsd   16(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_sixth(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0

    /* B = 2*s1 + 5*s2 - s3 */
    movsd   .LC_two(%rip), %xmm1
    mulsd   8(%rsp), %xmm1
    movsd   .LC_five(%rip), %xmm2
    mulsd   16(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    subsd   24(%rsp), %xmm1
    movsd   .LC_sixth(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0

    /* C = 11*s2 - 7*s3 + 2*s4 */
    movsd   .LC_eleven(%rip), %xmm1
    mulsd   16(%rsp), %xmm1
    movsd   .LC_seven(%rip), %xmm2
    mulsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   .LC_two(%rip), %xmm2
    mulsd   32(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   .LC_sixth(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0             /* l raw */
    movsd   %xmm0, 104(%rsp)         /* l */

    /* apply flattening: r <- flat*r + (1-flat)*s2 ; l similarly */
    mov     PTR_FLAT(%rbp), %rax
    lea     1(%r9), %rcx
    movsd   (%rax,%rcx,8), %xmm10    /* flat[c] */
    movsd   .LC_one(%rip), %xmm11
    movapd  %xmm11, %xmm12
    subsd   %xmm10, %xmm12           /* 1-flat */

    movsd   96(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0             /* r */

    movsd   104(%rsp), %xmm2
    mulsd   %xmm10, %xmm2
    movsd   16(%rsp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm2             /* l */

    /* if (r-s2)*(s2-l) <= 0: r<-s2, l<-s2 */
    movsd   %xmm0, %xmm3
    subsd   16(%rsp), %xmm3          /* r - s2 */
    movsd   16(%rsp), %xmm4
    subsd   %xmm2, %xmm4             /* s2 - l */
    mulsd   %xmm4, %xmm3
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm3
    ja      .face_mono_ok
    movsd   16(%rsp), %xmm0
    movsd   16(%rsp), %xmm2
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
    add     $112, %rsp

    /* ============ Step 3 & 4: Riemann flux + viscosity, for f=0..n ============ */
    xor     %r9, %r9                 /* f */
.flux_floop:
    cmp     ARG_N(%rbp), %r9
    jg      .flux_fdone

    /* L = right[f-1] -> index (f-1+1)=f ; R = left[f] -> index (f+1) */
    mov     PTR_RIGHT(%rbp), %r13
    mov     %r9, %rcx
    imul    $7, %rcx, %rcx
    lea     (%r13,%rcx,8), %r13      /* r13 = &L[0] (rho_L at +0) */

    mov     PTR_LEFT(%rbp), %r14
    lea     1(%r9), %rcx
    imul    $7, %rcx, %rcx
    lea     (%r14,%rcx,8), %r14      /* r14 = &R[0] */

    /* load L,R values */
    movsd   0(%r13), %xmm0           /* rhoL */
    movsd   8(%r13), %xmm1           /* uL */
    movsd   16(%r13), %xmm2          /* vL */
    movsd   24(%r13), %xmm3          /* wL */
    movsd   32(%r13), %xmm4          /* pL */
    movsd   40(%r13), %xmm5          /* gammaL */

    movsd   0(%r14), %xmm6           /* rhoR */
    movsd   8(%r14), %xmm7           /* uR */
    movsd   16(%r14), %xmm8          /* vR */
    movsd   24(%r14), %xmm9          /* wR */
    movsd   32(%r14), %xmm10         /* pR */
    movsd   40(%r14), %xmm11         /* gammaR */

    /* spill to a flux-scratch area for reuse */
    sub     $256, %rsp
    movsd   %xmm0, 0(%rsp)    /* rhoL */
    movsd   %xmm1, 8(%rsp)    /* uL */
    movsd   %xmm2, 16(%rsp)   /* vL */
    movsd   %xmm3, 24(%rsp)   /* wL */
    movsd   %xmm4, 32(%rsp)   /* pL */
    movsd   %xmm5, 40(%rsp)   /* gammaL */
    movsd   %xmm6, 48(%rsp)   /* rhoR */
    movsd   %xmm7, 56(%rsp)   /* uR */
    movsd   %xmm8, 64(%rsp)   /* vR */
    movsd   %xmm9, 72(%rsp)   /* wR */
    movsd   %xmm10, 80(%rsp)  /* pR */
    movsd   %xmm11, 88(%rsp)  /* gammaR */

    /* tiny check: any of rho_L,rho_R,p_L,p_R >0 and < tiny */
    movsd   ARG_TINY(%rbp), %xmm12
    xorpd   %xmm13, %xmm13
    xor     %r15, %r15               /* flag zero-flux = 0 */

    movsd   0(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     1f
    comisd  %xmm12, %xmm0
    jae     1f
    mov     $1, %r15
1:
    movsd   48(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     2f
    comisd  %xmm12, %xmm0
    jae     2f
    mov     $1, %r15
2:
    movsd   32(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     3f
    comisd  %xmm12, %xmm0
    jae     3f
    mov     $1, %r15
3:
    movsd   80(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jbe     4f
    comisd  %xmm12, %xmm0
    jae     4f
    mov     $1, %r15
4:
    cmp     $1, %r15
    je      .flux_zero

    /* compute cL,cR */
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 96(%rsp)          /* cL */

    movsd   88(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 104(%rsp)         /* cR */

    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
    movsd   8(%rsp), %xmm0
    subsd   96(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    subsd   104(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 112(%rsp)         /* SL */

    movsd   8(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    addsd   104(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 120(%rsp)         /* SR */

    /* E_L, E_R ; re is q index6 (internal energy per volume) but here L/R struct has only 7 slots (k0..6):
       index: 0 rho,1 u,2 v,3 w,4 p,5 gamma,6 re */
    movsd   8(%r13), %xmm0
    mulsd   %xmm0, %xmm0             /* uL^2 */
    movsd   16(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r13), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0             /* uL^2+vL^2+wL^2 */
    movsd   .LC_half(%rip), %xmm1
    mulsd   0(%r13), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   48(%r13), %xmm0          /* + reL (index6*8=48) */
    movsd   %xmm0, 128(%rsp)         /* EL */

    movsd   8(%r14), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r14), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r14), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   .LC_half(%rip), %xmm1
    mulsd   0(%r14), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   48(%r14), %xmm0
    movsd   %xmm0, 136(%rsp)         /* ER */

    /* U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) at 144.. */
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)

    /* U_R at 184.. */
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   48(%rsp), %xmm0
    mulsd   56(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   48(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)
    movsd   48(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)

    /* F_L at 224.. */
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)         /* rhoL*uL */
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)         /* rhoL*uL*uL+pL */
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)         /* rhoL*uL*vL */
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)         /* rhoL*uL*wL -- careful: space! */

    /* Need more scratch: extend area. We'll use second sub. */
    sub     $256, %rsp
    /* re-point: all previous offsets shift by +256. To avoid recomputation complexity,
       recompute F_L[4] and F_R entries now with fresh offsets based on current rsp,
       but original data (0..255 relative to rsp+256) still valid via (rsp+256+orig_offset). */
    /* define macro-like constant BASE = 256 */
    /* F_L[4] = (EL+pL)*uL */
    movsd   256+128(%rsp), %xmm0     /* EL */
    addsd   256+32(%rsp), %xmm0      /* +pL */
    mulsd   256+8(%rsp), %xmm0       /* *uL */
    movsd   %xmm0, 256+248(%rsp)     /* overwrite wrong slot: use slot at local 0 instead */
    movsd   %xmm0, 0(%rsp)           /* F_L4 stored at local 0 (new frame) */

    /* F_R at local 8.. (5 doubles: 8,16,24,32,40) */
    movsd   256+48(%rsp), %xmm0
    mulsd   256+56(%rsp), %xmm0
    movsd   %xmm0, 8(%rsp)           /* rhoR*uR */
    movsd   256+48(%rsp), %xmm0
    mulsd   256+56(%rsp), %xmm0
    mulsd   256+56(%rsp), %xmm0
    addsd   256+80(%rsp), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   256+48(%rsp), %xmm0
    mulsd   256+56(%rsp), %xmm0
    mulsd   256+64(%rsp), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   256+48(%rsp), %xmm0
    mulsd   256+56(%rsp), %xmm0
    mulsd   256+72(%rsp), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   256+136(%rsp), %xmm0
    addsd   256+80(%rsp), %xmm0
    mulsd   256+56(%rsp), %xmm0
    movsd   %xmm0, 40(%rsp)

    /* Now rebuild full F_L (5 doubles) at local 48.. using original data */
    movsd   256+0(%rsp), %xmm0
    mulsd   256+8(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)
    movsd   256+0(%rsp), %xmm0
    mulsd   256+8(%rsp), %xmm0
    mulsd   256+8(%rsp), %xmm0
    addsd   256+32(%rsp), %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   256+0(%rsp), %xmm0
    mulsd   256+8(%rsp), %xmm0
    mulsd   256+16(%rsp), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   256+0(%rsp), %xmm0
    mulsd   256+8(%rsp), %xmm0
    mulsd   256+24(%rsp), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   0(%rsp), %xmm0            /* F_L4 we already computed */
    movsd   %xmm0, 80(%rsp)

    /* F_L now fully at local 48..80 (5 doubles), F_R at local 8..40 (5 doubles) */
    /* Determine hybrid/shock path vs HLLC path */
    mov     ARG_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .do_hllc

    /* check shock[f-1+1]=shock[f] (cell f-1) or shock[f+1] (cell f) nonzero */
    mov     ARG_SHOCK(%rbp), %rax
    mov     %r9, %rcx                 /* shock index for cell f-1 is at [ (f-1)+1 ] = f */
    mov     (%rax,%rcx,8), %rdx
    lea     1(%r9), %rcx              /* shock index for cell f is at [f+1] */
    mov     (%rax,%rcx,8), %rsi
    or      %rsi, %rdx
    test    %rdx, %rdx
    jz      .do_hllc

    /* HLL scheme */
    movsd   256+112(%rsp), %xmm0     /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .hll_FL
    movsd   256+120(%rsp), %xmm0     /* SR */
    comisd  %xmm1, %xmm0
    jb      .hll_FR

    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R-U_L)) / (SR-SL) */
    movsd   256+120(%rsp), %xmm14    /* SR */
    movsd   256+112(%rsp), %xmm15    /* SL */
    movapd  %xmm14, %xmm13
    subsd   %xmm15, %xmm13           /* SR-SL */
    mov     $0, %r8
.hll_loop:
    cmp     $5, %r8
    jge     .hll_done
    mov     %r8, %rax
    lea     48(%rsp,%rax,8), %rbx    /* F_L[i] */
    movsd   (%rbx), %xmm0
    mulsd   %xmm14, %xmm0            /* SR*F_L */
    lea     8(%rsp,%rax,8), %rbx     /* F_R[i] */
    movsd   (%rbx), %xmm1
    mulsd   %xmm15, %xmm1            /* SL*F_R */
    subsd   %xmm1, %xmm0
    lea     256+184(%rsp,%rax,8), %rbx /* U_R[i] */
    movsd   (%rbx), %xmm1
    lea     256+144(%rsp,%rax,8), %rbx /* U_L[i] */
    movsd   (%rbx), %xmm2
    subsd   %xmm2, %xmm1              /* U_R-U_L */
    mulsd   %xmm14, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, 96(%rsp,%rax,8)    /* store result F at local 96.. */
    inc     %r8
    jmp     .hll_loop
.hll_done:
    jmp     .flux_have_F

.hll_FL:
    mov     $0, %r8
.hllfl_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    movsd   48(%rsp,%r8,8), %xmm0
    movsd   %xmm0, 96(%rsp,%r8,8)
    inc     %r8
    jmp     .hllfl_loop

.hll_FR:
    mov     $0, %r8
.hllfr_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    movsd   8(%rsp,%r8,8), %xmm0
    movsd   %xmm0, 96(%rsp,%r8,8)
    inc     %r8
    jmp     .hllfr_loop

.do_hllc:
    movsd   256+112(%rsp), %xmm0     /* SL */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .hllc_sub

    mov     $0, %r8
.hllc_fl_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    movsd   48(%rsp,%r8,8), %xmm0
    movsd   %xmm0, 96(%rsp,%r8,8)
    inc     %r8
    jmp     .hllc_fl_loop

.hllc_sub:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd   256+120(%rsp), %xmm0     /* SR */
    subsd   256+56(%rsp), %xmm0      /* SR-uR */
    movsd   %xmm0, 160(%rsp)         /* SR-uR */
    movsd   256+112(%rsp), %xmm1     /* SL */
    subsd   256+8(%rsp), %xmm1       /* SL-uL */
    movsd   %xmm1, 168(%rsp)         /* SL-uL */

    movsd   256+48(%rsp), %xmm0      /* rhoR */
    mulsd   256+56(%rsp), %xmm0      /* *uR */
    mulsd   160(%rsp), %xmm0         /* *(SR-uR) */
    movsd   256+0(%rsp), %xmm1       /* rhoL */
    mulsd   256+8(%rsp), %xmm1       /* *uL */
    mulsd   168(%rsp), %xmm1         /* *(SL-uL) */
    subsd   %xmm1, %xmm0
    addsd   256+32(%rsp), %xmm0      /* +pL */
    subsd   256+80(%rsp), %xmm0      /* -pR */
    movsd   %xmm0, 176(%rsp)         /* numerator */

    movsd   256+48(%rsp), %xmm0
    mulsd   160(%rsp), %xmm0
    movsd   256+0(%rsp), %xmm1
    mulsd   168(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 184(%rsp)         /* denominator */

    movsd   176(%rsp), %xmm0
    divsd   184(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)         /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movsd   256+0(%rsp), %xmm0
    mulsd   168(%rsp), %xmm0
    movsd   192(%rsp), %xmm1
    subsd   256+8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   256+32(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)         /* ps */

    xorpd   %xmm1, %xmm1
    movsd   192(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .hllc_useL

    movsd   256+120(%rsp), %xmm0     /* SR */
    comisd  %xmm1, %xmm0
    jae     .hllc_useR

    /* else F<-F_R, skip rest */
    mov     $0, %r8
.hllc_elseR_loop:
    cmp     $5, %r8
    jge     .flux_have_F
    movsd   8(%rsp,%r8,8), %xmm0
    movsd   %xmm0, 96(%rsp,%r8,8)
    inc     %r8
    jmp     .hllc_elseR_loop

.hllc_useL:
    /* K=L, S=SL */
    movsd   256+112(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)         /* S */
    mov     $0, %rax
    mov     %rax, %r8                /* side marker: 0=L */
    jmp     .hllc_compute

.hllc_useR:
    movsd   256+120(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)
    mov     $1, %r8                  /* side marker: 1=R */

.hllc_compute:
    /* d = S - qs */
    movsd   208(%rsp), %xmm0
    subsd   192(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)         /* d */

    cmp     $0, %r8
    je      .hllc_pick_L
    /* pick R values: rhoK,uK,vK,wK,pK,EK from original R (256+48..) and ER(256+136) */
    movsd   256+48(%rsp), %xmm1      /* rhoK */
    movsd   256+56(%rsp), %xmm2      /* uK */
    movsd   256+64(%rsp), %xmm3      /* vK */
    movsd   256+72(%rsp), %xmm4      /* wK */
    movsd   256+80(%rsp), %xmm5      /* pK */
    movsd   256+136(%rsp), %xmm6     /* EK */
    /* F_K = F_R located local 8..40 */
    jmp     .hllc_have_side
.hllc_pick_L:
    movsd   256+0(%rsp), %xmm1
    movsd   256+8(%rsp), %xmm2
    movsd   256+16(%rsp), %xmm3
    movsd   256+24(%rsp), %xmm4
    movsd   256+32(%rsp), %xmm5
    movsd   256+128(%rsp), %xmm6
.hllc_have_side:
    movsd   %xmm1, 224(%rsp)
    movsd   %xmm2, 232(%rsp)
    movsd   %xmm3, 240(%rsp)
    movsd   %xmm4, 248(%rsp)
    movsd   %xmm5, 0(%rsp)            /* WARNING: local 0 holds F_L4 earlier but no longer needed now */
    movsd   %xmm6, 0+8(%rsp)          /* reuse carefully: but local8.. holds F_R! must not clobber */

    /* To avoid clobbering F_L/F_R (48..80, 8..40), place K-state in a fresh region.
       We'll extend stack again. */
    sub     $64, %rsp
    movsd   64+224(%rsp), %xmm1      /* shift refs since rsp changed: original 224 is now at +64 */
    /* Simplify: recompute everything relative to the NEW rsp baseline. Original fixed data is at rsp+64+256=rsp+320 */
    /* K state: */
    movsd   320+ -0(%rsp), %xmm0     /* placeholder, replaced below */

    /* Due to complexity, recompute directly from original pointers r13,r14 and spilled scalars */
    cmp     $0, %r8
    je      .hllc2_pickL
    movsd   48(%r14), %xmm1          /* rhoR from R struct via r14 (original pointer, still valid) */
    movsd   8(%r14), %xmm2
    movsd   16(%r14), %xmm3
    movsd   24(%r14), %xmm4
    movsd   32(%r14), %xmm5
    movsd   320+136(%rsp), %xmm6     /* ER - adjust offset: originally at 256+136 before two subs of 256+64 =>
                                         total extra subs after that spill = 256(first)+64(this) = 320 */
    jmp     .hllc2_haveK
.hllc2_pickL:
    movsd   0(%r13), %xmm1
    movsd   8(%r13), %xmm2
    movsd   16(%r13), %xmm3
    movsd   24(%r13), %xmm4
    movsd   32(%r13), %xmm5
    movsd   320+128(%rsp), %xmm6
.hllc2_haveK:
    movsd   %xmm1, 0(%rsp)   /* rhoK */
    movsd   %xmm2, 8(%rsp)   /* uK */
    movsd   %xmm3, 16(%rsp)  /* vK */
    movsd   %xmm4, 24(%rsp)  /* wK */
    movsd   %xmm5, 32(%rsp)  /* pK */
    movsd   %xmm6, 40(%rsp)  /* EK */

    movsd   320+208(%rsp), %xmm0      /* S */
    movsd   320+216(%rsp), %xmm1      /* d */
    movsd   320+192(%rsp), %xmm2      /* qs */
    movsd   320+200(%rsp), %xmm3      /* ps */

    /* S-uK */
    movsd   %xmm0, %xmm4
    subsd   8(%rsp), %xmm4             /* S-uK */

    /* Us0 = rhoK*(S-uK)/d */
    movsd   0(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 48(%rsp)            /* Us0 */

    /* Us1 = Us0*qs */
    movsd   48(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, 56(%rsp)            /* Us1 */

    /* Us2 = rhoK*vK*(S-uK)/d */
    movsd   0(%rsp), %xmm5
    mulsd   16(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 64(%rsp)

    /* Us3 = rhoK*wK*(S-uK)/d */
    movsd   0(%rsp), %xmm5
    mulsd   24(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 72(%rsp)

    /* Us4 = EK*(S-uK)/d + (ps*qs - pK*uK)/d */
    movsd   40(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm2, %xmm6               /* ps*qs */
    movsd   32(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7             /* pK*uK */
    subsd   %xmm7, %xmm6
    divsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 80(%rsp)            /* Us4 */

    /* F = F_K + S*(Us - U_K); F_K and U_K depend on side */
    cmp     $0, %r8
    je      .hllc2_FKUK_L
    /* F_R is at (original frame +64) local offset: it was at "8" before the extra two subs (256 then 64) */
    /* original F_R local offsets (8,16,24,32,40) now shifted by +64+256=320? No: F_R was stored BEFORE
       the subs at local 8.. in the frame that existed then; each sub shifts prior locals' absolute address,
       but relative-to-rsp addressing must account cumulative subs after they were written.
       F_R was written when extra subtotal = 256. Since then we subtracted another 64, so now it's at +64. */
    movsd   64+8(%rsp), %xmm1
    movsd   64+16(%rsp), %xmm2
    movsd   64+24(%rsp), %xmm3
    movsd   64+32(%rsp), %xmm4
    movsd   64+40(%rsp), %xmm5
    movsd   320+184(%rsp), %xmm6   /* U_R0 : U_R was at 256+184 before extra 64 sub => now 320+184 */
    movsd   320+192(%rsp), %xmm7
    movsd   320+200(%rsp), %xmm8
    movsd   320+208(%rsp), %xmm9
    movsd   320+216(%rsp), %xmm10
    jmp     .hllc2_have_FKUK
.hllc2_FKUK_L:
    movsd   64+48(%rsp), %xmm1
    movsd   64+56(%rsp), %xmm2
    movsd   64+64(%rsp), %xmm3
    movsd   64+72(%rsp), %xmm4
    movsd   64+80(%rsp), %xmm5
    movsd   320+144(%rsp), %xmm6
    movsd   320+152(%rsp), %xmm7
    movsd   320+160(%rsp), %xmm8
    movsd   320+168(%rsp), %xmm9
    movsd   320+176(%rsp), %xmm10
.hllc2_have_FKUK:
    movsd   %xmm1, 88(%rsp)   /* FK0 */
    movsd   %xmm2, 96(%rsp)   /* FK1 */
    movsd   %xmm3, 104(%rsp)  /* FK2 */
    movsd   %xmm4, 112(%rsp)  /* FK3 */
    movsd   %xmm5, 120(%rsp)  /* FK4 */
    movsd   %xmm6, 128(%rsp)  /* UK0 */
    movsd   %xmm7, 136(%rsp)  /* UK1 */
    movsd   %xmm8, 144(%rsp)  /* UK2 */
    movsd   %xmm9, 152(%rsp)  /* UK3 */
    movsd   %xmm10,160(%rsp)  /* UK4 */

    movsd   320+208(%rsp), %xmm11    /* S */
    mov     $0, %rax
.hllc2_assemble:
    cmp     $5, %rax
    jge     .hllc2_assembled
    movsd   48(%rsp,%rax,8), %xmm0    /* Us[i] */
    movsd   128(%rsp,%rax,8), %xmm1   /* UK[i] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   88(%rsp,%rax,8), %xmm1    /* FK[i] */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 168(%rsp,%rax,8)   /* F result temp, local 168.. */
    inc     %rax
    jmp     .hllc2_assemble
.hllc2_assembled:
    /* copy result to the final "F" slot used later: local (after undo subs) 96..  in the frame
       before these two sub $64 and sub $256. We'll just copy now into original "96(%rsp+320)" location,
       i.e. absolute = current rsp + 320 + 96 */
    mov     $0, %rax
.hllc2_copy:
    cmp     $5, %rax
    jge     .hllc2_copy_done
    movsd   168(%rsp,%rax,8), %xmm0
    movsd   %xmm0, 320+96(%rsp,%rax,8)
    inc     %rax
    jmp     .hllc2_copy
.hllc2_copy_done:
    add     $64, %rsp
    jmp     .flux_have_F

.flux_zero:
    /* F = zero; still need to add viscosity afterward. Put zeros at local 96.. of the (single-sub) frame */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   %xmm0, 104(%rsp)
    movsd   %xmm0, 112(%rsp)
    movsd   %xmm0, 120(%rsp)
    movsd   %xmm0, 128(%rsp)
    add     $256, %rsp
    jmp     .flux_visc

.flux_have_F:
    add     $256, %rsp
.flux_visc:
    /* Now local (single 256-sub) frame: F at 96..128 (5 doubles) */
    /* artificial viscosity: A = cell f-1, B = cell f, from q */
    mov     ARG_Q(%rbp), %rax
    mov     %r9, %rcx
    add     $3, %rcx                  /* (f-1)+4 = f+3 */
    imul    $56, %rcx, %rcx
    add     %rax, %rcx                /* ptr to cell A = f-1 */

    lea     4(%r9), %rdx
    imul    $56, %rdx, %rdx
    add     %rax, %rdx                /* ptr to cell B = f */

    movsd   8(%rdx), %xmm0            /* uB */
    movsd   8(%rcx), %xmm1            /* uA */
    subsd   %xmm1, %xmm0              /* uB-uA */
    xorpd   .LC_signmask(%rip), %xmm0 /* -(uB-uA) */
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   ARG_CVISC(%rbp), %xmm1
    mulsd   %xmm1, %xmm0              /* nu */
    movsd   %xmm0, 136(%rsp)          /* nu */

    /* C_A */
    movsd   0(%rcx), %xmm1            /* rhoA */
    movsd   %xmm1, 144(%rsp)
    movsd   0(%rcx), %xmm1
    mulsd   8(%rcx), %xmm1
    movsd   %xmm1, 152(%rsp)
    movsd   0(%rcx), %xmm1
    mulsd   16(%rcx), %xmm1
    movsd   %xmm1, 160(%rsp)
    movsd   0(%rcx), %xmm1
    mulsd   24(%rcx), %xmm1
    movsd   %xmm1, 168(%rsp)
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
    addsd   48(%rcx), %xmm1           /* + reA */
    movsd   %xmm1, 176(%rsp)

    /* C_B */
    movsd   0(%rdx), %xmm1
    movsd   %xmm1, 184(%rsp)
    movsd   0(%rdx), %xmm1
    mulsd   8(%rdx), %xmm1
    movsd   %xmm1, 192(%rsp)
    movsd   0(%rdx), %xmm1
    mulsd   16(%rdx), %xmm1
    movsd   %xmm1, 200(%rsp)
    movsd   0(%rdx), %xmm1
    mulsd   24(%rdx), %xmm1
    movsd   %xmm1, 208(%rsp)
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
    movsd   %xmm1, 216(%rsp)

    mov     ARG_FLUX(%rbp), %rax
    mov     %r9, %rbx
    imul    $5, %rbx, %rbx
    lea     (%rax,%rbx,8), %rbx       /* &flux[f][0] */

    mov     $0, %r8
.visc_loop:
    cmp     $5, %r8
    jge     .visc_done
    movsd   96(%rsp,%r8,8), %xmm0     /* F[i] */
    movsd   144(%rsp,%r8,8), %xmm1    /* C_A[i] */
    movsd   184(%rsp,%r8,8), %xmm2    /* C_B[i] */
    subsd   %xmm2, %xmm1              /* C_A - C_B */
    mulsd   136(%rsp), %xmm1          /* nu*(C_A-C_B) */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%r8,8)
    inc     %r8
    jmp     .visc_loop
.visc_done:
    add     $256, %rsp

    inc     %r9
    jmp     .flux_floop
.flux_fdone:

    mov     %rbp, %rsp
    sub     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    leave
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

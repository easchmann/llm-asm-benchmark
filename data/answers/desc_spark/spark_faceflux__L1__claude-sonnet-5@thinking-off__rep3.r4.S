/* call-id: 624231 */
.text
.globl spark_faceflux
.type spark_faceflux,@function

.equ CS, 56
.equ FS, 40

spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi

    mov  %rdi, %r12        /* n */
    mov  %rsi, %r13        /* q */
    mov  %rdx, %r14        /* shock */

    and  $-32, %rsp
    sub  $64, %rsp
    movsd %xmm0, 0(%rsp)   /* tiny */
    movsd %xmm1, 8(%rsp)   /* smalldens */
    movsd %xmm2, 16(%rsp)  /* smallpres */
    movsd %xmm3, 24(%rsp)  /* cvisc */
    mov   %r8,  32(%rsp)   /* flux ptr */
    mov   %rcx, 40(%rsp)   /* hybrid */
    mov  %rsp, %rbx

    /* count = n+2 */
    mov  %r12, %r15
    add  $2, %r15

    mov  %r15, %rax
    imul $8, %rax, %r9      /* flat bytes */
    mov  %r15, %rax
    imul $CS, %rax, %r10    /* right bytes */
    mov  %r15, %rax
    imul $CS, %rax, %r11    /* left bytes */

    mov  %r9, %rax
    add  %r10, %rax
    add  %r11, %rax
    add  $31, %rax
    and  $-32, %rax
    sub  %rax, %rsp
    and  $-32, %rsp

    mov  %rsp, %rdi          /* flat_base */
    lea  (%rdi,%r9), %rsi     /* right_base */
    lea  (%rsi,%r10), %rdx    /* left_base */

    sub  $32, %rsp
    mov  %rdi, 0(%rsp)
    mov  %rsi, 8(%rsp)
    mov  %rdx, 16(%rsp)
    mov  %rsp, %r9            /* bases pointer, persistent */

    /* ===== STEP 1: flattening coefficient ===== */
    mov  $-1, %r10
flat_loop:
    cmp  %r12, %r10
    jg   flat_done

    movsd one(%rip), %xmm8

    mov  $-1, %r15
flat_j_loop:
    mov  %r10, %rcx
    add  %r15, %rcx                /* j */

    /* p[j+1] */
    lea  5(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 32(%r13,%rax), %xmm0
    /* p[j-1] */
    lea  3(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 32(%r13,%rax), %xmm1

    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    andpd absmask(%rip), %xmm2
    movsd %xmm2, %xmm9            /* d1 */

    /* p[j+2] */
    lea  6(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 32(%r13,%rax), %xmm3
    /* p[j-2] */
    lea  2(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 32(%r13,%rax), %xmm4

    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    andpd absmask(%rip), %xmm5

    movsd eps99(%rip), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm9, %xmm10
    divsd %xmm5, %xmm10           /* beta */

    lea  4(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 40(%r13,%rax), %xmm11   /* gamma[j] */
    movsd 32(%r13,%rax), %xmm12   /* p[j] */
    mulsd %xmm12, %xmm11
    movsd %xmm9, %xmm13
    divsd %xmm11, %xmm13          /* z */

    movsd c085(%rip), %xmm14
    subsd %xmm10, %xmm14
    mulsd inv010(%rip), %xmm14
    movsd zero(%rip), %xmm15
    maxsd %xmm15, %xmm14
    movsd one(%rip), %xmm0
    minsd %xmm0, %xmm14           /* g from beta */

    /* u[j+1], u[j-1] */
    lea  5(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 8(%r13,%rax), %xmm1
    lea  3(%rcx), %rax
    imul $CS, %rax, %rax
    movsd 8(%r13,%rax), %xmm2

    comisd %xmm2, %xmm1
    jae  flat_else_full

    movsd c075(%rip), %xmm3
    subsd %xmm13, %xmm3
    mulsd inv050(%rip), %xmm3
    movsd zero(%rip), %xmm4
    maxsd %xmm4, %xmm3
    movsd one(%rip), %xmm5
    minsd %xmm5, %xmm3
    maxsd %xmm3, %xmm14
    jmp  flat_g_done
flat_else_full:
    movsd one(%rip), %xmm14
flat_g_done:
    minsd %xmm14, %xmm8

    add  $1, %r15
    cmp  $1, %r15
    jle  flat_j_loop

    mov  0(%r9), %rcx
    lea  1(%r10), %rax
    imul $8, %rax, %rax
    movsd %xmm8, (%rcx,%rax)

    add  $1, %r10
    jmp  flat_loop
flat_done:

    /* ===== STEP 2: right/left states ===== */
    mov  $-1, %r10
rl_c_loop:
    cmp  %r12, %r10
    jg   rl_c_done

    xor  %r11, %r11
rl_k_loop:
    cmp  $7, %r11
    jge  rl_k_done

    lea  2(%r10), %rax             /* c-2 + 4 = c+2 */
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rcx
    movsd (%rcx,%r11,8), %xmm0     /* s0 */

    lea  3(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rcx
    movsd (%rcx,%r11,8), %xmm1     /* s1 */

    lea  4(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rcx
    movsd (%rcx,%r11,8), %xmm2     /* s2 */

    lea  5(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rcx
    movsd (%rcx,%r11,8), %xmm3     /* s3 */

    lea  6(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rcx
    movsd (%rcx,%r11,8), %xmm4     /* s4 */

    sub  $112, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd 0(%rsp), %xmm5
    movsd 8(%rsp), %xmm6
    mulsd two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 16(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5

    movsd 0(%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    mulsd four(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 16(%rsp), %xmm9
    mulsd three(%rip), %xmm9
    addsd %xmm9, %xmm6
    mulsd %xmm6, %xmm6
    mulsd quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 40(%rsp)          /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd 8(%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 24(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5

    movsd 8(%rsp), %xmm6
    subsd 24(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 48(%rsp)          /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd 16(%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    mulsd two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 32(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5

    movsd 16(%rsp), %xmm6
    mulsd three(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd four(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 32(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 56(%rsp)          /* b3 */

    /* tau = |b1-b3| */
    movsd 40(%rsp), %xmm13
    subsd 56(%rsp), %xmm13
    andpd absmask(%rip), %xmm13
    movsd %xmm13, 64(%rsp)         /* tau */

    movsd 40(%rsp), %xmm5
    addsd eps36(%rip), %xmm5
    movsd 64(%rsp), %xmm14
    divsd %xmm5, %xmm14
    addsd one(%rip), %xmm14
    movsd %xmm14, 72(%rsp)         /* c1 */

    movsd 48(%rsp), %xmm5
    addsd eps36(%rip), %xmm5
    movsd 64(%rsp), %xmm15
    divsd %xmm5, %xmm15
    addsd one(%rip), %xmm15
    movsd %xmm15, 80(%rsp)         /* c2 */

    movsd 56(%rsp), %xmm5
    addsd eps36(%rip), %xmm5
    movsd 64(%rsp), %xmm8
    divsd %xmm5, %xmm8
    addsd one(%rip), %xmm8
    movsd %xmm8, 88(%rsp)          /* c3 */

    /* ---- right: d=(0.1,0.6,0.3) ---- */
    movsd 72(%rsp), %xmm0
    mulsd d1r(%rip), %xmm0
    movsd 80(%rsp), %xmm1
    mulsd d2r(%rip), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd d3r(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4           /* w1 */
    movsd %xmm1, %xmm5
    divsd %xmm3, %xmm5           /* w2 */
    movsd %xmm2, %xmm6
    divsd %xmm3, %xmm6           /* w3 */

    movsd 0(%rsp), %xmm0
    mulsd two(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd seven(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd eleven(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd sixth(%rip), %xmm0
    mulsd %xmm4, %xmm0           /* term1 */

    movsd 8(%rsp), %xmm1
    xorpd signmask(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd five(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm3
    mulsd two(%rip), %xmm3
    addsd %xmm3, %xmm1
    mulsd sixth(%rip), %xmm1
    mulsd %xmm5, %xmm1           /* term2 */

    movsd 16(%rsp), %xmm2
    mulsd two(%rip), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd five(%rip), %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm7
    subsd %xmm7, %xmm2
    mulsd sixth(%rip), %xmm2
    mulsd %xmm6, %xmm2           /* term3 */

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, 96(%rsp)        /* r_weno */

    /* ---- left: d=(0.3,0.6,0.1) ---- */
    movsd 72(%rsp), %xmm0
    mulsd d1l(%rip), %xmm0
    movsd 80(%rsp), %xmm1
    mulsd d2l(%rip), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd d3l(%rip), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    divsd %xmm3, %xmm6

    movsd 0(%rsp), %xmm0
    xorpd signmask(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd five(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd two(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd sixth(%rip), %xmm0
    mulsd %xmm4, %xmm0

    movsd 8(%rsp), %xmm1
    mulsd two(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd five(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm3
    subsd %xmm3, %xmm1
    mulsd sixth(%rip), %xmm1
    mulsd %xmm5, %xmm1

    movsd 16(%rsp), %xmm2
    mulsd eleven(%rip), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd seven(%rip), %xmm3
    subsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm7
    mulsd two(%rip), %xmm7
    addsd %xmm7, %xmm2
    mulsd sixth(%rip), %xmm2
    mulsd %xmm6, %xmm2

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, 104(%rsp)        /* l_weno */

    /* apply flattening */
    mov  0(%r9), %rdx
    lea  1(%r10), %rax
    imul $8, %rax, %rax
    movsd (%rdx,%rax), %xmm8       /* flat[c] */

    movsd 96(%rsp), %xmm0          /* r */
    movsd 16(%rsp), %xmm1          /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    movsd one(%rip), %xmm3
    subsd %xmm8, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 96(%rsp)          /* r flattened */

    movsd 104(%rsp), %xmm0         /* l */
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    movsd one(%rip), %xmm3
    subsd %xmm8, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 104(%rsp)         /* l flattened */

    /* monotonic check */
    movsd 96(%rsp), %xmm0
    subsd %xmm1, %xmm0             /* r - s2 */
    movsd %xmm1, %xmm2
    movsd 104(%rsp), %xmm3
    subsd %xmm3, %xmm2              /* s2 - l */
    mulsd %xmm2, %xmm0
    movsd zero(%rip), %xmm4
    comisd %xmm4, %xmm0
    ja   rl_mono_skip
    movsd %xmm1, 96(%rsp)
    movsd %xmm1, 104(%rsp)
rl_mono_skip:

    mov  8(%r9), %rdx
    mov  16(%r9), %rcx
    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%rdx,%rax), %rax
    movsd 96(%rsp), %xmm0
    movsd %xmm0, (%rax,%r11,8)

    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%rcx,%rax), %rax
    movsd 104(%rsp), %xmm0
    movsd %xmm0, (%rax,%r11,8)

    add  $112, %rsp

    add  $1, %r11
    jmp  rl_k_loop
rl_k_done:

    mov  8(%r9), %rdx
    mov  16(%r9), %rcx
    movsd 8(%rbx), %xmm9
    movsd 16(%rbx), %xmm10

    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%rdx,%rax), %rax
    movsd (%rax), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rax)

    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%rcx,%rax), %rax
    movsd (%rax), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rax)

    add  $1, %r10
    jmp  rl_c_loop
rl_c_done:

    /* ===== STEP 3 & 4: Riemann flux + viscosity ===== */
    xor  %r10, %r10
face_loop:
    cmp  %r12, %r10
    jg   face_done

    mov  8(%r9), %r8
    mov  %r10, %rax
    imul $CS, %rax, %rax
    lea  (%r8,%rax), %rcx          /* Lptr = right[f-1] (index f since offset by one) */

    mov  16(%r9), %r8
    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r8,%rax), %rdx           /* Rptr = left[f] (index f+1) */

    movsd 0(%rcx), %xmm0
    movsd 0(%rdx), %xmm1
    movsd 32(%rcx), %xmm2
    movsd 32(%rdx), %xmm3

    movsd 0(%rbx), %xmm9
    xor  %r15, %r15
    movsd zero(%rip), %xmm4

    comisd %xmm4, %xmm0
    jbe  tc_s0
    comisd %xmm9, %xmm0
    jae  tc_s0
    mov  $1, %r15
tc_s0:
    comisd %xmm4, %xmm1
    jbe  tc_s1
    comisd %xmm9, %xmm1
    jae  tc_s1
    mov  $1, %r15
tc_s1:
    comisd %xmm4, %xmm2
    jbe  tc_s2
    comisd %xmm9, %xmm2
    jae  tc_s2
    mov  $1, %r15
tc_s2:
    comisd %xmm4, %xmm3
    jbe  tc_s3
    comisd %xmm9, %xmm3
    jae  tc_s3
    mov  $1, %r15
tc_s3:

    sub  $320, %rsp
    /* layout: 0 cL,8 cR,16 SL,24 SR,32 EL,40 ER,
       48 UL(5*8=40) ->48..88, 88 UR ->88..128,
       128 FL ->128..168, 168 FR ->168..208,
       208 Fresult ->208..248, 248 scratch for hllc (qs,ps,EK,Us0..4,FK0..4,UK0..4) 248..368 but we only have 320;
       reduce: use 248 for qs,ps (16 bytes), 264 for EK (8), 272 Us(40)->272..312, 312 leftover.
       We'll keep FK/UK computed directly without storing separately - compute inline. */

    cmp  $1, %r15
    je   zero_flux_case

    movsd 40(%rcx), %xmm0
    mulsd 32(%rcx), %xmm0
    divsd 0(%rcx), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)

    movsd 40(%rdx), %xmm1
    mulsd 32(%rdx), %xmm1
    divsd 0(%rdx), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 8(%rsp)

    movsd 8(%rcx), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm0, %xmm3
    movsd 8(%rdx), %xmm4
    movsd %xmm4, %xmm5
    subsd %xmm1, %xmm5
    minsd %xmm5, %xmm3
    movsd %xmm3, 16(%rsp)          /* SL */

    movsd %xmm2, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm4, %xmm7
    addsd %xmm1, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, 24(%rsp)          /* SR */

    /* E_L */
    movsd 8(%rcx), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rcx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd half(%rip), %xmm0
    mulsd 0(%rcx), %xmm0
    addsd 48(%rcx), %xmm0
    movsd %xmm0, 32(%rsp)          /* E_L */

    /* E_R */
    movsd 8(%rdx), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd half(%rip), %xmm0
    mulsd 0(%rdx), %xmm0
    addsd 48(%rdx), %xmm0
    movsd %xmm0, 40(%rsp)          /* E_R */

    /* U_L: 48..88 */
    movsd 0(%rcx), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rcx), %xmm1
    movsd %xmm1, 56(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rcx), %xmm1
    movsd %xmm1, 64(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rcx), %xmm1
    movsd %xmm1, 72(%rsp)
    movsd 32(%rsp), %xmm1
    movsd %xmm1, 80(%rsp)

    /* U_R: 88..128 */
    movsd 0(%rdx), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rdx), %xmm1
    movsd %xmm1, 96(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdx), %xmm1
    movsd %xmm1, 104(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdx), %xmm1
    movsd %xmm1, 112(%rsp)
    movsd 40(%rsp), %xmm1
    movsd %xmm1, 120(%rsp)

    /* F_L: 128..168 */
    movsd 0(%rcx), %xmm0
    mulsd 8(%rcx), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rcx), %xmm1
    addsd 32(%rcx), %xmm1
    movsd %xmm1, 136(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rcx), %xmm1
    movsd %xmm1, 144(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rcx), %xmm1
    movsd %xmm1, 152(%rsp)
    movsd 32(%rsp), %xmm1
    addsd 32(%rcx), %xmm1
    mulsd 8(%rcx), %xmm1
    movsd %xmm1, 160(%rsp)

    /* F_R: 168..208 */
    movsd 0(%rdx), %xmm0
    mulsd 8(%rdx), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rdx), %xmm1
    addsd 32(%rdx), %xmm1
    movsd %xmm1, 176(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdx), %xmm1
    movsd %xmm1, 184(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdx), %xmm1
    movsd %xmm1, 192(%rsp)
    movsd 40(%rsp), %xmm1
    addsd 32(%rdx), %xmm1
    mulsd 8(%rdx), %xmm1
    movsd %xmm1, 200(%rsp)

    mov  40(%rbx), %rax
    cmp  $0, %rax
    je   use_hllc

    mov  (%r14,%r10,8), %rax
    cmp  $0, %rax
    jne  use_hllc_shock
    lea  1(%r10), %rax
    mov  (%r14,%rax,8), %rax
    cmp  $0, %rax
    jne  use_hllc_shock
    jmp  use_hllc

use_hllc_shock:
    movsd 16(%rsp), %xmm0
    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe  hs_check_sr
    mov  $0, %rax
hs_copyFL2:
    cmp  $5, %rax
    jge  flux_computed
    movsd 128(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hs_copyFL2

hs_check_sr:
    movsd 24(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae  hs_hll
    mov  $0, %rax
hs_copyFR2:
    cmp  $5, %rax
    jge  flux_computed
    movsd 168(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hs_copyFR2

hs_hll:
    movsd 24(%rsp), %xmm10
    movsd 16(%rsp), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13

    mov  $0, %rax
hs_hll_loop:
    cmp  $5, %rax
    jge  flux_computed
    movsd 128(%rsp,%rax,8), %xmm0
    mulsd %xmm10, %xmm0
    movsd 168(%rsp,%rax,8), %xmm1
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 88(%rsp,%rax,8), %xmm2
    movsd 48(%rsp,%rax,8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hs_hll_loop

use_hllc:
    movsd 16(%rsp), %xmm0
    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jl   hllc_left_wave
    mov  $0, %rax
hllc_copyFL:
    cmp  $5, %rax
    jge  flux_computed
    movsd 128(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hllc_copyFL

hllc_left_wave:
    movsd 24(%rsp), %xmm10          /* SR */
    movsd 16(%rsp), %xmm11          /* SL */

    movsd 0(%rdx), %xmm0
    mulsd 8(%rdx), %xmm0
    movsd %xmm10, %xmm1
    subsd 8(%rdx), %xmm1             /* SR-uR */
    mulsd %xmm1, %xmm0

    movsd 0(%rcx), %xmm2
    mulsd 8(%rcx), %xmm2
    movsd %xmm11, %xmm3
    subsd 8(%rcx), %xmm3              /* SL-uL */
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0

    addsd 32(%rcx), %xmm0
    subsd 32(%rdx), %xmm0             /* numerator */

    movsd 0(%rdx), %xmm4
    mulsd %xmm1, %xmm4                /* rhoR*(SR-uR) */
    movsd 0(%rcx), %xmm5
    mulsd %xmm3, %xmm5                /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4                /* denom */

    movsd %xmm0, %xmm6
    divsd %xmm4, %xmm6                /* qs */
    movsd %xmm6, 248(%rsp)            /* qs */

    movsd %xmm6, %xmm7
    subsd 8(%rcx), %xmm7
    mulsd %xmm5, %xmm7
    addsd 32(%rcx), %xmm7
    movsd %xmm7, 256(%rsp)            /* ps */

    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm6
    jl   hllc_use_R_star_or_FR

    mov  %rcx, %r8
    movsd %xmm11, %xmm14
    jmp  hllc_build_star

hllc_use_R_star_or_FR:
    comisd %xmm1, %xmm10
    jl   hllc_pure_FR
    mov  %rdx, %r8
    movsd %xmm10, %xmm14
    jmp  hllc_build_star

hllc_pure_FR:
    mov  $0, %rax
hllc_copyFR:
    cmp  $5, %rax
    jge  flux_computed
    movsd 168(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hllc_copyFR

hllc_build_star:
    movsd 248(%rsp), %xmm0            /* qs */
    movsd %xmm14, %xmm1
    subsd %xmm0, %xmm1                 /* d = S - qs */

    movsd (%r8), %xmm2
    movsd 8(%r8), %xmm3
    movsd 16(%r8), %xmm4
    movsd 24(%r8), %xmm5
    movsd 32(%r8), %xmm6

    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    mulsd half(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd 48(%r8), %xmm7
    movsd %xmm7, 264(%rsp)             /* EK */

    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9                 /* S-uK */
    movsd %xmm9, %xmm10
    divsd %xmm1, %xmm10                /* factor */

    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, 272(%rsp)            /* Us0 */
    movsd %xmm11, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm12, 280(%rsp)            /* Us1 */
    movsd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 288(%rsp)            /* Us2 */
    movsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 296(%rsp)            /* Us3 */

    movsd 264(%rsp), %xmm12
    mulsd %xmm10, %xmm12
    movsd 256(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm6, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm13
    divsd %xmm1, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 304(%rsp)             /* Us4 */

    /* FK: compute directly into result registers, UK too, combine */
    /* FK0 = rho*u */
    movsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0                   /* FK0 */
    movsd 272(%rsp), %xmm1
    movsd %xmm2, %xmm15
    subsd %xmm15, %xmm1                   /* Us0 - UK0(=rho) */
    mulsd %xmm14, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 208(%rsp)

    movsd %xmm0, %xmm1                    /* FK0 = rho*u */
    mulsd %xmm3, %xmm1
    addsd %xmm6, %xmm1                     /* FK1 */
    movsd 280(%rsp), %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm3, %xmm13                     /* UK1 */
    subsd %xmm13, %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, 216(%rsp)

    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1                     /* FK2 */
    movsd 288(%rsp), %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm4, %xmm13                     /* UK2 */
    subsd %xmm13, %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, 224(%rsp)

    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1                     /* FK3 */
    movsd 296(%rsp), %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm5, %xmm13                     /* UK3 */
    subsd %xmm13, %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, 232(%rsp)

    movsd 264(%rsp), %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm3, %xmm1                      /* FK4 */
    movsd 304(%rsp), %xmm12
    movsd 264(%rsp), %xmm13                  /* UK4 = EK */
    subsd %xmm13, %xmm12
    mulsd %xmm14, %xmm12
    addsd %xmm1, %xmm12
    movsd %xmm12, 240(%rsp)

    jmp  flux_computed

zero_flux_case:
    mov  $0, %rax
zfc_loop:
    cmp  $5, %rax
    jge  flux_computed
    movsd zero(%rip), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  zfc_loop

flux_computed:
    movsd 24(%rbx), %xmm9

    lea  3(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rsi

    lea  4(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %r8

    movsd 8(%r8), %xmm0
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
    xorpd signmask(%rip), %xmm0
    movsd zero(%rip), %xmm2
    maxsd %xmm2, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 248(%rsp)         /* nu, reuse scratch */

    /* C_A -> 256..296, C_B -> 296..336 ; need room: currently have 320 total, used up to 304+8=312 for Us4,
       we'll place C_A at 312 (8 doubles=64) -- but only 320-312=8 bytes left. Need more stack.
       Extend by sub 64 more. */
    sub  $128, %rsp

    movsd 0(%rsi), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 24(%rsp)
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd half(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%rsi), %xmm1
    movsd %xmm1, 32(%rsp)            /* C_A4 */

    movsd 0(%r8), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r8), %xmm1
    movsd %xmm1, 72(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r8), %xmm1
    movsd %xmm1, 80(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r8), %xmm1
    movsd %xmm1, 88(%rsp)
    movsd 8(%r8), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd half(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r8), %xmm1
    movsd %xmm1, 96(%rsp)             /* C_B4 */

    movsd 248+128(%rsp), %xmm9        /* nu */
    mov  32(%rbx), %rdi
    mov  %r10, %rax
    imul $FS, %rax, %rax
    lea  (%rdi,%rax), %r8

    mov  $0, %rax
visc_loop:
    cmp  $5, %rax
    jge  visc_done
    movsd 208+128(%rsp,%rax,8), %xmm0    /* F_i */
    movsd 0(%rsp,%rax,8), %xmm1           /* C_A_i */
    movsd 64(%rsp,%rax,8), %xmm2          /* C_B_i */
    subsd %xmm2, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    add  $1, %rax
    jmp  visc_loop
visc_done:

    add  $128, %rsp
    add  $320, %rsp
    add  $1, %r10
    jmp  face_loop

face_done:
    mov  %rbp, %rsp
    pop  %rsi
    pop  %rdi
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
.size spark_faceflux, .-spark_faceflux

.section .rodata
.align 16
absmask:   .quad 0x7fffffffffffffff, 0x0000000000000000
signmask:  .quad 0x8000000000000000, 0x0000000000000000
.align 8
zero:      .double 0.0
one:       .double 1.0
two:       .double 2.0
three:     .double 3.0
four:      .double 4.0
five:      .double 5.0
seven:     .double 7.0
eleven:    .double 11.0
half:      .double 0.5
sixth:     .double 0.16666666666666666
quarter:   .double 0.25
c1312:     .double 1.0833333333333333
eps36:     .double 1e-36
eps99:     .double 1e-99
c085:      .double 0.85
c075:      .double 0.75
inv010:    .double 10.0
inv050:    .double 2.0
d1r: .double 0.1
d2r: .double 0.6
d3r: .double 0.3
d1l: .double 0.3
d2l: .double 0.6
d3l: .double 0.1

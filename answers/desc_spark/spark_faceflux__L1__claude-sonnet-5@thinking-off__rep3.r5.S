/* call-id: 532978 */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/* cell state record size in q: 7 doubles = 56 bytes */
.equ CS, 56
/* face flux record size: 5 doubles */
.equ FS, 40

/* Arguments:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   r8   = flux
*/

spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        /* n */
    mov  %rsi, %r13        /* q base */
    mov  %rdx, %r14        /* shock base */
    mov  %r8,  %r15        /* flux base */

    /* Save scalar double params and hybrid in a small fixed area below rbp,
       aligned. We'll build our whole working area with one big sub. */

    and  $-32, %rsp

    /* persistent scalars area: 64 bytes */
    sub  $64, %rsp
    mov  %rsp, %rbx           /* rbx = persistent scalar area base */
    movsd %xmm0, 0(%rbx)       /* tiny */
    movsd %xmm1, 8(%rbx)       /* smalldens */
    movsd %xmm2, 16(%rbx)      /* smallpres */
    movsd %xmm3, 24(%rbx)      /* cvisc */
    mov   %rcx, 32(%rbx)       /* hybrid */

    /* count = n+2 : indices c = -1..n inclusive -> n+2 entries */
    mov  %r12, %r9
    add  $2, %r9              /* r9 = count */

    /* allocate flat array: count doubles */
    mov  %r9, %rax
    shl  $3, %rax              /* bytes for flat */
    add  $31, %rax
    and  $-32, %rax
    sub  %rax, %rsp
    mov  %rsp, %r10            /* r10 = flat_base, persistent */

    /* allocate right array: count * CS bytes */
    mov  %r9, %rax
    imul $CS, %rax, %rax
    add  $31, %rax
    and  $-32, %rax
    sub  %rax, %rsp
    mov  %rsp, %r11            /* r11 = right_base, persistent */

    /* allocate left array: count * CS bytes */
    mov  %r9, %rax
    imul $CS, %rax, %rax
    add  $31, %rax
    and  $-32, %rax
    sub  %rax, %rsp
    mov  %rsp, %rdi            /* rdi = left_base, persistent (careful: rdi used elsewhere too, but we fix it now) */

    /* Store these three persistent base pointers into dedicated callee-saved-like
       stack slots so we never lose them even though we use many registers.
       We'll keep them in r10 (flat), r11 (right), rdi (left) for the rest of
       the function body, and NOT clobber them elsewhere. We need more temp
       regs though, so let's also stash r12,r13,r14,r15,rbx into fixed memory
       to free registers, and reload as needed. Simpler: keep using r12-r15
       as before (n,q,shock,flux) and rbx (persistent scalars), and r10/r11/rdi
       as flat/right/left bases. That leaves r8,r9,rax,rcx,rdx,rsi for scratch. */

    /* ===== STEP 1: flattening coefficient, for c = -1 .. n ===== */
    /* store into flat[c+1] at r10 */

    mov  $-1, %r8              /* c */
flat_c_loop:
    cmp  %r12, %r8
    jg   flat_c_done

    movsd one(%rip), %xmm8      /* m */

    mov  $-1, %r9               /* j offset (-1,0,1) */
flat_j_loop:
    mov  %r8, %rax
    add  %r9, %rax              /* j = c + offset */

    /* compute cell index into q: idx = j+4 ; byte offset = idx*CS */
    lea  5(%rax), %rcx           /* j+1 +4 = j+5 */
    imul $CS, %rcx, %rcx
    movsd 32(%r13,%rcx), %xmm0   /* p[j+1] */

    lea  3(%rax), %rcx           /* j-1+4 = j+3 */
    imul $CS, %rcx, %rcx
    movsd 32(%r13,%rcx), %xmm1   /* p[j-1] */

    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    andpd absmask(%rip), %xmm2
    movsd %xmm2, %xmm9           /* d1 */

    lea  6(%rax), %rcx
    imul $CS, %rcx, %rcx
    movsd 32(%r13,%rcx), %xmm3   /* p[j+2] */

    lea  2(%rax), %rcx
    imul $CS, %rcx, %rcx
    movsd 32(%r13,%rcx), %xmm4   /* p[j-2] */

    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    andpd absmask(%rip), %xmm5   /* d2 */

    movsd eps99(%rip), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm9, %xmm10
    divsd %xmm5, %xmm10          /* beta */

    lea  4(%rax), %rcx           /* j+4 */
    imul $CS, %rcx, %rcx
    movsd 40(%r13,%rcx), %xmm11  /* gamma[j] */
    movsd 32(%r13,%rcx), %xmm12  /* p[j] */
    mulsd %xmm12, %xmm11
    movsd %xmm9, %xmm13
    divsd %xmm11, %xmm13         /* z */

    movsd c085(%rip), %xmm14
    subsd %xmm10, %xmm14
    mulsd inv010(%rip), %xmm14
    movsd zero(%rip), %xmm15
    maxsd %xmm15, %xmm14
    movsd one(%rip), %xmm0
    minsd %xmm0, %xmm14          /* g from beta branch */

    /* u[j+1], u[j-1] */
    lea  5(%rax), %rcx
    imul $CS, %rcx, %rcx
    movsd 8(%r13,%rcx), %xmm1    /* u[j+1] */

    lea  3(%rax), %rcx
    imul $CS, %rcx, %rcx
    movsd 8(%r13,%rcx), %xmm2    /* u[j-1] */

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

    add  $1, %r9
    cmp  $1, %r9
    jle  flat_j_loop

    /* store flat[c+1] */
    lea  1(%r8), %rax
    imul $8, %rax, %rax
    movsd %xmm8, (%r10,%rax)

    add  $1, %r8
    jmp  flat_c_loop
flat_c_done:

    /* ===== STEP 2: right/left states, for c = -1 .. n, k = 0..6 ===== */
    mov  $-1, %r8               /* c */
rl_c_loop:
    cmp  %r12, %r8
    jg   rl_c_done

    xor  %r9, %r9                /* k */
rl_k_loop:
    cmp  $7, %r9
    jge  rl_k_done

    /* cell indices for stencil c-2..c+2 -> add 4 for storage index */
    lea  2(%r8), %rax            /* c-2+4 = c+2 */
    imul $CS, %rax, %rax
    movsd (%r13,%rax,1), %xmm0   /* placeholder, fix below */

    /* We need s0 = var k of cell (c-2) -> idx (c-2+4)=c+2 */
    lea  2(%r8), %rax
    imul $CS, %rax, %rcx
    movsd (%r13,%rcx), %xmm0
    movsd 0(%r13,%rcx), %xmm0
    lea  (%r13,%rcx), %rdx
    movsd (%rdx,%r9,8), %xmm0    /* s0 */

    lea  3(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%r13,%rcx), %rdx
    movsd (%rdx,%r9,8), %xmm1    /* s1 */

    lea  4(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%r13,%rcx), %rdx
    movsd (%rdx,%r9,8), %xmm2    /* s2 */

    lea  5(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%r13,%rcx), %rdx
    movsd (%rdx,%r9,8), %xmm3    /* s3 */

    lea  6(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%r13,%rcx), %rdx
    movsd (%rdx,%r9,8), %xmm4    /* s4 */

    /* local scratch on stack: use a fixed small frame, 128 bytes */
    sub  $128, %rsp
    movsd %xmm0, 0(%rsp)   /* s0 */
    movsd %xmm1, 8(%rsp)   /* s1 */
    movsd %xmm2, 16(%rsp)  /* s2 */
    movsd %xmm3, 24(%rsp)  /* s3 */
    movsd %xmm4, 32(%rsp)  /* s4 */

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
    movsd %xmm5, 40(%rsp)   /* b1 */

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
    movsd %xmm5, 48(%rsp)   /* b2 */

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
    movsd %xmm5, 56(%rsp)   /* b3 */

    /* tau = |b1-b3| */
    movsd 40(%rsp), %xmm13
    subsd 56(%rsp), %xmm13
    andpd absmask(%rip), %xmm13
    movsd %xmm13, 64(%rsp)  /* tau */

    movsd 40(%rsp), %xmm5
    addsd eps36(%rip), %xmm5
    movsd 64(%rsp), %xmm14
    divsd %xmm5, %xmm14
    addsd one(%rip), %xmm14
    movsd %xmm14, 72(%rsp)  /* c1 */

    movsd 48(%rsp), %xmm5
    addsd eps36(%rip), %xmm5
    movsd 64(%rsp), %xmm15
    divsd %xmm5, %xmm15
    addsd one(%rip), %xmm15
    movsd %xmm15, 80(%rsp)  /* c2 */

    movsd 56(%rsp), %xmm5
    addsd eps36(%rip), %xmm5
    movsd 64(%rsp), %xmm8
    divsd %xmm5, %xmm8
    addsd one(%rip), %xmm8
    movsd %xmm8, 88(%rsp)   /* c3 */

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
    divsd %xmm3, %xmm4      /* w1 */
    movsd %xmm1, %xmm5
    divsd %xmm3, %xmm5      /* w2 */
    movsd %xmm2, %xmm6
    divsd %xmm3, %xmm6      /* w3 */

    movsd 0(%rsp), %xmm0
    mulsd two(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd seven(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd eleven(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd sixth(%rip), %xmm0
    mulsd %xmm4, %xmm0      /* term1 */

    movsd 8(%rsp), %xmm1
    xorpd signmask(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd five(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm3b
    /* placeholder fix below */
    movsd 24(%rsp), %xmm3
    mulsd two(%rip), %xmm3
    addsd %xmm3, %xmm1
    mulsd sixth(%rip), %xmm1
    mulsd %xmm5, %xmm1      /* term2 */

    movsd 16(%rsp), %xmm2
    mulsd two(%rip), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd five(%rip), %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm7
    subsd %xmm7, %xmm2
    mulsd sixth(%rip), %xmm2
    mulsd %xmm6, %xmm2      /* term3 */

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, 96(%rsp)   /* r_weno */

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
    movsd %xmm0, 104(%rsp)  /* l_weno */

    /* apply flattening: need flat[c+1] from r10 array; r8 still = c (not clobbered above) */
    lea  1(%r8), %rax
    imul $8, %rax, %rax
    movsd (%r10,%rax), %xmm8  /* flat[c] */

    movsd 96(%rsp), %xmm0    /* r */
    movsd 16(%rsp), %xmm1    /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    movsd one(%rip), %xmm3
    subsd %xmm8, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 96(%rsp)    /* r flattened */

    movsd 104(%rsp), %xmm0   /* l */
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    movsd one(%rip), %xmm3
    subsd %xmm8, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 104(%rsp)   /* l flattened */

    /* monotonic check: if (r-s2)*(s2-l) <= 0 then r=s2,l=s2 */
    movsd 96(%rsp), %xmm0
    subsd %xmm1, %xmm0       /* r - s2 */
    movsd %xmm1, %xmm2
    movsd 104(%rsp), %xmm3
    subsd %xmm3, %xmm2       /* s2 - l */
    mulsd %xmm2, %xmm0
    movsd zero(%rip), %xmm4
    comisd %xmm4, %xmm0
    ja   rl_mono_skip
    movsd %xmm1, 96(%rsp)
    movsd %xmm1, 104(%rsp)
rl_mono_skip:

    /* store into right[c+1][k] and left[c+1][k] */
    lea  1(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%r11,%rcx), %rdx
    movsd 96(%rsp), %xmm0
    movsd %xmm0, (%rdx,%r9,8)

    lea  1(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%rdi,%rcx), %rdx
    movsd 104(%rsp), %xmm0
    movsd %xmm0, (%rdx,%r9,8)

    add  $128, %rsp

    add  $1, %r9
    jmp  rl_k_loop
rl_k_done:

    /* clamp rho (k=0, offset 0) and p (k=4, offset 32) to smalldens/smallpres */
    movsd 8(%rbx), %xmm9    /* smalldens */
    movsd 16(%rbx), %xmm10  /* smallpres */

    lea  1(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%r11,%rcx), %rdx
    movsd (%rdx), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rdx)
    movsd 32(%rdx), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rdx)

    lea  1(%r8), %rax
    imul $CS, %rax, %rcx
    lea  (%rdi,%rcx), %rdx
    movsd (%rdx), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rdx)
    movsd 32(%rdx), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rdx)

    add  $1, %r8
    jmp  rl_c_loop
rl_c_done:

    /* ===== STEP 3 & 4: Riemann flux + viscosity, for f = 0 .. n ===== */
    /* right_base (r11) index for cell f-1 -> array index (f-1)+1 = f
       left_base (rdi) index for cell f -> array index f+1 */

    xor  %r8, %r8          /* f */
face_loop:
    cmp  %r12, %r8
    jg   face_done

    mov  %r8, %rax
    imul $CS, %rax, %rax
    lea  (%r11,%rax), %rsi    /* Lptr = right[f] (i.e., right of cell f-1) */

    lea  1(%r8), %rax
    imul $CS, %rax, %rax
    lea  (%rdi,%rax), %r9     /* Rptr = left[f+1] (i.e., left of cell f) */

    /* allocate working scratch: 384 bytes, 32-aligned */
    sub  $384, %rsp

    movsd 0(%rsi), %xmm0      /* rhoL */
    movsd 0(%r9), %xmm1       /* rhoR */
    movsd 32(%rsi), %xmm2     /* pL */
    movsd 32(%r9), %xmm3      /* pR */

    movsd 0(%rbx), %xmm15     /* tiny */
    movsd zero(%rip), %xmm4
    xor  %rcx, %rcx           /* tiny-case flag */

    comisd %xmm4, %xmm0
    jbe  tc_s0
    comisd %xmm15, %xmm0
    jae  tc_s0
    mov  $1, %rcx
tc_s0:
    comisd %xmm4, %xmm1
    jbe  tc_s1
    comisd %xmm15, %xmm1
    jae  tc_s1
    mov  $1, %rcx
tc_s1:
    comisd %xmm4, %xmm2
    jbe  tc_s2
    comisd %xmm15, %xmm2
    jae  tc_s2
    mov  $1, %rcx
tc_s2:
    comisd %xmm4, %xmm3
    jbe  tc_s3
    comisd %xmm15, %xmm3
    jae  tc_s3
    mov  $1, %rcx
tc_s3:

    cmp  $1, %rcx
    je   zero_flux_case

    /* scratch layout (offsets within the 384-byte block):
       0  cL
       8  cR
       16 SL
       24 SR
       32 EL
       40 ER
       48..88   UL (5 doubles)
       88..128  UR (5 doubles)
       128..168 FL (5 doubles)
       168..208 FR (5 doubles)
       208..248 Fresult (5 doubles)
       248 qs
       256 ps
       264 EK
       272..312 Us (5 doubles)
    */

    movsd 40(%rsi), %xmm0
    mulsd 32(%rsi), %xmm0
    divsd 0(%rsi), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)        /* cL */

    movsd 40(%r9), %xmm1
    mulsd 32(%r9), %xmm1
    divsd 0(%r9), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 8(%rsp)        /* cR */

    movsd 8(%rsi), %xmm2        /* uL */
    movsd %xmm2, %xmm3
    subsd %xmm0, %xmm3          /* uL - cL */
    movsd 8(%r9), %xmm4         /* uR */
    movsd %xmm4, %xmm5
    subsd %xmm1, %xmm5          /* uR - cR */
    minsd %xmm5, %xmm3
    movsd %xmm3, 16(%rsp)       /* SL */

    movsd %xmm2, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm4, %xmm7
    addsd %xmm1, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, 24(%rsp)       /* SR */

    /* E_L */
    movsd 8(%rsi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd half(%rip), %xmm0
    mulsd 0(%rsi), %xmm0
    addsd 48(%rsi), %xmm0
    movsd %xmm0, 32(%rsp)       /* E_L */

    /* E_R */
    movsd 8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd half(%rip), %xmm0
    mulsd 0(%r9), %xmm0
    addsd 48(%r9), %xmm0
    movsd %xmm0, 40(%rsp)       /* E_R */

    /* U_L */
    movsd 0(%rsi), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 56(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 64(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 72(%rsp)
    movsd 32(%rsp), %xmm1
    movsd %xmm1, 80(%rsp)

    /* U_R */
    movsd 0(%r9), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r9), %xmm1
    movsd %xmm1, 96(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r9), %xmm1
    movsd %xmm1, 104(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r9), %xmm1
    movsd %xmm1, 112(%rsp)
    movsd 40(%rsp), %xmm1
    movsd %xmm1, 120(%rsp)

    /* F_L */
    movsd 0(%rsi), %xmm0
    mulsd 8(%rsi), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    addsd 32(%rsi), %xmm1
    movsd %xmm1, 136(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 144(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 152(%rsp)
    movsd 32(%rsp), %xmm1
    addsd 32(%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 160(%rsp)

    /* F_R */
    movsd 0(%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r9), %xmm1
    addsd 32(%r9), %xmm1
    movsd %xmm1, 176(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r9), %xmm1
    movsd %xmm1, 184(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r9), %xmm1
    movsd %xmm1, 192(%rsp)
    movsd 40(%rsp), %xmm1
    addsd 32(%r9), %xmm1
    mulsd 8(%r9), %xmm1
    movsd %xmm1, 200(%rsp)

    mov  32(%rbx), %rax      /* hybrid */
    cmp  $0, %rax
    je   use_hllc

    /* shock[(f-1)+1]=shock[f], shock[f+1] */
    mov  (%r14,%r8,8), %rax
    cmp  $0, %rax
    jne  use_hllc_shock
    lea  1(%r8), %rax
    mov  (%r14,%rax,8), %rax
    cmp  $0, %rax
    jne  use_hllc_shock
    jmp  use_hllc

use_hllc_shock:
    movsd 16(%rsp), %xmm0
    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe  hs_check_sr
    xor  %eax, %eax
hs_copyFL2:
    cmp  $5, %eax
    jge  flux_computed
    movsd 128(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %eax
    jmp  hs_copyFL2

hs_check_sr:
    movsd 24(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae  hs_hll
    xor  %eax, %eax
hs_copyFR2:
    cmp  $5, %eax
    jge  flux_computed
    movsd 168(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %eax
    jmp  hs_copyFR2

hs_hll:
    movsd 24(%rsp), %xmm10
    movsd 16(%rsp), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13

    xor  %eax, %eax
hs_hll_loop:
    cmp  $5, %eax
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
    add  $1, %eax
    jmp  hs_hll_loop

use_hllc:
    movsd 16(%rsp), %xmm0
    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jl   hllc_left_wave
    xor  %eax, %eax
hllc_copyFL:
    cmp  $5, %eax
    jge  flux_computed
    movsd 128(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %eax
    jmp  hllc_copyFL

hllc_left_wave:
    movsd 24(%rsp), %xmm10          /* SR */
    movsd 16(%rsp), %xmm11          /* SL */

    movsd 0(%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm10, %xmm1
    subsd 8(%r9), %xmm1              /* SR-uR */
    mulsd %xmm1, %xmm0

    movsd 0(%rsi), %xmm2
    mulsd 8(%rsi), %xmm2
    movsd %xmm11, %xmm3
    subsd 8(%rsi), %xmm3              /* SL-uL */
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0

    addsd 32(%rsi), %xmm0
    subsd 32(%r9), %xmm0               /* numerator */

    movsd 0(%r9), %xmm4
    mulsd %xmm1, %xmm4                 /* rhoR*(SR-uR) */
    movsd 0(%rsi), %xmm5
    mulsd %xmm3, %xmm5                 /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4                 /* denom */

    movsd %xmm0, %xmm6
    divsd %xmm4, %xmm6                 /* qs */
    movsd %xmm6, 248(%rsp)

    movsd %xmm6, %xmm7
    subsd 8(%rsi), %xmm7
    mulsd %xmm5, %xmm7
    addsd 32(%rsi), %xmm7
    movsd %xmm7, 256(%rsp)             /* ps */

    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm6
    jl   hllc_use_R_star_or_FR

    mov  %rsi, %r10
    movsd %xmm11, %xmm14
    jmp  hllc_build_star

hllc_use_R_star_or_FR:
    comisd %xmm1, %xmm10
    jl   hllc_pure_FR
    mov  %r9, %r10
    movsd %xmm10, %xmm14
    jmp  hllc_build_star

hllc_pure_FR:
    xor  %eax, %eax
hllc_copyFR:
    cmp  $5, %eax
    jge  flux_computed
    movsd 168(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %eax
    jmp  hllc_copyFR

hllc_build_star:
    movsd 248(%rsp), %xmm0            /* qs */
    movsd %xmm14, %xmm1
    subsd %xmm0, %xmm1                 /* d = S - qs */

    movsd (%r10), %xmm2
    movsd 8(%r10), %xmm3
    movsd 16(%r10), %xmm4
    movsd 24(%r10), %xmm5
    movsd 32(%r10), %xmm6

    movsd %xmm3, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm4, %xmm8b_dummy
    /* fix below */
    movsd %xmm4, %xmm9
    mulsd %xmm4, %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm5, %xmm9
    mulsd %xmm5, %xmm9
    addsd %xmm9, %xmm7
    mulsd half(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd 48(%r10), %xmm7
    movsd %xmm7, 264(%rsp)             /* EK */

    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9                 /* S-uK */
    movsd %xmm9, %xmm10b
    /* can't reuse xmm10 (holds SR) incorrectly below; use xmm12 for factor */
    movsd %xmm9, %xmm12
    divsd %xmm1, %xmm12                /* factor = (S-uK)/d */

    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, 272(%rsp)            /* Us0 */
    movsd %xmm13, %xmm9
    mulsd %xmm0, %xmm9
    movsd %xmm9, 280(%rsp)             /* Us1 */
    movsd %xmm2, %xmm9
    mulsd %xmm4, %xmm9
    mulsd %xmm12, %xmm9
    movsd %xmm9, 288(%rsp)             /* Us2 */
    movsd %xmm2, %xmm9
    mulsd %xmm5, %xmm9
    mulsd %xmm12, %xmm9
    movsd %xmm9, 296(%rsp)             /* Us3 */

    movsd 264(%rsp), %xmm9
    mulsd %xmm12, %xmm9
    movsd 256(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm6, %xmm15
    mulsd %xmm3, %xmm15
    subsd %xmm15, %xmm13
    divsd %xmm1, %xmm13
    addsd %xmm13, %xmm9
    movsd %xmm9, 304(%rsp)              /* Us4 */

    /* FK0 = rho*u ; result0 = FK0 + S*(Us0 - UK0) */
    movsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0                   /* FK0 */
    movsd 272(%rsp), %xmm9
    subsd %xmm2, %xmm9                   /* Us0 - UK0 */
    mulsd %xmm14, %xmm9
    addsd %xmm0, %xmm9
    movsd %xmm9, 208(%rsp)

    /* FK1 = FK0*u + p ; UK1 = rho*u */
    movsd %xmm0, %xmm1b_dummy
    movsd %xmm0, %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm6, %xmm9                    /* FK1 */
    movsd 280(%rsp), %xmm13
    movsd %xmm2, %xmm15
    mulsd %xmm3, %xmm15                   /* UK1 */
    subsd %xmm15, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm9, %xmm13
    movsd %xmm13, 216(%rsp)

    /* FK2 = FK0*v ; UK2 = rho*v */
    movsd %xmm0, %xmm9
    mulsd %xmm4, %xmm9                    /* FK2 */
    movsd 288(%rsp), %xmm13
    movsd %xmm2, %xmm15
    mulsd %xmm4, %xmm15                    /* UK2 */
    subsd %xmm15, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm9, %xmm13
    movsd %xmm13, 224(%rsp)

    /* FK3 = FK0*w ; UK3 = rho*w */
    movsd %xmm0, %xmm9
    mulsd %xmm5, %xmm9                    /* FK3 */
    movsd 296(%rsp), %xmm13
    movsd %xmm2, %xmm15
    mulsd %xmm5, %xmm15                    /* UK3 */
    subsd %xmm15, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm9, %xmm13
    movsd %xmm13, 232(%rsp)

    /* FK4 = (EK+p)*u ; UK4 = EK */
    movsd 264(%rsp), %xmm9
    addsd %xmm6, %xmm9
    mulsd %xmm3, %xmm9                     /* FK4 */
    movsd 304(%rsp), %xmm13
    movsd 264(%rsp), %xmm15
    subsd %xmm15, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm9, %xmm13
    movsd %xmm13, 240(%rsp)

    jmp  flux_computed

zero_flux_case:
    xor  %eax, %eax
zfc_loop:
    cmp  $5, %eax
    jge  flux_computed
    movsd zero(%rip), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %eax
    jmp  zfc_loop

flux_computed:
    movsd 24(%rbx), %xmm9        /* cvisc */

    /* A = cell (f-1), B = cell f, in q array index = cellidx+4 */
    lea  3(%r8), %rax             /* (f-1)+4 */
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %r10        /* A ptr */

    lea  4(%r8), %rax             /* f+4 */
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rax
    /* rax = B ptr, keep in a free reg */
    mov  %rax, %r9hold
    .equ r9hold, 0

    /* can't use .equ like that; store B ptr in a real register not needed later: use rdx */
    mov  %rax, %rdx               /* B ptr */

    movsd 8(%rdx), %xmm0          /* uB */
    movsd 8(%r10), %xmm1          /* uA */
    subsd %xmm1, %xmm0            /* uB - uA */
    xorpd signmask(%rip), %xmm0   /* -(uB-uA) */
    movsd zero(%rip), %xmm2
    maxsd %xmm2, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 320(%rsp)        /* nu */

    /* C_A -> 328..368 (5 doubles = 40 bytes) */
    movsd 0(%r10), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r10), %xmm1
    movsd %xmm1, 336(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r10), %xmm1
    movsd %xmm1, 344(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r10), %xmm1
    movsd %xmm1, 352(%rsp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd half(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, 360(%rsp)         /* C_A4 */

    /* need C_B too but ran out of the 384 block (320+40+40=400 > 384).
       Extend allocation now by subtracting more stack. */
    sub  $64, %rsp                 /* now rsp points 64 lower; adjust all offsets by +64 */

    /* recompute pointers relative to new rsp: everything we stored is now at
       old_offset+64. We'll just re-read what we need using +64 offset. */

    movsd 0(%rdx), %xmm0
    movsd %xmm0, 64+0(%rsp)         /* unused slot reuse: put C_B at new area start */
    movsd %xmm0, %xmm1
    mulsd 8(%rdx), %xmm1
    movsd %xmm1, 64+8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rdx), %xmm1
    movsd %xmm1, 64+16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rdx), %xmm1
    movsd %xmm1, 64+24(%rsp)
    movsd 8(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd half(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%rdx), %xmm1
    movsd %xmm1, 64+32(%rsp)        /* C_B4 */

    movsd 64+320(%rsp), %xmm9       /* nu (old offset 320 + 64) */

    mov  %r8, %rax
    imul $FS, %rax, %rax
    lea  (%r15,%rax), %r10          /* out flux ptr for face f */

    xor  %eax, %eax
visc_loop:
    cmp  $5, %eax
    jge  visc_done
    movsd 64+208(%rsp,%rax,8), %xmm0   /* F_i  (old 208 + 64) */
    movsd 328+64(%rsp,%rax,8), %xmm1   /* C_A_i (old 328 + 64) */
    movsd 64(%rsp,%rax,8), %xmm2       /* C_B_i (new area start) */
    subsd %xmm2, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    add  $1, %eax
    jmp  visc_loop
visc_done:

    add  $64, %rsp
    add  $384, %rsp

    add  $1, %r8
    jmp  face_loop

face_done:
    mov  %rbp, %rsp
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

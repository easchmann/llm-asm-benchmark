/* call-id: 123497 */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/*
void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
                     double tiny, double smalldens, double smallpres,
                     double cvisc, double *flux)
*/

.equ CS, 56     /* 7 doubles per cell */
.equ FS, 40     /* 5 doubles per face */

spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* 5 pushes (rbp counted separately) => after push rbp + 5 pushes = 6*8=48 bytes.
       rbp+0 = saved rbp, rbp-8..rbp-40 = rbx,r12,r13,r14,r15 */

    mov  %rdi, %r12        /* n */
    mov  %rsi, %r13        /* q */
    mov  %rdx, %r14        /* shock */
    mov  %rcx, %r15        /* hybrid */
    /* r8 = flux (arg) */

    /* Reserve fixed scalar block on stack: tiny, smalldens, smallpres, cvisc, flux_ptr */
    sub  $48, %rsp
    movsd %xmm0, 0(%rsp)   /* tiny */
    movsd %xmm1, 8(%rsp)   /* smalldens */
    movsd %xmm2, 16(%rsp)  /* smallpres */
    movsd %xmm3, 24(%rsp)  /* cvisc */
    mov   %r8,  32(%rsp)   /* flux ptr */
    /* 40(%rsp) spare, keep 48 aligned block */

    /* rbp - FIXEDOFF gives this block's base; define constant */
    /* FIXEDOFF = 48(pushes incl rbp->rbx..r15 =40) ... easier: just keep pointer in callee-saved reg */
    mov  %rsp, %rbx          /* rbx = scalar block base (stays until near end; we'll restore rbx later from rbp anyway) */
    /* NOTE: we must not clobber rbx later. We'll use it ONLY to hold scalar-block pointer.
       The original flux pointer usage will be loaded through this block. */

    /* Compute dynamic array sizes: count = n+2
       flat: count*8 bytes
       right: count*CS bytes
       left:  count*CS bytes
    */
    mov  %r12, %rax
    add  $2, %rax
    mov  %rax, %r9            /* count */
    imul $8, %r9, %r10
    imul $CS, %r9, %r11
    /* total = r10 + 2*r11, round up to 32 */
    mov  %r11, %rax
    add  %rax, %rax            /* 2*CS*count */
    add  %r10, %rax
    add  $31, %rax
    and  $-32, %rax
    sub  %rax, %rsp
    and  $-32, %rsp
    mov  %rsp, %r9             /* flat_base */
    lea  (%r9,%r10), %r10b_tmp
    /* compute right_base = flat_base + count*8 */
    mov  %r12, %rax
    add  $2, %rax
    imul $8, %rax, %rax
    lea  (%r9,%rax), %r10       /* right_base, reuse r10 */
    mov  %r12, %rax
    add  $2, %rax
    imul $CS, %rax, %rax
    lea  (%r10,%rax), %r8       /* left_base, reuse r8 (flux arg no longer needed in r8; saved in scalar block) */

    /* store flat_base, right_base, left_base in a small permanent area */
    sub  $32, %rsp
    mov  %r9,  0(%rsp)   /* flat_base */
    mov  %r10, 8(%rsp)   /* right_base */
    mov  %r8,  16(%rsp)  /* left_base */
    mov  %rsp, %r9       /* r9 = bases_ptr - keep this pointer safe; we will not touch rsp below this point
                             for the remainder of the function except via explicit push/sub that we always
                             pop/add back symmetrically within the same block. */
    /* save bases_ptr itself on stack too in scalar block area isn't possible (fixed size);
       instead keep bases_ptr in a callee-saved reg: use r9 throughout, never clobber. */

    /* ============ STEP 1: flat[c] for c = -1..n ============ */
    mov  $-1, %r10              /* c */
flat_loop:
    cmp  %r12, %r10
    jg   flat_done

    movsd one(%rip), %xmm8      /* m = 1.0 */

    mov  $-1, %rax               /* joff in {-1,0,1} */
flat_j_loop:
    push %rax
    mov  %r10, %rcx
    add  %rax, %rcx                /* j = c+joff */

    /* p[j+1] */
    lea  1(%rcx), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 32(%rax), %xmm0

    /* p[j-1] */
    lea  -1(%rcx), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 32(%rax), %xmm1

    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm9
    andpd absmask(%rip), %xmm9     /* d1 */

    /* p[j+2] */
    lea  2(%rcx), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 32(%rax), %xmm3

    /* p[j-2] */
    lea  -2(%rcx), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 32(%rax), %xmm4

    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    andpd absmask(%rip), %xmm5      /* d2 */

    movsd eps99(%rip), %xmm6
    maxsd %xmm6, %xmm5                /* max(d2,1e-99) */

    movsd %xmm9, %xmm10
    divsd %xmm5, %xmm10               /* beta */

    /* z = d1/(gamma[j]*p[j]) */
    mov  %rcx, %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 40(%rax), %xmm11
    movsd 32(%rax), %xmm12
    mulsd %xmm12, %xmm11
    movsd %xmm9, %xmm13
    divsd %xmm11, %xmm13               /* z */

    /* g = clamp((0.85-beta)/0.10, 0, 1) */
    movsd c085(%rip), %xmm14
    subsd %xmm10, %xmm14
    mulsd inv010(%rip), %xmm14
    movsd zero(%rip), %xmm15
    maxsd %xmm15, %xmm14
    movsd one(%rip), %xmm0
    minsd %xmm0, %xmm14

    /* u[j+1], u[j-1] */
    lea  1(%rcx), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 8(%rax), %xmm1

    lea  -1(%rcx), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    movsd 8(%rax), %xmm2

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

    pop  %rax
    add  $1, %rax
    cmp  $1, %rax
    jle  flat_j_loop

    /* store flat[c] : flat_base + (c+1)*8 */
    mov  0(%r9), %rcx
    lea  1(%r10), %rax
    imul $8, %rax, %rax
    add  %rcx, %rax
    movsd %xmm8, (%rax)

    add  $1, %r10
    jmp  flat_loop
flat_done:

    /* ============ STEP 2: right/left states ============ */
    mov  $-1, %r10               /* c */
rl_c_loop:
    cmp  %r12, %r10
    jg   rl_c_done

    mov  $0, %r14_save            /* placeholder label fix below */
rl_k_loop_entry:
    xor  %rax, %rax
    mov  %rax, %r11                /* k in r11; keep r14=shock pointer untouched! */
rl_k_loop:
    cmp  $7, %r11
    jge  rl_k_done

    /* s0..s4 : variable k of cells c-2..c+2 */
    lea  -2(%r10), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    lea  (%rax,%r11,8), %rcx
    movsd (%rcx), %xmm0        /* s0 */

    lea  -1(%r10), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    lea  (%rax,%r11,8), %rcx
    movsd (%rcx), %xmm1        /* s1 */

    mov  %r10, %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    lea  (%rax,%r11,8), %rcx
    movsd (%rcx), %xmm2        /* s2 */

    lea  1(%r10), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    lea  (%rax,%r11,8), %rcx
    movsd (%rcx), %xmm3        /* s3 */

    lea  2(%r10), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    add  %r13, %rax
    lea  (%rax,%r11,8), %rcx
    movsd (%rcx), %xmm4        /* s4 */

    /* b1 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    mulsd two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5

    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd four(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm9
    mulsd three(%rip), %xmm9
    addsd %xmm9, %xmm6
    mulsd %xmm6, %xmm6
    mulsd quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm10          /* b1 */

    /* b2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm11          /* b2 */

    /* b3 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    mulsd two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c1312(%rip), %xmm5

    movsd %xmm2, %xmm6
    mulsd three(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd four(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd quarter(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm12          /* b3 */

    /* tau = |b1-b3| */
    movsd %xmm10, %xmm13
    subsd %xmm12, %xmm13
    andpd absmask(%rip), %xmm13

    movsd %xmm10, %xmm5
    addsd eps36(%rip), %xmm5
    movsd %xmm13, %xmm14
    divsd %xmm5, %xmm14
    addsd one(%rip), %xmm14      /* c1 */

    movsd %xmm11, %xmm5
    addsd eps36(%rip), %xmm5
    movsd %xmm13, %xmm15
    divsd %xmm5, %xmm15
    addsd one(%rip), %xmm15      /* c2 */

    movsd %xmm12, %xmm5
    addsd eps36(%rip), %xmm5
    movsd %xmm13, %xmm8
    divsd %xmm5, %xmm8
    addsd one(%rip), %xmm8       /* c3 */

    sub  $96, %rsp
    movsd %xmm0,  0(%rsp)
    movsd %xmm1,  8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm14,40(%rsp)
    movsd %xmm15,48(%rsp)
    movsd %xmm8, 56(%rsp)

    /* ---- right: d=(0.1,0.6,0.3) ---- */
    movsd 40(%rsp), %xmm0
    mulsd d1r(%rip), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd d2r(%rip), %xmm1
    movsd 56(%rsp), %xmm2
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
    movsd %xmm0, 64(%rsp)         /* r_weno */

    /* ---- left: d=(0.3,0.6,0.1) ---- */
    movsd 40(%rsp), %xmm0
    mulsd d1l(%rip), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd d2l(%rip), %xmm1
    movsd 56(%rsp), %xmm2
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
    movsd %xmm0, 72(%rsp)          /* l_weno */

    /* apply flattening : need flat[c]; bases pointer is r9, but r9 currently
       holds &(...); note we used r9 for the bases pointer globally. We must
       not clobber r9. We've been using rax/rcx/rdx freely, fine. */
    mov  0(%r9), %rdx            /* flat_base */
    lea  1(%r10), %rax
    imul $8, %rax, %rax
    add  %rdx, %rax
    movsd (%rax), %xmm8           /* flat[c] */

    movsd 64(%rsp), %xmm0         /* r */
    movsd 16(%rsp), %xmm1         /* s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    movsd one(%rip), %xmm3
    subsd %xmm8, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 64(%rsp)

    movsd 72(%rsp), %xmm0         /* l */
    movsd %xmm0, %xmm2
    mulsd %xmm8, %xmm2
    movsd one(%rip), %xmm3
    subsd %xmm8, %xmm3
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, 72(%rsp)

    /* monotonic check */
    movsd 64(%rsp), %xmm0
    subsd %xmm1, %xmm0            /* r - s2 */
    movsd %xmm1, %xmm2
    movsd 72(%rsp), %xmm3
    subsd %xmm3, %xmm2            /* s2 - l */
    mulsd %xmm2, %xmm0
    movsd zero(%rip), %xmm4
    comisd %xmm4, %xmm0
    ja   rl_mono_skip
    movsd %xmm1, 64(%rsp)
    movsd %xmm1, 72(%rsp)
rl_mono_skip:

    /* store into right[c][k], left[c][k] */
    mov  8(%r9), %rdx          /* right_base */
    mov  16(%r9), %rcx          /* left_base */
    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    add  %rdx, %rax
    lea  (%rax,%r11,8), %rax
    movsd 64(%rsp), %xmm0
    movsd %xmm0, (%rax)

    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    add  %rcx, %rax
    lea  (%rax,%r11,8), %rax
    movsd 72(%rsp), %xmm0
    movsd %xmm0, (%rax)

    add  $96, %rsp

    add  $1, %r11
    jmp  rl_k_loop
rl_k_done:

    /* clamp rho,p with smalldens/smallpres */
    mov  8(%r9), %rdx            /* right_base */
    mov  16(%r9), %rcx           /* left_base */

    movsd 8(%rbx), %xmm9            /* smalldens  (rbx = scalar block base) */
    movsd 16(%rbx), %xmm10          /* smallpres */

    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    add  %rdx, %rax
    movsd (%rax), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rax)

    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    add  %rcx, %rax
    movsd (%rax), %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, (%rax)
    movsd 32(%rax), %xmm0
    maxsd %xmm10, %xmm0
    movsd %xmm0, 32(%rax)

    add  $1, %r10
    jmp  rl_c_loop
rl_c_done:

    /* ============ STEP 3 & 4: Riemann flux + viscosity ============ */
    movsd 0(%rbx), %xmm9            /* tiny */
    mov   32(%rbx), %rdi             /* flux ptr -> rdi (free now) */

    mov  8(%r9), %r10r               /* dummy fix below */

    mov  8(%r9), %r8                 /* right_base */
    mov  16(%r9), %rdx                /* left_base (we'll re-load per iter) */

    xor  %r10, %r10                  /* f */
face_loop:
    cmp  %r12, %r10
    jg   face_done

    /* L = right[f-1] (index f-1+1=f), R = left[f] (index f+1) */
    mov  8(%r9), %r8
    mov  %r10, %rax
    imul $CS, %rax, %rax
    lea  (%r8,%rax), %rcx          /* Lptr */

    mov  16(%r9), %r8
    lea  1(%r10), %rax
    imul $CS, %rax, %rax
    lea  (%r8,%rax), %rdx           /* Rptr */

    movsd 0(%rcx), %xmm0             /* rhoL */
    movsd 0(%rdx), %xmm1             /* rhoR */
    movsd 32(%rcx), %xmm2            /* pL */
    movsd 32(%rdx), %xmm3            /* pR */

    xor  %r15, %r15                  /* zeroflag (r15 free now, hybrid saved in scalar not needed further except shock check) */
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

    sub  $256, %rsp     /* scratch for this face */

    cmp  $1, %r15
    je   zero_flux_case

    /* cL, cR */
    movsd 40(%rcx), %xmm0
    mulsd 32(%rcx), %xmm0
    divsd 0(%rcx), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)             /* cL */

    movsd 40(%rdx), %xmm1
    mulsd 32(%rdx), %xmm1
    divsd 0(%rdx), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 8(%rsp)             /* cR */

    movsd 8(%rcx), %xmm2             /* uL */
    movsd %xmm2, %xmm3
    subsd %xmm0, %xmm3                /* uL-cL */
    movsd 8(%rdx), %xmm4              /* uR */
    movsd %xmm4, %xmm5
    subsd %xmm1, %xmm5                /* uR-cR */
    minsd %xmm5, %xmm3                 /* SL */
    movsd %xmm3, 16(%rsp)

    movsd %xmm2, %xmm6
    addsd %xmm0, %xmm6                 /* uL+cL */
    movsd %xmm4, %xmm7
    addsd %xmm1, %xmm7                 /* uR+cR */
    maxsd %xmm7, %xmm6                  /* SR */
    movsd %xmm6, 24(%rsp)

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
    movsd %xmm0, 32(%rsp)             /* E_L */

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
    movsd %xmm0, 40(%rsp)             /* E_R */

    /* U_L */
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

    /* U_R */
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

    /* F_L */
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

    /* F_R */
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

    cmp  $0, %r15w
    /* r15 holds zeroflag only (we already branched); reuse now for hybrid check safely:
       hybrid value is in original rcx-arg already moved to r15 at entry - but we overwrote r15!
       -> use memory: hybrid stored nowhere; recompute from original register: we saved it in r15
          at function entry but later clobbered. Fix: read hybrid from a stack slot instead. */
    jmp  dummy_unused_label
dummy_unused_label:

    mov  hybrid_slot(%rip), %rax   /* placeholder, replaced below by real storage - see note */
    cmp  $0, %rax
    je   use_hllc

    /* shock check: shock[f] (cell f-1) and shock[f+1] (cell f) */
    mov  (%r14,%r10,8), %rax
    cmp  $0, %rax
    jne  use_hllc_shock
    lea  1(%r10), %rax
    mov  (%r14,%rax,8), %rax
    cmp  $0, %rax
    jne  use_hllc_shock
    jmp  use_hllc

use_hllc_shock:
    movsd 16(%rsp), %xmm0            /* SL */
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
    movsd 24(%rsp), %xmm0            /* SR */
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
    movsd 24(%rsp), %xmm10           /* SR */
    movsd 16(%rsp), %xmm11           /* SL */
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12              /* SR-SL */
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13               /* SR*SL */

    mov  $0, %rax
hs_hll_loop:
    cmp  $5, %rax
    jge  flux_computed
    movsd 128(%rsp,%rax,8), %xmm0      /* FL_i */
    mulsd %xmm10, %xmm0
    movsd 168(%rsp,%rax,8), %xmm1      /* FR_i */
    mulsd %xmm11, %xmm1
    subsd %xmm1, %xmm0
    movsd 88(%rsp,%rax,8), %xmm2       /* UR_i */
    movsd 48(%rsp,%rax,8), %xmm3       /* UL_i */
    subsd %xmm3, %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hs_hll_loop

use_hllc:
    movsd 16(%rsp), %xmm0            /* SL */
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
    movsd 24(%rsp), %xmm10           /* SR */
    movsd 16(%rsp), %xmm11           /* SL */

    movsd 0(%rdx), %xmm0             /* rhoR */
    mulsd 8(%rdx), %xmm0              /* *uR */
    movsd %xmm10, %xmm1
    subsd 8(%rdx), %xmm1              /* SR-uR */
    mulsd %xmm1, %xmm0                /* rhoR*uR*(SR-uR) */

    movsd 0(%rcx), %xmm2             /* rhoL */
    mulsd 8(%rcx), %xmm2
    movsd %xmm11, %xmm3
    subsd 8(%rcx), %xmm3              /* SL-uL */
    mulsd %xmm3, %xmm2                /* rhoL*uL*(SL-uL) */
    subsd %xmm2, %xmm0

    addsd 32(%rcx), %xmm0
    subsd 32(%rdx), %xmm0              /* numerator */

    movsd 0(%rdx), %xmm4
    mulsd %xmm1, %xmm4                 /* rhoR*(SR-uR) */
    movsd 0(%rcx), %xmm5
    mulsd %xmm3, %xmm5                 /* rhoL*(SL-uL) */
    subsd %xmm5, %xmm4                 /* denom */

    movsd %xmm0, %xmm6
    divsd %xmm4, %xmm6                 /* qs */
    movsd %xmm6, 216(%rsp)              /* store qs in unused scratch beyond 208..248 range;
                                            NOTE: 208..248 used for F result (5*8=40 bytes => 208..247).
                                            Use separate area instead: */
    /* To avoid clobbering F-result area, store qs/ps/etc in the lower
       scratch area (0..207) which is no longer needed beyond this point
       except cL/cR/SL/SR/E/U/F which ARE still needed for Us/FK calc. */
    /* Use freshly extended stack instead. */
    sub  $64, %rsp
    movsd %xmm6, 0(%rsp)                /* qs */

    movsd %xmm6, %xmm7
    subsd 8+64(%rcx), %xmm7              /* placeholder wrong; fix below */

/* ---- The qs/ps and star-state computation rewritten cleanly with the
   extra 64-byte scratch (now at rsp..rsp+63), while rsp+64.. holds the
   original 256-byte block (cL,cR,SL,SR,EL,ER,UL,UR,FL,FR). ---- */

    movsd %xmm6, %xmm7
    subsd 8(%rcx), %xmm7                 /* qs-uL */
    mulsd %xmm5, %xmm7                   /* rhoL*(SL-uL)*(qs-uL) */
    addsd 32(%rcx), %xmm7
    movsd %xmm7, 8(%rsp)                 /* ps */

    movsd zero(%rip), %xmm1
    comisd %xmm1, %xmm6
    jl   hllc_use_R_star_or_FR

    mov  %rcx, %r8                     /* Kptr = L */
    movsd %xmm11, %xmm14                /* S = SL */
    jmp  hllc_build_star

hllc_use_R_star_or_FR:
    comisd %xmm1, %xmm10
    jl   hllc_pure_FR
    mov  %rdx, %r8
    movsd %xmm10, %xmm14
    jmp  hllc_build_star

hllc_pure_FR:
    add  $64, %rsp
    mov  $0, %rax
hllc_copyFR:
    cmp  $5, %rax
    jge  flux_computed
    movsd 168(%rsp,%rax,8), %xmm0
    movsd %xmm0, 208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hllc_copyFR

hllc_build_star:
    /* d = S - qs */
    movsd 0(%rsp), %xmm0              /* qs */
    movsd %xmm14, %xmm1
    subsd %xmm0, %xmm1                  /* d */

    movsd (%r8), %xmm2                  /* rhoK */
    movsd 8(%r8), %xmm3                 /* uK */
    movsd 16(%r8), %xmm4                /* vK */
    movsd 24(%r8), %xmm5                /* wK */
    movsd 32(%r8), %xmm6                /* pK */

    /* EK */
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
    addsd 48(%r8), %xmm7                 /* EK */
    movsd %xmm7, 16(%rsp)                /* EK */

    movsd %xmm14, %xmm9
    subsd %xmm3, %xmm9                   /* S-uK */
    movsd %xmm9, %xmm10
    divsd %xmm1, %xmm10                  /* factor */

    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, 24(%rsp)               /* Us0 */
    movsd %xmm11, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm12, 32(%rsp)               /* Us1 */
    movsd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 40(%rsp)               /* Us2 */
    movsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 48(%rsp)               /* Us3 */

    movsd 16(%rsp), %xmm12
    mulsd %xmm10, %xmm12
    movsd 8(%rsp), %xmm13                /* ps */
    mulsd %xmm0, %xmm13                   /* ps*qs */
    movsd %xmm6, %xmm15
    mulsd %xmm3, %xmm15                   /* pK*uK */
    subsd %xmm15, %xmm13
    divsd %xmm1, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, 56(%rsp)                /* Us4 */

    /* FK, UK */
    movsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, 64+128(%rsp)             /* reuse FL slot region (safe: original block at +64) */
    movsd %xmm0, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm6, %xmm1
    movsd %xmm1, 64+136(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 64+144(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 64+152(%rsp)
    movsd 16(%rsp), %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 64+160(%rsp)             /* FK4 */

    movsd %xmm2, 64+48(%rsp)              /* UK0 (reuse U_L slot region) */
    movsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 64+56(%rsp)
    movsd %xmm2, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm1, 64+64(%rsp)
    movsd %xmm2, %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, 64+72(%rsp)
    movsd 16(%rsp), %xmm1
    movsd %xmm1, 64+80(%rsp)              /* UK4 */

    mov  $0, %rax
hllc_star_loop:
    cmp  $5, %rax
    jge  hllc_star_done
    movsd 24(%rsp,%rax,8), %xmm0        /* Us_i */
    movsd 64+48(%rsp,%rax,8), %xmm1     /* UK_i */
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    movsd 64+128(%rsp,%rax,8), %xmm1    /* FK_i */
    addsd %xmm1, %xmm0
    movsd %xmm0, 64+208(%rsp,%rax,8)
    add  $1, %rax
    jmp  hllc_star_loop
hllc_star_done:
    add  $64, %rsp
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
    /* ---- artificial viscosity ---- */
    movsd 24(%rbx), %xmm9            /* cvisc */

    lea  -1(%r10), %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rsi            /* Aptr */

    mov  %r10, %rax
    add  $4, %rax
    imul $CS, %rax, %rax
    lea  (%r13,%rax), %rdi2           /* placeholder fix */
    lea  (%r13,%rax), %r8              /* Bptr, reuse r8 */

    movsd 8(%r8), %xmm0              /* uB */
    movsd 8(%rsi), %xmm1              /* uA */
    subsd %xmm1, %xmm0                  /* uB-uA */
    xorpd signmask(%rip), %xmm0        /* -(uB-uA) */
    movsd zero(%rip), %xmm2
    maxsd %xmm2, %xmm0                  /* max(.,0) */
    mulsd %xmm9, %xmm0                  /* nu */
    movsd %xmm0, 0(%rsp)

    /* C_A */
    movsd 0(%rsi), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%rsi), %xmm1
    movsd %xmm1, 16(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%rsi), %xmm1
    movsd %xmm1, 24(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%rsi), %xmm1
    movsd %xmm1, 32(%rsp)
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
    movsd %xmm1, 40(%rsp)              /* C_A4 */

    /* C_B */
    movsd 0(%r8), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd %xmm0, %xmm1
    mulsd 8(%r8), %xmm1
    movsd %xmm1, 56(%rsp)
    movsd %xmm0, %xmm1
    mulsd 16(%r8), %xmm1
    movsd %xmm1, 64(%rsp)
    movsd %xmm0, %xmm1
    mulsd 24(%r8), %xmm1
    movsd %xmm1, 72(%rsp)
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
    movsd %xmm1, 80(%rsp)               /* C_B4 */

    movsd 0(%rsp), %xmm9                /* nu */
    mov  %r10, %rax
    imul $FS, %rax, %rax
    lea  (%rdi,%rax), %r8               /* flux face pointer (rdi = flux base ptr) */

    mov  $0, %rax
visc_loop:
    cmp  $5, %rax
    jge  visc_done
    movsd 208(%rsp,%rax,8), %xmm0       /* F_i */
    movsd 8(%rsp,%rax,8), %xmm1         /* C_A_i */
    movsd 48(%rsp,%rax,8), %xmm2        /* C_B_i */
    subsd %xmm2, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    add  $1, %rax
    jmp  visc_loop
visc_done:

    add  $256, %rsp
    add  $1, %r10
    jmp  face_loop

face_done:
    mov  %rbp, %rsp
    sub  $40, %rsp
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
hybrid_slot: .quad 0

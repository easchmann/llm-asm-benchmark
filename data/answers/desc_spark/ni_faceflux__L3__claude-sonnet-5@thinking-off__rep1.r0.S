/* ni_faceflux.S
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

.text
.globl ni_faceflux
.type ni_faceflux,@function

/* Stack frame offsets from rbp (after push rbp; push callee-saved; sub rsp,FRAME) */
/* We store args and locals below rbp in a fixed frame. */

.equ F_n,         -8
.equ F_q,         -16
.equ F_shock,     -24
.equ F_hybrid,    -32
.equ F_tiny,      -40
.equ F_smalldens, -48
.equ F_smallpres, -56
.equ F_cvisc,     -64
.equ F_flux,      -72
.equ F_zptr,      -80    /* malloc-free: pointer into stack-allocated buffer */
.equ F_Lptr,      -88
.equ F_Rptr,      -96
.equ F_c,         -104
.equ F_f,         -112
.equ F_savedsp,   -120

/* We will use alloca-style: compute buffer sizes at runtime and carve
 * out of the stack after the fixed frame. */

ni_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi   /* keep stack 16-aligned bookkeeping; will adjust frame size */

    /* allocate fixed frame of 128 bytes below rbp for locals (F_* offsets) */
    sub $128, %rsp

    /* store integer/pointer args */
    mov %rdi, F_n(%rbp)
    mov %rsi, F_q(%rbp)
    mov %rdx, F_shock(%rbp)
    mov %rcx, F_hybrid(%rbp)
    mov %r8,  F_flux(%rbp)

    /* store float args (xmm0..xmm3) */
    movsd %xmm0, F_tiny(%rbp)
    movsd %xmm1, F_smalldens(%rbp)
    movsd %xmm2, F_smallpres(%rbp)
    movsd %xmm3, F_cvisc(%rbp)

    /* n+2 doubles for z (flatten coeff), index c from -1..n -> store at zptr + (c+1)*8 */
    /* n+2 cells for L and R states, 7 doubles each, index c from -1..n -> at base + (c+1)*56 */

    mov F_n(%rbp), %rax
    add $2, %rax            /* n+2 */
    mov %rax, %rbx           /* rbx = n+2 (count) */

    /* size for z: (n+2)*8 */
    mov %rbx, %r10
    imul $8, %r10, %r10
    /* size for L,R: (n+2)*56 each */
    mov %rbx, %r11
    imul $56, %r11, %r11

    /* total = z + L + R, round up to 16 */
    mov %r10, %r12
    add %r11, %r12
    add %r11, %r12
    add $16, %r12
    and $-16, %r12

    sub %r12, %rsp
    /* ensure still aligned: rsp was 16-aligned before this sub if frame sizes work out;
       we don't rely on strict alignment for correctness of scalar SSE2 movsd (no alignment requirement) */

    mov %rsp, %rax
    mov %rax, F_zptr(%rbp)
    add %r10, %rax
    mov %rax, F_Lptr(%rbp)
    add %r11, %rax
    mov %rax, F_Rptr(%rbp)

    /* ---------- Step 1: compute flatten coefficients z[c] for c = -1..n ---------- */
    mov $-1, %r15             /* r15 = c */
flatten_loop:
    mov F_n(%rbp), %rax
    cmp %rax, %r15
    jg flatten_done

    mov F_q(%rbp), %rbx       /* q base */

    /* addr of cell c-1 pressure: q + 56*((c-1)+3) + 32 (pressure is field index 4: 0 dens,1 u,2 v,3 w,4 p,5 gam,6 e) */
    lea -1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r8             /* r8 = addr cell c-1 */

    lea 1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r9             /* r9 = addr cell c+1 */

    lea -2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r10            /* addr cell c-2 */

    lea 2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r11            /* addr cell c+2 */

    lea 0(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r14            /* addr cell c */

    /* d = |p(c+1) - p(c-1)| */
    movsd 32(%r9), %xmm0
    subsd 32(%r8), %xmm0
    movapd %xmm0, %xmm10      /* xmm10 = d (signed) */
    andpd  absmask(%rip), %xmm0   /* xmm0 = |d| */

    /* denom = |p(c+2)-p(c-2)|, clamp to >=1e-99 */
    movsd 32(%r11), %xmm1
    subsd 32(%r10), %xmm1
    andpd absmask(%rip), %xmm1
    movsd c_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    /* b = d/denom */
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3        /* xmm3 = b */

    /* z = d / (gamma(c) * p(c)) */
    movsd 40(%r14), %xmm4     /* gamma at offset 5*8=40 */
    mulsd 32(%r14), %xmm4     /* gamma*p(c) */
    movapd %xmm0, %xmm5
    divsd %xmm4, %xmm5        /* xmm5 = z */

    /* compare u(c+1) < u(c) : u is field 1, offset 8 */
    movsd 8(%r9), %xmm6
    movsd 8(%r14), %xmm7
    comisd %xmm7, %xmm6
    jae flatten_coef_one

    /* coefficient = min(1, max(clamp((0.85-b)/0.10,0,1), clamp((0.75-z)/0.50, ?,1))) */
    /* compute t1 = (0.85 - b)/0.10, clamp 0..1 */
    movsd c_085(%rip), %xmm8
    subsd %xmm3, %xmm8
    mulsd c_10(%rip), %xmm8    /* * (1/0.10) = *10 */
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm8
    movsd c_1(%rip), %xmm9
    minsd %xmm9, %xmm8        /* xmm8 = t1 clamped 0..1 */

    /* compute t2 = (0.75 - z)/0.50, capped at 1 (only upper cap per spec) */
    movsd c_075(%rip), %xmm9
    subsd %xmm5, %xmm9
    mulsd c_2(%rip), %xmm9     /* *(1/0.50) = *2 */
    movsd c_1(%rip), %xmm10b_unused
    /* cap at 1 only (no lower clamp specified) */
    movsd c_1(%rip), %xmm11
    minsd %xmm11, %xmm9       /* xmm9 = t2 capped at 1 */

    /* result = max(t1, t2), then cap at 1 (t1 already <=1, t2 already <=1, so max<=1) */
    maxsd %xmm9, %xmm8
    movsd %xmm8, %xmm0
    jmp flatten_store

flatten_coef_one:
    movsd c_1(%rip), %xmm0

flatten_store:
    mov F_zptr(%rbp), %rax
    lea 1(%r15), %rcx
    imul $8, %rcx, %rcx
    movsd %xmm0, (%rax,%rcx)

    inc %r15
    jmp flatten_loop
flatten_done:

    /* ---------- Step 2: reconstruction for c = -1..n, each of 7 vars ---------- */
    mov $-1, %r15
recon_loop:
    mov F_n(%rbp), %rax
    cmp %rax, %r15
    jg recon_done

    mov F_q(%rbp), %rbx

    /* addresses of cells c-2,c-1,c,c+1,c+2 */
    lea -2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r8             /* addr s0 cell */
    lea -1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r9             /* s1 */
    lea 0(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r10            /* s2 */
    lea 1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r11            /* s3 */
    lea 2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r13            /* s4 */

    /* get flatten coeff for this c */
    mov F_zptr(%rbp), %rax
    lea 1(%r15), %rcx
    imul $8, %rcx, %rcx
    movsd (%rax,%rcx), %xmm15  /* coefficient, keep in xmm15 across var loop */

    /* L and R destination addresses */
    mov F_Lptr(%rbp), %r12
    lea 1(%r15), %rcx
    imul $56, %rcx, %rcx
    add %rcx, %r12             /* L dest base */

    mov F_Rptr(%rbp), %r14
    lea 1(%r15), %rcx
    imul $56, %rcx, %rcx
    add %rcx, %r14             /* R dest base */

    xor %rcx, %rcx             /* var index 0..6 */
var_loop:
    cmp $7, %rcx
    jge recon_vars_done

    mov %rcx, %rax
    imul $8, %rax, %rax        /* byte offset of this field within a cell */

    movsd (%r8,%rax), %xmm0    /* s0 */
    movsd (%r9,%rax), %xmm1    /* s1 */
    movsd (%r10,%rax), %xmm2   /* s2 */
    movsd (%r11,%rax), %xmm3   /* s3 */
    movsd (%r13,%rax), %xmm4   /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd %xmm0, %xmm5
    movsd c_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5          /* xmm5 = s0-2s1+s2 */
    mulsd %xmm5, %xmm5          /* squared */
    mulsd c_1312(%rip), %xmm5

    movapd %xmm0, %xmm6
    movsd c_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd c_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6          /* s0-4s1+3s2 */
    mulsd %xmm6, %xmm6
    mulsd c_14(%rip), %xmm6
    addsd %xmm6, %xmm5          /* xmm5 = b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd %xmm1, %xmm6
    movsd c_2(%rip), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6          /* s1-2s2+s3 */
    mulsd %xmm6, %xmm6
    mulsd c_1312(%rip), %xmm6

    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7          /* s1-s3 */
    mulsd %xmm7, %xmm7
    mulsd c_14(%rip), %xmm7
    addsd %xmm7, %xmm6          /* xmm6 = b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movapd %xmm2, %xmm7
    movsd c_2(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7          /* s2-2s3+s4 */
    mulsd %xmm7, %xmm7
    mulsd c_1312(%rip), %xmm7

    movsd c_3(%rip), %xmm8
    mulsd %xmm2, %xmm8
    movsd c_4(%rip), %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8          /* 3s2-4s3+s4 */
    mulsd %xmm8, %xmm8
    mulsd c_14(%rip), %xmm8
    addsd %xmm8, %xmm7          /* xmm7 = b3 */

    /* tau = |b1 - b3| */
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd absmask(%rip), %xmm8  /* xmm8 = tau */

    /* c1 = 1 + tau/(b1+eps) */
    movapd %xmm5, %xmm9
    addsd c_1em36(%rip), %xmm9
    movapd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd c_1(%rip), %xmm10     /* xmm10 = c1 */

    /* c2 = 1 + tau/(b2+eps) */
    movapd %xmm6, %xmm9
    addsd c_1em36(%rip), %xmm9
    movapd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd c_1(%rip), %xmm11     /* xmm11 = c2 */

    /* c3 = 1 + tau/(b3+eps) */
    movapd %xmm7, %xmm9
    addsd c_1em36(%rip), %xmm9
    movapd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd c_1(%rip), %xmm12     /* xmm12 = c3 */

    /* ---- Right face value ---- */
    /* w1 = 0.1*c1, w2=0.6*c2, w3=0.3*c3; normalize */
    movapd %xmm10, %xmm13
    mulsd c_01(%rip), %xmm13    /* w1 */
    movapd %xmm11, %xmm14
    mulsd c_06(%rip), %xmm14    /* w2 */
    movapd %xmm12, %xmm9
    mulsd c_03(%rip), %xmm9     /* w3 */

    movapd %xmm13, %xmm0b_sum_unused   /* placeholder not used */

    /* sum weights */
    movapd %xmm13, %xmm1b
    addsd %xmm14, %xmm1b
    addsd %xmm9, %xmm1b         /* xmm1b = wsum */

    /* r1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd (%r8,%rax), %xmm0     /* s0 reload */
    movsd c_2(%rip), %xmm2b
    mulsd %xmm0, %xmm2b
    movsd (%r9,%rax), %xmm3b    /* s1 */
    movsd c_7(%rip), %xmm4b
    mulsd %xmm3b, %xmm4b
    subsd %xmm4b, %xmm2b
    movsd (%r10,%rax), %xmm5b   /* s2 */
    movsd c_11(%rip), %xmm6b
    mulsd %xmm5b, %xmm6b
    addsd %xmm6b, %xmm2b
    mulsd c_1_6(%rip), %xmm2b   /* xmm2b = r1 */

    /* r2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd (%r11,%rax), %xmm7b   /* s3 */
    movapd %xmm3b, %xmm8b
    xorpd signmask(%rip), %xmm8b /* -s1 */
    movsd c_5(%rip), %xmm9b
    mulsd %xmm5b, %xmm9b
    addsd %xmm9b, %xmm8b
    movsd c_2(%rip), %xmm10b
    mulsd %xmm7b, %xmm10b
    addsd %xmm10b, %xmm8b
    mulsd c_1_6(%rip), %xmm8b   /* xmm8b = r2 */

    /* r3 = (2 s2 + 5 s3 - s4)/6 */
    movsd (%r13,%rax), %xmm11b  /* s4 */
    movsd c_2(%rip), %xmm12b
    mulsd %xmm5b, %xmm12b
    movsd c_5(%rip), %xmm13b
    mulsd %xmm7b, %xmm13b
    addsd %xmm13b, %xmm12b
    subsd %xmm11b, %xmm12b
    mulsd c_1_6(%rip), %xmm12b  /* xmm12b = r3 */

    /* right = (w1*r1 + w2*r2 + w3*r3)/wsum */
    mulsd %xmm2b, %xmm13        /* w1*r1 */
    mulsd %xmm8b, %xmm14        /* w2*r2 */
    mulsd %xmm12b, %xmm9        /* w3*r3 */
    addsd %xmm14, %xmm13
    addsd %xmm9, %xmm13
    divsd %xmm1b, %xmm13        /* xmm13 = right_raw */

    /* mix: right = coef*right_raw + (1-coef)*s2 */
    movapd %xmm15, %xmm0b2
    mulsd %xmm13, %xmm0b2
    movsd c_1(%rip), %xmm1b2
    subsd %xmm15, %xmm1b2
    mulsd %xmm5b, %xmm1b2
    addsd %xmm1b2, %xmm0b2       /* xmm0b2 = right mixed */

    /* ---- Left face value ---- */
    movapd %xmm10, %xmm2c
    mulsd c_03(%rip), %xmm2c    /* w1l = 0.3*c1 */
    movapd %xmm11, %xmm3c
    mulsd c_06(%rip), %xmm3c    /* w2l = 0.6*c2 */
    movapd %xmm12, %xmm4c
    mulsd c_01(%rip), %xmm4c    /* w3l = 0.1*c3 */

    movapd %xmm2c, %xmm5c
    addsd %xmm3c, %xmm5c
    addsd %xmm4c, %xmm5c        /* wsum_l */

    /* l1 = (-s0 + 5 s1 + 2 s2)/6 */
    movapd %xmm0, %xmm6c
    xorpd signmask(%rip), %xmm6c /* -s0 */
    movsd c_5(%rip), %xmm7c
    mulsd %xmm3b, %xmm7c
    addsd %xmm7c, %xmm6c
    movsd c_2(%rip), %xmm8c
    mulsd %xmm5b, %xmm8c
    addsd %xmm8c, %xmm6c
    mulsd c_1_6(%rip), %xmm6c   /* l1 */

    /* l2 = (2 s1 + 5 s2 - s3)/6 */
    movsd c_2(%rip), %xmm9c
    mulsd %xmm3b, %xmm9c
    movsd c_5(%rip), %xmm10c
    mulsd %xmm5b, %xmm10c
    addsd %xmm10c, %xmm9c
    subsd %xmm7b, %xmm9c
    mulsd c_1_6(%rip), %xmm9c   /* l2 */

    /* l3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd c_11(%rip), %xmm11c
    mulsd %xmm5b, %xmm11c
    movsd c_7(%rip), %xmm12c
    mulsd %xmm7b, %xmm12c
    subsd %xmm12c, %xmm11c
    movsd c_2(%rip), %xmm13c
    mulsd %xmm11b, %xmm13c
    addsd %xmm13c, %xmm11c
    mulsd c_1_6(%rip), %xmm11c  /* l3 */

    mulsd %xmm6c, %xmm2c
    mulsd %xmm9c, %xmm3c
    mulsd %xmm11c, %xmm4c
    addsd %xmm3c, %xmm2c
    addsd %xmm4c, %xmm2c
    divsd %xmm5c, %xmm2c        /* left_raw */

    movapd %xmm15, %xmm3d
    mulsd %xmm2c, %xmm3d
    movsd c_1(%rip), %xmm4d
    subsd %xmm15, %xmm4d
    mulsd %xmm5b, %xmm4d
    addsd %xmm4d, %xmm3d         /* xmm3d = left mixed */

    /* monotonic check: (right - s2)*(s2-left) <= 0 => both = s2 */
    movapd %xmm0b2, %xmm5d
    subsd %xmm5b, %xmm5d         /* right - s2 */
    movapd %xmm5b, %xmm6d
    subsd %xmm3d, %xmm6d         /* s2 - left */
    mulsd %xmm6d, %xmm5d         /* product */
    xorpd %xmm7d, %xmm7d
    comisd %xmm7d, %xmm5d
    ja mono_ok
    movapd %xmm5b, %xmm0b2
    movapd %xmm5b, %xmm3d
mono_ok:

    /* if var index == 0 (density): clamp >= smalldens */
    cmp $0, %rcx
    jne skip_dens_clamp
    movsd F_smalldens(%rbp), %xmm8d
    maxsd %xmm8d, %xmm0b2
    maxsd %xmm8d, %xmm3d
skip_dens_clamp:
    /* if var index == 4 (pressure): clamp >= smallpres */
    cmp $4, %rcx
    jne skip_pres_clamp
    movsd F_smallpres(%rbp), %xmm9d
    maxsd %xmm9d, %xmm0b2
    maxsd %xmm9d, %xmm3d
skip_pres_clamp:

    /* store into R[c] and L[c] at this field offset */
    movsd %xmm0b2, (%r14,%rax)
    movsd %xmm3d, (%r12,%rax)

    inc %rcx
    jmp var_loop

recon_vars_done:
    inc %r15
    jmp recon_loop
recon_done:

    /* ---------- Step 3 + 4: compute flux for each face f = 0..n ---------- */
    xor %r15, %r15              /* f */
face_loop:
    mov F_n(%rbp), %rax
    cmp %rax, %r15
    jg face_done

    /* left state = R[f-1], right state = L[f] */
    mov F_Rptr(%rbp), %r12
    mov %r15, %rcx               /* idx for f-1 is (f-1)+1 = f */
    imul $56, %rcx, %rcx
    add %rcx, %r12                /* r12 = addr of R-state for cell f-1 */

    mov F_Lptr(%rbp), %r13
    lea 1(%r15), %rcx            /* idx for cell f is f+1 */
    imul $56, %rcx, %rcx
    add %rcx, %r13                /* r13 = addr of L-state for cell f */

    mov F_flux(%rbp), %r14
    mov %r15, %rcx
    imul $40, %rcx, %rcx          /* 5 doubles * 8 bytes = 40 */
    add %rcx, %r14                /* r14 = flux dest for face f */

    /* load left state fields: rho,u,v,w,p,gamma,e */
    movsd 0(%r12), %xmm0   /* rhoL */
    movsd 8(%r12), %xmm1   /* uL */
    movsd 16(%r12), %xmm2  /* vL */
    movsd 24(%r12), %xmm3  /* wL */
    movsd 32(%r12), %xmm4  /* pL */
    movsd 40(%r12), %xmm5  /* gammaL */
    movsd 48(%r12), %xmm6  /* eL (internal energy per volume) */

    movsd 0(%r13), %xmm7   /* rhoR */
    movsd 8(%r13), %xmm8   /* uR */
    movsd 16(%r13), %xmm9  /* vR */
    movsd 24(%r13), %xmm10 /* wR */
    movsd 32(%r13), %xmm11 /* pR */
    movsd 40(%r13), %xmm12 /* gammaR */
    movsd 48(%r13), %xmm13 /* eR */

    /* check min(rhoL,rhoR,pL,pR) < tiny */
    movapd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    movsd F_tiny(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jae riemann_ok

    /* flux is zero for the Riemann part */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)
    jmp viscosity_part

riemann_ok:
    /* spill all needed left/right state scalars to stack temp area for reuse
       (we'll use a dedicated small scratch block below current rsp - use red zone? no, allocate) */
    sub $400, %rsp
    /* layout (offsets from new rsp):
       0: rhoL 8:uL 16:vL 24:wL 32:pL 40:gammaL 48:eL
       56: rhoR 64:uR 72:vR 80:wR 88:pR 96:gammaR 104:eR
       112: csL 120: csR
       128: SL 136: SR
       144: conL[5] (40 bytes) -> 144..184
       184: conR[5] -> 184..224
       224: fluxL[5] -> 224..264
       264: fluxR[5] -> 264..304
    */
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    movsd %xmm7, 56(%rsp)
    movsd %xmm8, 64(%rsp)
    movsd %xmm9, 72(%rsp)
    movsd %xmm10, 80(%rsp)
    movsd %xmm11, 88(%rsp)
    movsd %xmm12, 96(%rsp)
    movsd %xmm13, 104(%rsp)

    /* csL = sqrt(gammaL*pL/rhoL) */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)
    /* csR */
    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)

    /* SL = min(uL-csL, uR-csR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)
    /* SR = max(uL+csL, uR+csR) */
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)

    /* conL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, 0.5*rhoL*(uL^2+vL^2+wL^2)+eL) */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 0(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)
    movsd 0(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)
    movsd 0(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)
    movsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 0(%rsp), %xmm1
    mulsd c_half(%rip), %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 176(%rsp)

    /* conR */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 192(%rsp)
    movsd 56(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 200(%rsp)
    movsd 56(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)
    movsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 56(%rsp), %xmm1
    mulsd c_half(%rip), %xmm1
    addsd 104(%rsp), %xmm1
    movsd %xmm1, 216(%rsp)

    /* fluxL = conL * uL, with px += pL, energy = (conL[4]+pL)*uL */
    movsd 8(%rsp), %xmm15       /* uL */
    movsd 144(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 152(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 160(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 240(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 176(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 256(%rsp)

    /* fluxR */
    movsd 64(%rsp), %xmm15      /* uR */
    movsd 184(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 192(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 200(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 208(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 216(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 296(%rsp)

    /* determine shock flag use: hybrid && (shock[f-1+1] || shock[f+1]) = shock index f or f+1 */
    mov F_hybrid(%rbp), %rax
    test %rax, %rax
    jz use_hllc

    mov F_shock(%rbp), %rbx
    mov %r15, %rax               /* shock[f] corresponds to cell f-1 -> index (f-1)+1=f */
    mov (%rbx,%rax,8), %rcx
    lea 1(%r15), %rax
    mov (%rbx,%rax,8), %rdx
    or %rdx, %rcx
    test %rcx, %rcx
    jz use_hllc

    /* HLL path */
    movsd 128(%rsp), %xmm0       /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja hll_left
    movsd 136(%rsp), %xmm0       /* SR */
    comisd %xmm1, %xmm0
    jb hll_right

    /* HLL mixed: (SR*fL - SL*fR + SR*SL*(conR-conL))/(SR-SL) */
    movsd 136(%rsp), %xmm13      /* SR */
    movsd 128(%rsp), %xmm14      /* SL */
    movapd %xmm13, %xmm15
    subsd %xmm14, %xmm15          /* SR-SL */
    xor %rcx, %rcx
hll_mix_loop:
    cmp $5, %rcx
    jge hll_mix_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 224(%rsp,%rax), %xmm0   /* fL */
    mulsd %xmm13, %xmm0
    movsd 264(%rsp,%rax), %xmm1   /* fR */
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd 184(%rsp,%rax), %xmm2   /* conR */
    movsd 144(%rsp,%rax), %xmm3   /* conL */
    subsd %xmm3, %xmm2
    mulsd %xmm13, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm15, %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hll_mix_loop
hll_mix_done:
    jmp riemann_done

hll_left:
    mov $0, %rcx
hll_left_loop:
    cmp $5, %rcx
    jge riemann_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 224(%rsp,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hll_left_loop

hll_right:
    mov $0, %rcx
hll_right_loop:
    cmp $5, %rcx
    jge riemann_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 264(%rsp,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hll_right_loop

use_hllc:
    movsd 128(%rsp), %xmm0        /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae hllc_left_pure           /* SL >= 0 */
    movsd 136(%rsp), %xmm0        /* SR */
    comisd %xmm1, %xmm0
    jb hllc_right_pure            /* SR < 0 */

    /* compute mL,mR,qs,ps */
    movsd 128(%rsp), %xmm0         /* SL */
    subsd 8(%rsp), %xmm0            /* SL - uL */
    mulsd 0(%rsp), %xmm0            /* mL = rhoL*(SL-uL) */
    movsd %xmm0, 304(%rsp)

    movsd 136(%rsp), %xmm1          /* SR */
    subsd 64(%rsp), %xmm1           /* SR - uR */
    mulsd 56(%rsp), %xmm1           /* mR */
    movsd %xmm1, 312(%rsp)

    /* qs = (mR*uR - mL*uL + pL - pR)/(mR-mL) */
    movsd 312(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2            /* mR*uR */
    movsd 304(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3             /* mL*uL */
    subsd %xmm3, %xmm2
    addsd 32(%rsp), %xmm2            /* +pL */
    subsd 88(%rsp), %xmm2            /* -pR */
    movsd 312(%rsp), %xmm4
    subsd 304(%rsp), %xmm4           /* mR-mL */
    divsd %xmm4, %xmm2               /* qs */
    movsd %xmm2, 320(%rsp)

    /* ps = mL*(qs-uL) + pL */
    movsd 320(%rsp), %xmm5
    subsd 8(%rsp), %xmm5
    mulsd 304(%rsp), %xmm5
    addsd 32(%rsp), %xmm5
    movsd %xmm5, 328(%rsp)

    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm2              /* qs vs 0 */
    jae hllc_use_left
    jmp hllc_use_right

hllc_use_left:
    /* S = SL, side = left: rho=rhoL,u=uL,v=vL,w=wL,p=pL,con=conL,flux=fluxL */
    movsd 128(%rsp), %xmm0           /* S */
    movsd %xmm0, 336(%rsp)
    /* k = S - u */
    movsd 336(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    movsd %xmm1, 344(%rsp)           /* k */
    /* d = S - qs */
    movsd 336(%rsp), %xmm2
    subsd 320(%rsp), %xmm2
    movsd %xmm2, 352(%rsp)           /* d */

    movsd 0(%rsp), %xmm3             /* rho */
    movsd 344(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    divsd 352(%rsp), %xmm4
    movsd %xmm4, 360(%rsp)           /* rho*k/d = star density */

    movsd 360(%rsp), %xmm5
    mulsd 320(%rsp), %xmm5
    movsd %xmm5, 368(%rsp)           /* star momx = rho*k/d*qs */

    movsd 360(%rsp), %xmm6
    mulsd 16(%rsp), %xmm6            /* v */
    movsd %xmm6, 376(%rsp)

    movsd 360(%rsp), %xmm7
    mulsd 24(%rsp), %xmm7            /* w */
    movsd %xmm7, 384(%rsp)

    /* star energy = (energy*k + ps*qs - p*u)/d  ; energy=conL[4] */
    movsd 176(%rsp), %xmm8
    mulsd 344(%rsp), %xmm8
    movsd 328(%rsp), %xmm9
    mulsd 320(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd 32(%rsp), %xmm10
    mulsd 8(%rsp), %xmm10
    subsd %xmm10, %xmm8
    divsd 352(%rsp), %xmm8
    movsd %xmm8, 392(%rsp)

    /* flux = fluxL + S*(star - conL) */
    xor %rcx, %rcx
hllc_left_fin_loop:
    cmp $5, %rcx
    jge hllc_fin_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 360(%rsp,%rax), %xmm0     /* star[idx] (360,368,376,384,392 contig) */
    movsd 144(%rsp,%rax), %xmm1     /* conL[idx] */
    subsd %xmm1, %xmm0
    mulsd 336(%rsp), %xmm0          /* * S */
    movsd 224(%rsp,%rax), %xmm2     /* fluxL */
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hllc_left_fin_loop
hllc_fin_done:
    jmp riemann_done

hllc_use_right:
    movsd 136(%rsp), %xmm0           /* S = SR */
    movsd %xmm0, 336(%rsp)
    movsd 336(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    movsd %xmm1, 344(%rsp)           /* k */
    movsd 336(%rsp), %xmm2
    subsd 320(%rsp), %xmm2
    movsd %xmm2, 352(%rsp)           /* d */

    movsd 56(%rsp), %xmm3
    movsd 344(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    divsd 352(%rsp), %xmm4
    movsd %xmm4, 360(%rsp)

    movsd 360(%rsp), %xmm5
    mulsd 320(%rsp), %xmm5
    movsd %xmm5, 368(%rsp)

    movsd 360(%rsp), %xmm6
    mulsd 72(%rsp), %xmm6
    movsd %xmm6, 376(%rsp)

    movsd 360(%rsp), %xmm7
    mulsd 80(%rsp), %xmm7
    movsd %xmm7, 384(%rsp)

    movsd 216(%rsp), %xmm8
    mulsd 344(%rsp), %xmm8
    movsd 328(%rsp), %xmm9
    mulsd 320(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd 88(%rsp), %xmm10
    mulsd 64(%rsp), %xmm10
    subsd %xmm10, %xmm8
    divsd 352(%rsp), %xmm8
    movsd %xmm8, 392(%rsp)

    xor %rcx, %rcx
hllc_right_fin_loop:
    cmp $5, %rcx
    jge hllc_fin_done2
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 360(%rsp,%rax), %xmm0
    movsd 184(%rsp,%rax), %xmm1       /* conR */
    subsd %xmm1, %xmm0
    mulsd 336(%rsp), %xmm0
    movsd 264(%rsp,%rax), %xmm2       /* fluxR */
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hllc_right_fin_loop
hllc_fin_done2:
    jmp riemann_done

hllc_left_pure:
    xor %rcx, %rcx
hllc_left_pure_loop:
    cmp $5, %rcx
    jge riemann_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 224(%rsp,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hllc_left_pure_loop

hllc_right_pure:
    xor %rcx, %rcx
hllc_right_pure_loop:
    cmp $5, %rcx
    jge riemann_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 264(%rsp,%rax), %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hllc_right_pure_loop

riemann_done:
    add $400, %rsp

viscosity_part:
    movsd F_cvisc(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je face_next

    /* cell A = f-1, cell B = f, using q directly */
    mov F_q(%rbp), %rbx
    lea -1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r8               /* addr A */

    mov %r15, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r9                /* addr B */

    movsd 8(%r8), %xmm2          /* uA */
    movsd 8(%r9), %xmm3          /* uB */
    movapd %xmm2, %xmm4
    subsd %xmm3, %xmm4           /* uA-uB */
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4           /* max(uA-uB,0) */
    movsd F_cvisc(%rbp), %xmm6
    mulsd %xmm4, %xmm6           /* nu */

    /* conA, conB: (rho, rho*u, rho*v, rho*w, rho*(u^2+v^2+w^2)/2 + e) */
    movsd 0(%r8), %xmm7          /* rhoA */
    movsd 8(%r8), %xmm8          /* uA */
    movsd 16(%r8), %xmm9         /* vA */
    movsd 24(%r8), %xmm10        /* wA */
    movsd 48(%r8), %xmm11        /* eA */

    movsd 0(%r9), %xmm12         /* rhoB */
    movsd 8(%r9), %xmm13         /* uB */
    movsd 16(%r9), %xmm14        /* vB */
    movsd 24(%r9), %xmm15        /* wB */
    movsd 48(%r9), %xmm1         /* eB */

    /* comp 0: rho */
    movapd %xmm7, %xmm2
    subsd %xmm12, %xmm2
    mulsd %xmm6, %xmm2
    movsd 0(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 0(%r14)

    /* comp1: rho*u */
    movapd %xmm7, %xmm2
    mulsd %xmm8, %xmm2
    movapd %xmm12, %xmm3
    mulsd %xmm13, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 8(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%r14)

    /* comp2: rho*v */
    movapd %xmm7, %xmm2
    mulsd %xmm9, %xmm2
    movapd %xmm12, %xmm3
    mulsd %xmm14, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 16(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%r14)

    /* comp3: rho*w */
    movapd %xmm7, %xmm2
    mulsd %xmm10, %xmm2
    movapd %xmm12, %xmm3
    mulsd %xmm15, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 24(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%r14)

    /* comp4: rho*(u^2+v^2+w^2)/2 + e, for A and B */
    movapd %xmm8, %xmm2
    mulsd %xmm2, %xmm2
    movapd %xmm9, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movapd %xmm10, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm7, %xmm2
    mulsd c_half(%rip), %xmm2
    addsd %xmm11, %xmm2          /* EA */

    movapd %xmm13, %xmm3
    mulsd %xmm3, %xmm3
    movapd %xmm14, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movapd %xmm15, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm12, %xmm3
    mulsd c_half(%rip), %xmm3
    addsd %xmm1, %xmm3           /* EB */

    subsd %xmm3, %xmm2           /* EA-EB */
    mulsd %xmm6, %xmm2
    movsd 32(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 32(%r14)

face_next:
    inc %r15
    jmp face_loop
face_done:

    /* restore rsp to just above the z/L/R buffer and frame */
    mov %rbp, %rsp
    sub $128, %rsp
    /* undo the extra push %rdi we did for alignment bookkeeping */
    add $128, %rsp
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 16
absmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
signmask:     .quad 0x8000000000000000, 0x8000000000000000
.align 8
c_1:          .double 1.0
c_2:          .double 2.0
c_3:          .double 3.0
c_4:          .double 4.0
c_5:          .double 5.0
c_7:          .double 7.0
c_11:         .double 11.0
c_10:         .double 10.0
c_01:         .double 0.1
c_03:         .double 0.3
c_06:         .double 0.6
c_085:        .double 0.85
c_075:        .double 0.75
c_half:       .double 0.5
c_1_6:        .double 0.16666666666666666
c_1312:       .double 1.0833333333333333
c_14:         .double 0.25
c_1em36:      .double 1e-36
c_1e99:       .double 1e-99

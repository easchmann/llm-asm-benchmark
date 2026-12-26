/* ni_faceflux.S
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 */

.text
.globl ni_faceflux
.type ni_faceflux,@function

/* Frame layout (relative to rbp, after push rbp; mov rsp,rbp):
 * rbp-8   : n
 * rbp-16  : q
 * rbp-24  : shock
 * rbp-32  : hybrid
 * rbp-40  : tiny
 * rbp-48  : smalldens
 * rbp-56  : smallpres
 * rbp-64  : cvisc
 * rbp-72  : flux
 * rbp-80  : zptr   (flatten coeffs array, n+2 doubles)
 * rbp-88  : Lptr   (n+2 cells * 56 bytes)
 * rbp-96  : Rptr   (n+2 cells * 56 bytes)
 * rbp-104 : scratch base pointer (persistent, 256 bytes used in recon)
 * rbp-112 : saved original rsp before dynamic alloc (for cleanup convenience; not needed since we use rbp to restore)
 */

.equ F_n,         -8
.equ F_q,         -16
.equ F_shock,     -24
.equ F_hybrid,    -32
.equ F_tiny,      -40
.equ F_smalldens, -48
.equ F_smallpres, -56
.equ F_cvisc,     -64
.equ F_flux,      -72
.equ F_zptr,      -80
.equ F_Lptr,      -88
.equ F_Rptr,      -96
.equ F_scratch,   -104

.equ S_s0,   0
.equ S_s1,   8
.equ S_s2,   16
.equ S_s3,   24
.equ S_s4,   32
.equ S_r1,   40
.equ S_r2,   48
.equ S_r3,   56
.equ S_l1,   64
.equ S_l2,   72
.equ S_l3,   80
.equ S_w1,   88
.equ S_w2,   96
.equ S_w3,   104
.equ S_wsum, 112
.equ S_coef, 120
.equ S_tmp1, 128
.equ S_tmp2, 136

ni_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    /* stack is 16-byte aligned at entry (rsp after call); we pushed rbp(8)+5*8=48 => 56 bytes pushed total incl rbp = 8+48=56, not multiple of 16.
       We'll force alignment explicitly below before using movaps-free code; we only use movsd/scalar ops so alignment of rsp doesn't matter for correctness of our own stores, but the call convention requires rsp%16==0 at call sites - we don't call anything, so it's fine. */

    mov %rdi, F_n(%rbp)
    mov %rsi, F_q(%rbp)
    mov %rdx, F_shock(%rbp)
    mov %rcx, F_hybrid(%rbp)
    mov %r8,  F_flux(%rbp)

    movsd %xmm0, F_tiny(%rbp)
    movsd %xmm1, F_smalldens(%rbp)
    movsd %xmm2, F_smallpres(%rbp)
    movsd %xmm3, F_cvisc(%rbp)

    /* compute sizes */
    mov F_n(%rbp), %rax
    add $2, %rax
    mov %rax, %rbx          /* rbx = n+2 */

    mov %rbx, %r10
    imul $8, %r10, %r10      /* r10 = (n+2)*8  : zptr size */
    mov %rbx, %r11
    imul $56, %r11, %r11     /* r11 = (n+2)*56 : Lptr/Rptr size each */

    /* total = r10 + r11 + r11 + 256 (scratch) + padding, aligned to 16 */
    mov %r10, %r12
    add %r11, %r12
    add %r11, %r12
    add $256, %r12
    add $16, %r12
    and $-16, %r12

    sub %r12, %rsp

    mov %rsp, %rax
    mov %rax, F_zptr(%rbp)
    add %r10, %rax
    mov %rax, F_Lptr(%rbp)
    add %r11, %rax
    mov %rax, F_Rptr(%rbp)
    add %r11, %rax
    mov %rax, F_scratch(%rbp)   /* scratch base, 256 bytes reserved */

    /* ---------- Step 1: flatten coefficients ---------- */
    mov $-1, %r15
flatten_loop:
    mov F_n(%rbp), %rax
    cmp %rax, %r15
    jg flatten_done

    mov F_q(%rbp), %rbx

    lea -1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r8

    lea 1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r9

    lea -2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r10

    lea 2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r11

    lea 0(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r14

    movsd 32(%r9), %xmm0
    subsd 32(%r8), %xmm0
    andpd absmask(%rip), %xmm0

    movsd 32(%r11), %xmm1
    subsd 32(%r10), %xmm1
    andpd absmask(%rip), %xmm1
    movsd c_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3        /* b */

    movsd 40(%r14), %xmm4
    mulsd 32(%r14), %xmm4
    movapd %xmm0, %xmm5
    divsd %xmm4, %xmm5        /* z */

    movsd 8(%r9), %xmm6
    movsd 8(%r14), %xmm7
    comisd %xmm7, %xmm6
    jae flatten_coef_one

    movsd c_085(%rip), %xmm8
    subsd %xmm3, %xmm8
    mulsd c_10(%rip), %xmm8
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm8
    movsd c_1(%rip), %xmm9
    minsd %xmm9, %xmm8

    movsd c_075(%rip), %xmm9
    subsd %xmm5, %xmm9
    mulsd c_2(%rip), %xmm9
    movsd c_1(%rip), %xmm11
    minsd %xmm11, %xmm9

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

    /* ---------- Step 2: reconstruction ---------- */
    mov $-1, %r15
recon_loop:
    mov F_n(%rbp), %rax
    cmp %rax, %r15
    jg recon_done

    mov F_q(%rbp), %rbx

    lea -2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r8

    lea -1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r9

    lea 0(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r10

    lea 1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r11

    lea 2(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %rbx    /* s4 addr */

    mov F_zptr(%rbp), %rax
    lea 1(%r15), %rcx
    imul $8, %rcx, %rcx
    movsd (%rax,%rcx), %xmm15   /* flatten coefficient */

    mov F_Lptr(%rbp), %r12
    lea 1(%r15), %rcx
    imul $56, %rcx, %rcx
    add %rcx, %r12

    mov F_Rptr(%rbp), %r14
    lea 1(%r15), %rcx
    imul $56, %rcx, %rcx
    add %rcx, %r14

    mov F_scratch(%rbp), %r13

    xor %rcx, %rcx
var_loop:
    cmp $7, %rcx
    jge recon_vars_done

    mov %rcx, %rax
    imul $8, %rax, %rax

    movsd (%r8,%rax), %xmm0
    movsd (%r9,%rax), %xmm1
    movsd (%r10,%rax), %xmm2
    movsd (%r11,%rax), %xmm3
    movsd (%rbx,%rax), %xmm4

    movsd %xmm0, S_s0(%r13)
    movsd %xmm1, S_s1(%r13)
    movsd %xmm2, S_s2(%r13)
    movsd %xmm3, S_s3(%r13)
    movsd %xmm4, S_s4(%r13)

    /* b1 */
    movapd %xmm0, %xmm5
    movsd c_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c_1312(%rip), %xmm5

    movapd %xmm0, %xmm6
    movsd c_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd c_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c_14(%rip), %xmm6
    addsd %xmm6, %xmm5          /* b1 in xmm5 */
    movsd %xmm5, S_tmp1(%r13)

    /* b2 */
    movapd %xmm1, %xmm6
    movsd c_2(%rip), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c_1312(%rip), %xmm6

    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c_14(%rip), %xmm7
    addsd %xmm7, %xmm6          /* b2 in xmm6 */
    movsd %xmm6, S_tmp2(%r13)

    /* b3 */
    movapd %xmm2, %xmm7
    movsd c_2(%rip), %xmm8
    mulsd %xmm3, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c_1312(%rip), %xmm7

    movsd c_3(%rip), %xmm8
    mulsd %xmm2, %xmm8
    movsd c_4(%rip), %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd c_14(%rip), %xmm8
    addsd %xmm8, %xmm7          /* b3 in xmm7 */

    movsd S_tmp1(%r13), %xmm5   /* b1 */
    movsd S_tmp2(%r13), %xmm6   /* b2 */

    /* tau = |b1-b3| */
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd absmask(%rip), %xmm8  /* tau */

    /* c1 */
    movapd %xmm5, %xmm9
    addsd c_1em36(%rip), %xmm9
    movapd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd c_1(%rip), %xmm10      /* c1 */

    /* c2 */
    movapd %xmm6, %xmm9
    addsd c_1em36(%rip), %xmm9
    movapd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd c_1(%rip), %xmm11      /* c2 */

    /* c3 */
    movapd %xmm7, %xmm9
    addsd c_1em36(%rip), %xmm9
    movapd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd c_1(%rip), %xmm12      /* c3 */

    /* weights for right: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3 */
    movapd %xmm10, %xmm0
    mulsd c_01(%rip), %xmm0
    movsd %xmm0, S_w1(%r13)
    movapd %xmm11, %xmm0
    mulsd c_06(%rip), %xmm0
    movsd %xmm0, S_w2(%r13)
    movapd %xmm12, %xmm0
    mulsd c_03(%rip), %xmm0
    movsd %xmm0, S_w3(%r13)

    movsd S_w1(%r13), %xmm0
    addsd S_w2(%r13), %xmm0
    addsd S_w3(%r13), %xmm0
    movsd %xmm0, S_wsum(%r13)

    /* r1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd S_s0(%r13), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd S_s1(%r13), %xmm1
    mulsd c_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd S_s2(%r13), %xmm1
    mulsd c_11(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, S_r1(%r13)

    /* r2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd S_s1(%r13), %xmm0
    xorpd signmask(%rip), %xmm0
    movsd S_s2(%r13), %xmm1
    mulsd c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd S_s3(%r13), %xmm1
    mulsd c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, S_r2(%r13)

    /* r3 = (2 s2 + 5 s3 - s4)/6 */
    movsd S_s2(%r13), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd S_s3(%r13), %xmm1
    mulsd c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd S_s4(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, S_r3(%r13)

    /* right_raw */
    movsd S_w1(%r13), %xmm0
    mulsd S_r1(%r13), %xmm0
    movsd S_w2(%r13), %xmm1
    mulsd S_r2(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd S_w3(%r13), %xmm1
    mulsd S_r3(%r13), %xmm1
    addsd %xmm1, %xmm0
    divsd S_wsum(%r13), %xmm0

    movapd %xmm15, %xmm1
    mulsd %xmm0, %xmm1
    movsd c_1(%rip), %xmm2
    subsd %xmm15, %xmm2
    mulsd S_s2(%r13), %xmm2
    addsd %xmm2, %xmm1           /* right mixed */
    movsd %xmm1, S_tmp1(%r13)

    /* left weights: w1l=0.3*c1,w2l=0.6*c2,w3l=0.1*c3 */
    movapd %xmm10, %xmm0
    mulsd c_03(%rip), %xmm0
    movsd %xmm0, S_w1(%r13)
    movapd %xmm11, %xmm0
    mulsd c_06(%rip), %xmm0
    movsd %xmm0, S_w2(%r13)
    movapd %xmm12, %xmm0
    mulsd c_01(%rip), %xmm0
    movsd %xmm0, S_w3(%r13)

    movsd S_w1(%r13), %xmm0
    addsd S_w2(%r13), %xmm0
    addsd S_w3(%r13), %xmm0
    movsd %xmm0, S_wsum(%r13)

    /* l1 = (-s0 + 5 s1 + 2 s2)/6 */
    movsd S_s0(%r13), %xmm0
    xorpd signmask(%rip), %xmm0
    movsd S_s1(%r13), %xmm1
    mulsd c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd S_s2(%r13), %xmm1
    mulsd c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, S_l1(%r13)

    /* l2 = (2 s1 + 5 s2 - s3)/6 */
    movsd S_s1(%r13), %xmm0
    mulsd c_2(%rip), %xmm0
    movsd S_s2(%r13), %xmm1
    mulsd c_5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd S_s3(%r13), %xmm1
    subsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, S_l2(%r13)

    /* l3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd S_s2(%r13), %xmm0
    mulsd c_11(%rip), %xmm0
    movsd S_s3(%r13), %xmm1
    mulsd c_7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd S_s4(%r13), %xmm1
    mulsd c_2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c_1_6(%rip), %xmm0
    movsd %xmm0, S_l3(%r13)

    /* left_raw */
    movsd S_w1(%r13), %xmm0
    mulsd S_l1(%r13), %xmm0
    movsd S_w2(%r13), %xmm1
    mulsd S_l2(%r13), %xmm1
    addsd %xmm1, %xmm0
    movsd S_w3(%r13), %xmm1
    mulsd S_l3(%r13), %xmm1
    addsd %xmm1, %xmm0
    divsd S_wsum(%r13), %xmm0

    movapd %xmm15, %xmm1
    mulsd %xmm0, %xmm1
    movsd c_1(%rip), %xmm2
    subsd %xmm15, %xmm2
    mulsd S_s2(%r13), %xmm2
    addsd %xmm2, %xmm1            /* left mixed */
    movsd %xmm1, S_tmp2(%r13)

    /* monotonic check */
    movsd S_tmp1(%r13), %xmm0     /* right */
    movsd S_s2(%r13), %xmm1
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2            /* right - s2 */
    movapd %xmm1, %xmm3
    subsd S_tmp2(%r13), %xmm3     /* s2 - left */
    mulsd %xmm3, %xmm2
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm2
    ja mono_ok
    movsd %xmm1, S_tmp1(%r13)
    movsd %xmm1, S_tmp2(%r13)
mono_ok:
    movsd S_tmp1(%r13), %xmm0     /* right */
    movsd S_tmp2(%r13), %xmm1     /* left */

    cmp $0, %rcx
    jne skip_dens_clamp
    movsd F_smalldens(%rbp), %xmm2
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
skip_dens_clamp:
    cmp $4, %rcx
    jne skip_pres_clamp
    movsd F_smallpres(%rbp), %xmm2
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
skip_pres_clamp:

    movsd %xmm0, (%r14,%rax)
    movsd %xmm1, (%r12,%rax)

    inc %rcx
    jmp var_loop

recon_vars_done:
    inc %r15
    jmp recon_loop
recon_done:

    /* ---------- Step 3+4: faces ---------- */
    xor %r15, %r15
face_loop:
    mov F_n(%rbp), %rax
    cmp %rax, %r15
    jg face_done

    mov F_Rptr(%rbp), %r12
    mov %r15, %rcx
    imul $56, %rcx, %rcx
    add %rcx, %r12

    mov F_Lptr(%rbp), %r13
    lea 1(%r15), %rcx
    imul $56, %rcx, %rcx
    add %rcx, %r13

    mov F_flux(%rbp), %r14
    mov %r15, %rcx
    imul $40, %rcx, %rcx
    add %rcx, %r14

    movsd 0(%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    movsd 24(%r12), %xmm3
    movsd 32(%r12), %xmm4
    movsd 40(%r12), %xmm5
    movsd 48(%r12), %xmm6

    movsd 0(%r13), %xmm7
    movsd 8(%r13), %xmm8
    movsd 16(%r13), %xmm9
    movsd 24(%r13), %xmm10
    movsd 32(%r13), %xmm11
    movsd 40(%r13), %xmm12
    movsd 48(%r13), %xmm13

    movapd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    movsd F_tiny(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jae riemann_ok

    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)
    jmp viscosity_part

riemann_ok:
    sub $400, %rsp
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

    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)

    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)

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

    movsd 8(%rsp), %xmm15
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

    movsd 64(%rsp), %xmm15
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

    mov F_hybrid(%rbp), %rax
    test %rax, %rax
    jz use_hllc

    mov F_shock(%rbp), %rbx
    mov %r15, %rax
    mov (%rbx,%rax,8), %rcx
    lea 1(%r15), %rax
    mov (%rbx,%rax,8), %rdx
    or %rdx, %rcx
    test %rcx, %rcx
    jz use_hllc

    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja hll_left
    movsd 136(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb hll_right

    movsd 136(%rsp), %xmm13
    movsd 128(%rsp), %xmm14
    movapd %xmm13, %xmm15
    subsd %xmm14, %xmm15
    xor %rcx, %rcx
hll_mix_loop:
    cmp $5, %rcx
    jge hll_mix_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 224(%rsp,%rax), %xmm0
    mulsd %xmm13, %xmm0
    movsd 264(%rsp,%rax), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd 184(%rsp,%rax), %xmm2
    movsd 144(%rsp,%rax), %xmm3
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
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae hllc_left_pure
    movsd 136(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb hllc_right_pure

    movsd 128(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd 0(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)

    movsd 136(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    mulsd 56(%rsp), %xmm1
    movsd %xmm1, 312(%rsp)

    movsd 312(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd 304(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    addsd 32(%rsp), %xmm2
    subsd 88(%rsp), %xmm2
    movsd 312(%rsp), %xmm4
    subsd 304(%rsp), %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, 320(%rsp)

    movsd 320(%rsp), %xmm5
    subsd 8(%rsp), %xmm5
    mulsd 304(%rsp), %xmm5
    addsd 32(%rsp), %xmm5
    movsd %xmm5, 328(%rsp)

    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm2
    jae hllc_use_left
    jmp hllc_use_right

hllc_use_left:
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 336(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    movsd %xmm1, 344(%rsp)
    movsd 336(%rsp), %xmm2
    subsd 320(%rsp), %xmm2
    movsd %xmm2, 352(%rsp)

    movsd 0(%rsp), %xmm3
    movsd 344(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    divsd 352(%rsp), %xmm4
    movsd %xmm4, 360(%rsp)

    movsd 360(%rsp), %xmm5
    mulsd 320(%rsp), %xmm5
    movsd %xmm5, 368(%rsp)

    movsd 360(%rsp), %xmm6
    mulsd 16(%rsp), %xmm6
    movsd %xmm6, 376(%rsp)

    movsd 360(%rsp), %xmm7
    mulsd 24(%rsp), %xmm7
    movsd %xmm7, 384(%rsp)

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

    xor %rcx, %rcx
hllc_left_fin_loop:
    cmp $5, %rcx
    jge hllc_fin_done
    mov %rcx, %rax
    imul $8, %rax, %rax
    movsd 360(%rsp,%rax), %xmm0
    movsd 144(%rsp,%rax), %xmm1
    subsd %xmm1, %xmm0
    mulsd 336(%rsp), %xmm0
    movsd 224(%rsp,%rax), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rax)
    inc %rcx
    jmp hllc_left_fin_loop
hllc_fin_done:
    jmp riemann_done

hllc_use_right:
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 336(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    movsd %xmm1, 344(%rsp)
    movsd 336(%rsp), %xmm2
    subsd 320(%rsp), %xmm2
    movsd %xmm2, 352(%rsp)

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
    movsd 184(%rsp,%rax), %xmm1
    subsd %xmm1, %xmm0
    mulsd 336(%rsp), %xmm0
    movsd 264(%rsp,%rax), %xmm2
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

    mov F_q(%rbp), %rbx
    lea -1(%r15), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r8

    mov %r15, %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %rbx, %rax
    mov %rax, %r9

    movsd 8(%r8), %xmm2
    movsd 8(%r9), %xmm3
    movapd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    movsd F_cvisc(%rbp), %xmm6
    mulsd %xmm4, %xmm6

    movsd 0(%r8), %xmm7
    movsd 8(%r8), %xmm8
    movsd 16(%r8), %xmm9
    movsd 24(%r8), %xmm10
    movsd 48(%r8), %xmm11

    movsd 0(%r9), %xmm12
    movsd 8(%r9), %xmm13
    movsd 16(%r9), %xmm14
    movsd 24(%r9), %xmm15
    movsd 48(%r9), %xmm1

    movapd %xmm7, %xmm2
    subsd %xmm12, %xmm2
    mulsd %xmm6, %xmm2
    movsd 0(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 0(%r14)

    movapd %xmm7, %xmm2
    mulsd %xmm8, %xmm2
    movapd %xmm12, %xmm3
    mulsd %xmm13, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 8(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%r14)

    movapd %xmm7, %xmm2
    mulsd %xmm9, %xmm2
    movapd %xmm12, %xmm3
    mulsd %xmm14, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 16(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%r14)

    movapd %xmm7, %xmm2
    mulsd %xmm10, %xmm2
    movapd %xmm12, %xmm3
    mulsd %xmm15, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 24(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%r14)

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
    addsd %xmm11, %xmm2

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
    addsd %xmm1, %xmm3

    subsd %xmm3, %xmm2
    mulsd %xmm6, %xmm2
    movsd 32(%r14), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 32(%r14)

face_next:
    inc %r15
    jmp face_loop
face_done:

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

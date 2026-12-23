/* spark_faceflux - x86-64 AVX implementation
 * GNU assembler, AT&T syntax, System V ABI, no AVX-512, no calls.
 */
    .section .rodata
    .p2align 3
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0
.LC_half:
    .double 0.5
.LC_qt:
    .double 0.25
.LC_six:
    .double 6.0
.LC_1312:
    .double 1.0833333333333333
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_pt1:
    .double 0.1
.LC_pt3:
    .double 0.3
.LC_pt6:
    .double 0.6
.LC_1e99:
    .double 1e-99
.LC_1e36:
    .double 1e-36
.LC_abs:
    .quad 0x7fffffffffffffff

    .section .text
    .p2align 4
    .globl spark_faceflux
    .type spark_faceflux, @function

    .equ a_n, -48
    .equ a_q, -56
    .equ a_shock, -64
    .equ a_hyb, -72
    .equ a_flux, -80
    .equ a_tiny, -88
    .equ a_smd, -96
    .equ a_smp, -104
    .equ a_cvisc, -112

    .equ B1o, -120
    .equ B2o, -128
    .equ B3o, -136
    .equ c1o, -152
    .equ c2o, -160
    .equ c3o, -168
    .equ w1r, -176
    .equ w2o, -184
    .equ w3r, -192
    .equ w1l, -200
    .equ w3l, -208
    .equ dr6, -216
    .equ dl6, -224
    .equ rvo, -232

spark_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $576, %rsp

    mov  %rdi, a_n(%rbp)
    mov  %rsi, a_q(%rbp)
    mov  %rdx, a_shock(%rbp)
    mov  %rcx, a_hyb(%rbp)
    mov  %r8, a_flux(%rbp)
    vmovsd %xmm0, a_tiny(%rbp)
    vmovsd %xmm1, a_smd(%rbp)
    vmovsd %xmm2, a_smp(%rbp)
    vmovsd %xmm3, a_cvisc(%rbp)

    /* workspace: n+2 coefficients, n+2 right-face states (7 doubles each),
       n+2 left-face states (7 doubles each) */
    mov  a_n(%rbp), %rax
    add  $2, %rax
    mov  %rax, %r11
    imul $120, %rax, %rax
    sub  %rax, %rsp
    mov  %rsp, %r12
    mov  %r11, %rax
    shl  $3, %rax
    lea  (%r12,%rax,1), %r13
    imul $7, %rax, %rax
    lea  (%r13,%rax,1), %r14
    lea  -440(%rbp), %r15

/* =================================================================
   Phase 1: flattening coefficients for cells c = -1..n (slot k = c+1)
   ================================================================= */
    mov  a_q(%rbp), %rbx
    lea  112(%rbx), %r10
    xor  %ecx, %ecx
.Lp0_cell:
    mov  %r10, %r9
    vmovsd .LC_one(%rip), %xmm6
    mov  $3, %r8d
.Lp0_j:
    /* d = |p(j+1) - p(j-1)| */
    vmovsd 88(%r9), %xmm0
    vsubsd -24(%r9), %xmm0, %xmm0
    vandpd .LC_abs(%rip), %xmm0, %xmm0
    /* beta = d / max(|p(j+2)-p(j-2)|, 1e-99) */
    vmovsd 144(%r9), %xmm2
    vsubsd -80(%r9), %xmm2, %xmm2
    vandpd .LC_abs(%rip), %xmm2, %xmm2
    vmaxsd .LC_1e99(%rip), %xmm2, %xmm2
    vdivsd %xmm2, %xmm0, %xmm1
    /* z = d / (gamma_j * p_j) */
    vmovsd 40(%r9), %xmm3
    vmulsd 32(%r9), %xmm3, %xmm3
    vdivsd %xmm3, %xmm0, %xmm3
    /* compare u(j+1) with u(j-1) */
    vmovsd 64(%r9), %xmm4
    vcomisd -48(%r9), %xmm4
    jae  .Lp0_one
    /* term1 = clamp((0.85 - beta)/0.1, 0..1) */
    vmovsd .LC_085(%rip), %xmm4
    vsubsd %xmm1, %xmm4, %xmm4
    vdivsd .LC_pt1(%rip), %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4
    vmovsd .LC_one(%rip), %xmm5
    vminsd %xmm5, %xmm4, %xmm4
    /* term2 = min((0.75 - z)/0.5, 1) */
    vmovsd .LC_075(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5
    vdivsd .LC_half(%rip), %xmm5, %xmm5
    vminsd .LC_one(%rip), %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4
    vminsd %xmm4, %xmm6, %xmm6
.Lp0_one:
    add  $56, %r9
    dec  %r8d
    jnz  .Lp0_j
    vmovsd %xmm6, (%r12,%rcx,8)
    add  $56, %r10
    inc  %rcx
    cmp  %r11, %rcx
    jb   .Lp0_cell

/* =================================================================
   Phase 2: WENO reconstruction with flattening, monotonicity, floors
   ================================================================= */
    mov  a_n(%rbp), %rax
    add  $2, %rax
    mov  %rax, %r8
    lea  56(%rbx), %rsi
    mov  %r13, %r9
    mov  %r14, %r11
    xor  %edi, %edi
.Lp1_cel:
    xor  %eax, %eax
.Lp1_var:
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd 56(%rsi,%rax,8), %xmm1
    vmovsd 112(%rsi,%rax,8), %xmm2
    vmovsd 168(%rsi,%rax,8), %xmm3
    vmovsd 224(%rsi,%rax,8), %xmm4
    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    vaddsd %xmm2, %xmm0, %xmm5
    vaddsd %xmm1, %xmm1, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm0, %xmm6, %xmm6
    vaddsd %xmm1, %xmm1, %xmm7
    vaddsd %xmm7, %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd .LC_1312(%rip), %xmm5, %xmm5
    vmulsd .LC_qt(%rip), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, B1o(%rbp)
    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    vaddsd %xmm3, %xmm1, %xmm5
    vaddsd %xmm2, %xmm2, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vsubsd %xmm3, %xmm1, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd .LC_1312(%rip), %xmm5, %xmm5
    vmulsd .LC_qt(%rip), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, B2o(%rbp)
    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    vaddsd %xmm4, %xmm2, %xmm5
    vaddsd %xmm3, %xmm3, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm4, %xmm6, %xmm6
    vaddsd %xmm3, %xmm3, %xmm7
    vaddsd %xmm7, %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd .LC_1312(%rip), %xmm5, %xmm5
    vmulsd .LC_qt(%rip), %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, B3o(%rbp)
    /* tau and c1..c3 */
    vmovsd B1o(%rbp), %xmm5
    vsubsd B3o(%rbp), %xmm5, %xmm5
    vandpd .LC_abs(%rip), %xmm5, %xmm5
    vmovsd B1o(%rbp), %xmm6
    vaddsd .LC_1e36(%rip), %xmm6, %xmm6
    vdivsd %xmm6, %xmm5, %xmm7
    vaddsd .LC_one(%rip), %xmm7, %xmm7
    vmovsd %xmm7, c1o(%rbp)
    vmovsd B2o(%rbp), %xmm6
    vaddsd .LC_1e36(%rip), %xmm6, %xmm6
    vdivsd %xmm6, %xmm5, %xmm7
    vaddsd .LC_one(%rip), %xmm7, %xmm7
    vmovsd %xmm7, c2o(%rbp)
    vmovsd B3o(%rbp), %xmm6
    vaddsd .LC_1e36(%rip), %xmm6, %xmm6
    vdivsd %xmm6, %xmm5, %xmm7
    vaddsd .LC_one(%rip), %xmm7, %xmm7
    vmovsd %xmm7, c3o(%rbp)
    /* weights (right: 0.1<c1>, 0.6<c2>, 0.3<c3>; left: 0.3<c1>, 0.6<c2>, 0.1<c3>) */
    vmovsd c1o(%rbp), %xmm5
    vmulsd .LC_pt1(%rip), %xmm5, %xmm5
    vmovsd %xmm5, w1r(%rbp)
    vmovsd c1o(%rbp), %xmm5
    vmulsd .LC_pt3(%rip), %xmm5, %xmm5
    vmovsd %xmm5, w1l(%rbp)
    vmovsd c2o(%rbp), %xmm5
    vmulsd .LC_pt6(%rip), %xmm5, %xmm5
    vmovsd %xmm5, w2o(%rbp)
    vmovsd c3o(%rbp), %xmm5
    vmulsd .LC_pt3(%rip), %xmm5, %xmm5
    vmovsd %xmm5, w3r(%rbp)
    vmovsd c3o(%rbp), %xmm5
    vmulsd .LC_pt1(%rip), %xmm5, %xmm5
    vmovsd %xmm5, w3l(%rbp)
    vmovsd w1r(%rbp), %xmm5
    vaddsd w2o(%rbp), %xmm5, %xmm5
    vaddsd w3r(%rbp), %xmm5, %xmm5
    vmulsd .LC_six(%rip), %xmm5, %xmm5
    vmovsd %xmm5, dr6(%rbp)
    vmovsd w1l(%rbp), %xmm5
    vaddsd w2o(%rbp), %xmm5, %xmm5
    vaddsd w3l(%rbp), %xmm5, %xmm5
    vmulsd .LC_six(%rip), %xmm5, %xmm5
    vmovsd %xmm5, dl6(%rbp)
    /* ---- right-face value ---- */
    vxorpd %xmm8, %xmm8, %xmm8
    /* P1 = 2 s0 - 7 s1 + 11 s2 */
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm1, %xmm1, %xmm7
    vaddsd %xmm1, %xmm7, %xmm7
    vaddsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm1, %xmm7, %xmm7
    vaddsd %xmm0, %xmm0, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vsubsd %xmm7, %xmm5, %xmm5
    vmulsd w1r(%rbp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8
    /* P2 = -s1 + 5 s2 + 2 s3 */
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm3, %xmm3, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vsubsd %xmm1, %xmm6, %xmm5
    vmulsd w2o(%rbp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8
    /* P3 = 2 s2 + 5 s3 - s4 */
    vaddsd %xmm3, %xmm3, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm2, %xmm2, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vsubsd %xmm4, %xmm6, %xmm5
    vmulsd w3r(%rbp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8
    vdivsd dr6(%rbp), %xmm8, %xmm8
    /* flatten with coefficient of cell c */
    vmovsd (%r12,%rdi,8), %xmm6
    vmovsd .LC_one(%rip), %xmm7
    vsubsd %xmm6, %xmm7, %xmm7
    vmulsd %xmm6, %xmm8, %xmm8
    vmulsd %xmm2, %xmm7, %xmm7
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, rvo(%rbp)
    /* ---- left-face value ---- */
    vxorpd %xmm8, %xmm8, %xmm8
    /* Q1 = -s0 + 5 s1 + 2 s2 */
    vaddsd %xmm1, %xmm1, %xmm6
    vaddsd %xmm1, %xmm6, %xmm6
    vaddsd %xmm1, %xmm6, %xmm6
    vaddsd %xmm1, %xmm6, %xmm6
    vaddsd %xmm2, %xmm2, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vsubsd %xmm0, %xmm6, %xmm5
    vmulsd w1l(%rbp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8
    /* Q2 = 2 s1 + 5 s2 - s3 */
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm1, %xmm1, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vsubsd %xmm3, %xmm6, %xmm5
    vmulsd w2o(%rbp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8
    /* Q3 = 11 s2 - 7 s3 + 2 s4 */
    vaddsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6
    vaddsd %xmm3, %xmm3, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vaddsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vsubsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm4, %xmm4, %xmm7
    vaddsd %xmm7, %xmm6, %xmm5
    vmulsd w3l(%rbp), %xmm5, %xmm5
    vaddsd %xmm5, %xmm8, %xmm8
    vdivsd dl6(%rbp), %xmm8, %xmm8
    /* flatten with coefficient of cell c */
    vmovsd (%r12,%rdi,8), %xmm6
    vmovsd .LC_one(%rip), %xmm7
    vsubsd %xmm6, %xmm7, %xmm7
    vmulsd %xmm6, %xmm8, %xmm8
    vmulsd %xmm2, %xmm7, %xmm7
    vaddsd %xmm7, %xmm8, %xmm8
    /* monotonicity: (right - s2)*(s2 - left) <= 0 -> both = s2 */
    vmovsd rvo(%rbp), %xmm6
    vsubsd %xmm2, %xmm6, %xmm6
    vsubsd %xmm8, %xmm2, %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vcomisd .LC_zero(%rip), %xmm6
    ja   .Lp1_ok
    vmovsd %xmm2, %xmm2, %xmm8
    vmovsd %xmm2, %xmm2, %xmm6
.Lp1_ok:
    /* floors: density >= smalldens (v==0), pressure >= smallpres (v==4) */
    test %rax, %rax
    jnz  .Lp1_p
    vmovsd a_smd(%rbp), %xmm5
    vmaxsd %xmm5, %xmm8, %xmm8
    vmaxsd %xmm5, %xmm6, %xmm6
    jmp  .Lp1_st
.Lp1_p:
    cmp  $4, %rax
    jne  .Lp1_st
    vmovsd a_smp(%rbp), %xmm5
    vmaxsd %xmm5, %xmm8, %xmm8
    vmaxsd %xmm5, %xmm6, %xmm6
.Lp1_st:
    vmovsd %xmm6, (%r9,%rax,8)
    vmovsd %xmm8, (%r11,%rax,8)
    inc  %rax
    cmp  $7, %rax
    jb   .Lp1_var
    add  $56, %rsi
    add  $56, %r9
    add  $56, %r11
    inc  %rdi
    cmp  %r8, %rdi
    jb   .Lp1_cel

/* =================================================================
   Phases 3 and 4: Riemann solver + viscosity for faces f = 0..n
   ================================================================= */
    mov  a_flux(%rbp), %r12
    mov  a_n(%rbp), %rax
    inc  %rax
    mov  %rax, %r8
    xor  %edi, %edi
    xor  %r10d, %r10d
    mov  a_shock(%rbp), %rdx
.Lface:
    /* left state = right-face state of cell f-1 (slot f),
       right state = left-face state of cell f (slot f+1) */
    lea  (%r13,%r10,1), %r9
    lea  56(%r14,%r10,1), %r11
    vmovups (%r9), %xmm0
    vmovups %xmm0, (%r15)
    vmovsd 32(%r9), %xmm0
    vmovsd %xmm0, 32(%r15)
    vmovsd 40(%r9), %xmm0
    vmovsd %xmm0, 40(%r15)
    vmovsd 48(%r9), %xmm0
    vmovsd %xmm0, 48(%r15)
    vmovups (%r11), %xmm0
    vmovups %xmm0, 64(%r15)
    vmovsd 32(%r11), %xmm0
    vmovsd %xmm0, 96(%r15)
    vmovsd 40(%r11), %xmm0
    vmovsd %xmm0, 104(%r15)
    vmovsd 48(%r11), %xmm0
    vmovsd %xmm0, 112(%r15)
    /* zero flux if any density or pressure is (0, tiny) */
    vmovsd (%r15), %xmm0
    vcomisd a_tiny(%rbp), %xmm0
    jb   .Lzero
    vmovsd 64(%r15), %xmm0
    vcomisd a_tiny(%rbp), %xmm0
    jb   .Lzero
    vmovsd 32(%r15), %xmm0
    vcomisd a_tiny(%rbp), %xmm0
    jb   .Lzero
    vmovsd 96(%r15), %xmm0
    vcomisd a_tiny(%rbp), %xmm0
    jb   .Lzero
    /* EL = 0.5*rhoL*(u^2+v^2+w^2) + eL */
    vmovsd 8(%r15), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vmovsd 16(%r15), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 24(%r15), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd (%r15), %xmm0, %xmm0
    vmulsd .LC_half(%rip), %xmm0, %xmm0
    vaddsd 48(%r15), %xmm0, %xmm0
    vmovsd %xmm0, 56(%r15)
    /* ER */
    vmovsd 72(%r15), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vmovsd 80(%r15), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 88(%r15), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd 64(%r15), %xmm0, %xmm0
    vmulsd .LC_half(%rip), %xmm0, %xmm0
    vaddsd 112(%r15), %xmm0, %xmm0
    vmovsd %xmm0, 120(%r15)
    /* sound speeds and Davis wave speeds */
    vmovsd 32(%r15), %xmm0
    vmulsd 40(%r15), %xmm0, %xmm0
    vdivsd (%r15), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd 8(%r15), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd 8(%r15), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd 96(%r15), %xmm3
    vmulsd 104(%r15), %xmm3, %xmm3
    vdivsd 64(%r15), %xmm3, %xmm3
    vsqrtsd %xmm3, %xmm3, %xmm3
    vmovsd 72(%r15), %xmm4
    vsubsd %xmm3, %xmm4, %xmm4
    vmovsd 72(%r15), %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vminsd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, 288(%r15)
    vmaxsd %xmm5, %xmm2, %xmm2
    vmovsd %xmm2, 296(%r15)
    /* conserved vectors UL (208) and UR (248) */
    vmovsd (%r15), %xmm1
    vmovsd %xmm1, 208(%r15)
    vmulsd 8(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 216(%r15)
    vmovsd (%r15), %xmm1
    vmulsd 16(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 224(%r15)
    vmovsd (%r15), %xmm1
    vmulsd 24(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 232(%r15)
    vmovsd 56(%r15), %xmm1
    vmovsd %xmm1, 240(%r15)
    vmovsd 64(%r15), %xmm1
    vmovsd %xmm1, 248(%r15)
    vmulsd 72(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 256(%r15)
    vmovsd 64(%r15), %xmm1
    vmulsd 80(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 264(%r15)
    vmovsd 64(%r15), %xmm1
    vmulsd 88(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 272(%r15)
    vmovsd 120(%r15), %xmm1
    vmovsd %xmm1, 280(%r15)
    /* physical flux FL (128) */
    vmovsd 216(%r15), %xmm1
    vmovsd %xmm1, 128(%r15)
    vmulsd 8(%r15), %xmm1, %xmm1
    vaddsd 32(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 136(%r15)
    vmovsd 216(%r15), %xmm1
    vmulsd 16(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 144(%r15)
    vmovsd 216(%r15), %xmm1
    vmulsd 24(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 152(%r15)
    vmovsd 56(%r15), %xmm1
    vaddsd 32(%r15), %xmm1, %xmm1
    vmulsd 8(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 160(%r15)
    /* physical flux FR (168) */
    vmovsd 256(%r15), %xmm1
    vmovsd %xmm1, 168(%r15)
    vmulsd 72(%r15), %xmm1, %xmm1
    vaddsd 96(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 176(%r15)
    vmovsd 256(%r15), %xmm1
    vmulsd 80(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 184(%r15)
    vmovsd 256(%r15), %xmm1
    vmulsd 88(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 192(%r15)
    vmovsd 120(%r15), %xmm1
    vaddsd 96(%r15), %xmm1, %xmm1
    vmulsd 72(%r15), %xmm1, %xmm1
    vmovsd %xmm1, 200(%r15)
    /* dispatch */
    cmpq $0, a_hyb(%rbp)
    je   .Lstd
    cmpq $0, (%rdx,%rdi,8)
    jne  .Lhyb
    cmpq $0, 8(%rdx,%rdi,8)
    jne  .Lhyb
.Lstd:
    vmovsd 288(%r15), %xmm0
    vcomisd .LC_zero(%rip), %xmm0
    jae  .Luse_FL
    /* qs = (rhoR uR dR - rhoL uL dL + pL - pR) / (rhoR dR - rhoL dL) */
    vmovsd 288(%r15), %xmm0
    vmovsd 296(%r15), %xmm1
    vmovsd 8(%r15), %xmm2
    vsubsd %xmm2, %xmm0, %xmm2
    vmovsd 72(%r15), %xmm3
    vsubsd %xmm3, %xmm1, %xmm3
    vmovsd 64(%r15), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd (%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vsubsd %xmm6, %xmm4, %xmm4
    vmovsd 72(%r15), %xmm5
    vmulsd 64(%r15), %xmm5, %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd 8(%r15), %xmm7
    vmulsd (%r15), %xmm7, %xmm7
    vmulsd %xmm2, %xmm7, %xmm7
    vsubsd %xmm7, %xmm5, %xmm5
    vaddsd 32(%r15), %xmm5, %xmm5
    vsubsd 96(%r15), %xmm5, %xmm5
    vdivsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, 304(%r15)
    /* ps = rhoL*dL*(qs - uL) + pL */
    vsubsd 8(%r15), %xmm5, %xmm7
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd 32(%r15), %xmm7, %xmm7
    vmovsd %xmm7, 312(%r15)
    vcomisd .LC_zero(%rip), %xmm5
    jae  .Lstar_L
    vmovsd 296(%r15), %xmm0
    vcomisd .LC_zero(%rip), %xmm0
    jae  .Lstar_R
    jmp  .Luse_FR
.Lhyb:
    vmovsd 288(%r15), %xmm0
    vcomisd .LC_zero(%rip), %xmm0
    ja   .Luse_FL
    vmovsd 296(%r15), %xmm0
    vcomisd .LC_zero(%rip), %xmm0
    jb   .Luse_FR
    /* HLL: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    vmovsd 288(%r15), %xmm0
    vmovsd 296(%r15), %xmm1
    vsubsd %xmm0, %xmm1, %xmm2
    vmulsd %xmm1, %xmm0, %xmm3
    xor  %r9d, %r9d
.Lhll:
    vmovsd 128(%r15,%r9,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd 168(%r15,%r9,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vsubsd %xmm5, %xmm4, %xmm4
    vmovsd 248(%r15,%r9,8), %xmm6
    vsubsd 208(%r15,%r9,8), %xmm6, %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    vdivsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r12,%r9,8)
    inc  %r9
    cmp  $5, %r9
    jb   .Lhll
    jmp  .Lvisc
.Lzero:
    vxorps %xmm0, %xmm0, %xmm0
    vmovups %xmm0, (%r12)
    vmovups %xmm0, 16(%r12)
    vmovsd %xmm0, 32(%r12)
    jmp  .Lvisc
.Luse_FL:
    vmovups 128(%r15), %xmm0
    vmovups %xmm0, (%r12)
    vmovups 144(%r15), %xmm0
    vmovups %xmm0, 16(%r12)
    vmovsd 160(%r15), %xmm0
    vmovsd %xmm0, 32(%r12)
    jmp  .Lvisc
.Luse_FR:
    vmovups 168(%r15), %xmm0
    vmovups %xmm0, (%r12)
    vmovups 184(%r15), %xmm0
    vmovups %xmm0, 16(%r12)
    vmovsd 200(%r15), %xmm0
    vmovsd %xmm0, 32(%r12)
    jmp  .Lvisc
/* left star state with S = SL */
.Lstar_L:
    vmovsd 288(%r15), %xmm0
    vmovsd 8(%r15), %xmm1
    vsubsd %xmm1, %xmm0, %xmm2
    vmovsd 304(%r15), %xmm3
    vsubsd %xmm3, %xmm0, %xmm4
    vdivsd %xmm4, %xmm2, %xmm4
    vsubsd .LC_one(%rip), %xmm4, %xmm2
    /* F0 = F0L + S*U0L*(r-1) */
    vmovsd 208(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 128(%r15), %xmm6, %xmm6
    vmovsd %xmm6, (%r12)
    /* F1 = F1L + S*(rho*r*qs - rho*u) */
    vmovsd (%r15), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vsubsd 216(%r15), %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd 136(%r15), %xmm5, %xmm5
    vmovsd %xmm5, 8(%r12)
    /* F2, F3 */
    vmovsd 224(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 144(%r15), %xmm6, %xmm6
    vmovsd %xmm6, 16(%r12)
    vmovsd 232(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 152(%r15), %xmm6, %xmm6
    vmovsd %xmm6, 24(%r12)
    /* F4 = F4L + S*(EL*(r-1) + (ps*qs - pL*uL)/(S-qs)) */
    vmovsd 240(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmovsd 312(%r15), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd 32(%r15), %xmm7
    vmulsd 8(%r15), %xmm7, %xmm7
    vsubsd %xmm7, %xmm5, %xmm5
    vsubsd %xmm3, %xmm0, %xmm7
    vdivsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 160(%r15), %xmm6, %xmm6
    vmovsd %xmm6, 32(%r12)
    jmp  .Lvisc
/* right star state with S = SR */
.Lstar_R:
    vmovsd 296(%r15), %xmm0
    vmovsd 72(%r15), %xmm1
    vsubsd %xmm1, %xmm0, %xmm2
    vmovsd 304(%r15), %xmm3
    vsubsd %xmm3, %xmm0, %xmm4
    vdivsd %xmm4, %xmm2, %xmm4
    vsubsd .LC_one(%rip), %xmm4, %xmm2
    vmovsd 248(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 168(%r15), %xmm6, %xmm6
    vmovsd %xmm6, (%r12)
    vmovsd 64(%r15), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vsubsd 256(%r15), %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd 176(%r15), %xmm5, %xmm5
    vmovsd %xmm5, 8(%r12)
    vmovsd 264(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 184(%r15), %xmm6, %xmm6
    vmovsd %xmm6, 16(%r12)
    vmovsd 272(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 192(%r15), %xmm6, %xmm6
    vmovsd %xmm6, 24(%r12)
    vmovsd 280(%r15), %xmm6
    vmulsd %xmm2, %xmm6, %xmm6
    vmovsd 312(%r15), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd 96(%r15), %xmm7
    vmulsd 72(%r15), %xmm7, %xmm7
    vsubsd %xmm7, %xmm5, %xmm5
    vsubsd %xmm3, %xmm0, %xmm7
    vdivsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    vmulsd %xmm0, %xmm6, %xmm6
    vaddsd 200(%r15), %xmm6, %xmm6
    vmovsd %xmm6, 32(%r12)
    jmp  .Lvisc
/* viscosity, added to every face */
.Lvisc:
    lea  168(%rbx,%r10,1), %r9
    lea  224(%rbx,%r10,1), %r11
    vmovsd 8(%r9), %xmm0
    vsubsd 8(%r11), %xmm0, %xmm0
    vmaxsd .LC_zero(%rip), %xmm0, %xmm0
    vmulsd a_cvisc(%rbp), %xmm0, %xmm4
    /* component 0 */
    vmovsd (%r9), %xmm0
    vsubsd (%r11), %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vaddsd (%r12), %xmm0, %xmm0
    vmovsd %xmm0, (%r12)
    /* components 1..3 */
    mov  $1, %ecx
.Lvisc_l:
    vmovsd (%r9), %xmm0
    vmulsd (%r9,%rcx,8), %xmm0, %xmm0
    vmovsd (%r11), %xmm1
    vmulsd (%r11,%rcx,8), %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vaddsd (%r12,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rcx,8)
    inc  %rcx
    cmp  $4, %rcx
    jb   .Lvisc_l
    /* component 4: rho*(u^2+v^2+w^2)/2 + e */
    vmovsd 8(%r9), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vmovsd 16(%r9), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 24(%r9), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd (%r9), %xmm0, %xmm0
    vmulsd .LC_half(%rip), %xmm0, %xmm0
    vaddsd 48(%r9), %xmm0, %xmm0
    vmovsd 8(%r11), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vmovsd 16(%r11), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd 24(%r11), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd (%r11), %xmm1, %xmm1
    vmulsd .LC_half(%rip), %xmm1, %xmm1
    vaddsd 48(%r11), %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vaddsd 32(%r12), %xmm0, %xmm0
    vmovsd %xmm0, 32(%r12)
.Lnext:
    add  $56, %r10
    add  $40, %r12
    inc  %rdi
    cmp  %r8, %rdi
    jb   .Lface

    lea  -40(%rbp), %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .note.GNU-stack,"",@progbits

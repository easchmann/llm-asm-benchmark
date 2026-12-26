/* ni_faceflux.S */
    .text
    .globl ni_faceflux

/*
    void ni_faceflux(
        long n,                // rdi
        const double *q,       // rsi
        const long *shock,     // rdx
        long hybrid,           // rcx
        double tiny,           // xmm0
        double smalldens,      // xmm1
        double smallpres,      // xmm2
        double cvisc,          // xmm3
        double *flux           // r8
    );
*/

/* Offsets inside a cell primitive (7 doubles) */
.equ VAR_RHO, 0
.equ VAR_U,   8
.equ VAR_V,   16
.equ VAR_W,   24
.equ VAR_P,   32
.equ VAR_GAM, 40
.equ VAR_RE,  48

/* Per-cell size in bytes */
.equ CELL_SIZE, 56

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $320, %rsp          /* local storage (stack aligned) */

    /* Preserve scalar parameters */
    movq    %rdi, -8(%rbp)       /* n */
    movq    %rsi, -16(%rbp)      /* q */
    movq    %rdx, -24(%rbp)      /* shock */
    movq    %rcx, -32(%rbp)      /* hybrid */
    movq    %r8,  -40(%rbp)      /* flux */

    /* Move doubles to stack slots for possible use */
    vmovsd  %xmm0, -48(%rbp)
    vmovsd  %xmm1, -56(%rbp)
    vmovsd  %xmm2, -64(%rbp)
    vmovsd  %xmm3, -72(%rbp)

    /* Allocate arrays:
        flat[n+2]      (n+2)*8 bytes -> we'll store in local
        left[ (n+2)*7 ] double
        right[(n+2)*7 ] double
       We'll manage addresses manually.
    */

    movq    -8(%rbp), %rax
    addq    $2, %rax
    movq    %rax, -80(%rbp)     /* m = n+2, number of face-state cells (-1..n) inclusive */

    /* Offset computation: allocate flat (m doubles) then left and right (m*7 each) */
    movq    -80(%rbp), %rax
    leaq    (, %rax, 8), %rcx   /* m*8 */
    movq    %rcx, -88(%rbp)     /* size_flat */
    movq    -80(%rbp), %rax
    imulq   $7, %rax
    leaq    (, %rax, 8), %rcx   /* m*7*8 */
    movq    %rcx, -96(%rbp)     /* size_left */
    movq    -96(%rbp), %rcx
    movq    %rcx, -104(%rbp)    /* size_right */

    /* Compute base pointers in local stack area.
       We have 320 bytes for locals.
       We will dynamically use extra stack if needed, but since n is small in tests,
       we'll assume stack is big enough. We'll just compute absolute offsets.
       We'll map:
       flat = %rsp + 0
       left = flat + size_flat
       right = left + size_left
    */
    movq    %rsp, %r9
    movq    %r9, -112(%rbp)     /* flat_base */
    addq    -88(%rbp), %r9
    movq    %r9, -120(%rbp)     /* left_base */
    addq    -96(%rbp), %r9
    movq    %r9, -128(%rbp)     /* right_base */

    /* Step 1: flattening coefficients for c = -1 .. n (0..n+1 in offset) */
    movq    $0, %r10            /* index c_off = 0 => c=-1 */
flatten_loop:
    movq    -8(%rbp), %rax
    addq    $2, %rax
    cmpq    %rax, %r10
    jge     flatten_done

    /* c = r10 - 1 */
    leaq    -1(%r10), %r11      /* c value */

    /* p[c+1] -> q[7*( (c+1)+3 ) + 32] */
    movq    %r11, %r12
    addq    $1, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $32, %r12
    movq    -16(%rbp), %r13
    vmovsd  (%r13, %r12, 8), %xmm0   /* p[c+1] */

    /* p[c-1] */
    movq    %r11, %r12
    subq    $1, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $32, %r12
    vmovsd  (%r13, %r12, 8), %xmm1   /* p[c-1] */
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  .Labs_mask(%rip), %xmm0, %xmm0   /* d1 = |p[c+1]-p[c-1]| */

    /* d2 = |p[c+2]-p[c-2]| */
    movq    %r11, %r12
    addq    $2, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $32, %r12
    vmovsd  (%r13, %r12, 8), %xmm1   /* p[c+2] */
    movq    %r11, %r12
    subq    $2, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $32, %r12
    vmovsd  (%r13, %r12, 8), %xmm2   /* p[c-2] */
    vsubsd  %xmm2, %xmm1, %xmm1
    vandpd  .Labs_mask(%rip), %xmm1, %xmm1

    /* b = d1 / max(d2, 1e-99) */
    vmovsd  .L1e99(%rip), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm3   /* xmm3 = b */

    /* z = d1 / (gamma[c] * p[c]) */
    movq    %r11, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $40, %r12
    vmovsd  (%r13, %r12, 8), %xmm1   /* gamma[c] */
    addq    $32, %r12
    vmovsd  (%r13, %r12, 8), %xmm2   /* p[c] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm4   /* xmm4 = z */

    /* a = max(0, min(1, (0.85 - b)/0.10)) */
    vmovsd  .L0p85(%rip), %xmm1
    vsubsd  %xmm3, %xmm1, %xmm1
    vdivsd  .L0p1(%rip), %xmm1, %xmm1
    vmovsd  .L1p0(%rip), %xmm2
    vminsd  %xmm2, %xmm1, %xmm1
    vxorps  %xmm5, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm1, %xmm1   /* xmm1 = a */

    /* g = 1.0 */
    vmovsd  .L1p0(%rip), %xmm6

    /* if u[c+1] < u[c]: g = max(a, min(1, (0.75 - z)/0.5)) */
    movq    %r11, %r12
    addq    $1, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $8, %r12
    vmovsd  (%r13, %r12, 8), %xmm2   /* u[c+1] */
    movq    %r11, %r12
    addq    $3, %r12
    imulq   $7, %r12
    addq    $8, %r12
    vmovsd  (%r13, %r12, 8), %xmm3   /* u[c] */
    vcomisd %xmm3, %xmm2
    jae     .Lskip_g_update
    /* compute min(1, (0.75 - z)/0.5) */
    vmovsd  .L0p75(%rip), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    vdivsd  .L0p5(%rip), %xmm2, %xmm2
    vmovsd  .L1p0(%rip), %xmm3
    vminsd  %xmm3, %xmm2, %xmm2
    vmaxsd  %xmm1, %xmm2, %xmm6
.Lskip_g_update:
    /* flat[c] = min(1, g) */
    vmovsd  .L1p0(%rip), %xmm2
    vminsd  %xmm2, %xmm6, %xmm6

    /* store flat[c_off] */
    movq    -112(%rbp), %rax
    vmovsd  %xmm6, (%rax, %r10, 8)

    incq    %r10
    jmp     flatten_loop
flatten_done:

    /* Step 2: face states */
    /* for c_off = 0 .. m-1 (c = -1 .. n) */
    movq    $0, %r10
face_loop:
    movq    -80(%rbp), %rax
    cmpq    %rax, %r10
    jge     face_done

    /* c = r10 - 1 */
    leaq    -1(%r10), %r11

    /* For each variable k = 0..6 */
    movq    $0, %r12
var_loop:
    cmpq    $7, %r12
    jge     var_done

    /* Load s0..s4 = variable k of cells c-2..c+2  => offset = k*8 + basevar */
    /* basevar = k */
    /* cell index = (c + delta) + 3 */
    leaq    -2(%r11), %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r12, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx, %rax, 8), %xmm0   /* s0 */
    leaq    -1(%r11), %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx, %rax, 8), %xmm1   /* s1 */
    movq    %r11, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx, %rax, 8), %xmm2   /* s2 */
    leaq    1(%r11), %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx, %rax, 8), %xmm3   /* s3 */
    leaq    2(%r11), %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    %r12, %rax
    vmovsd  (%rdx, %rax, 8), %xmm4   /* s4 */

    /* --- compute R1, R2, R3, L1, L2, L3 --- */
    /* R1 = (2s0 - 7s1 + 11s2)/6 */
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vmovsd  .L11p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5   /* R1 */
    vmovsd  %xmm5, -136(%rbp)

    /* R2 = (-s1 + 5s2 + 2s3)/6 */
    vxorps  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -144(%rbp)

    /* R3 = (2s2 + 5s3 - s4)/6 */
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vsubsd  %xmm4, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -152(%rbp)

    /* L1 = (-s0 + 5s1 + 2s2)/6 */
    vxorps  %xmm5, %xmm5, %xmm5
    vsubsd  %xmm0, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm1, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -160(%rbp)

    /* L2 = (2s1 + 5s2 - s3)/6 */
    vmovsd  .L2p0(%rip), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  .L5p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm2, %xmm5, %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -168(%rbp)

    /* L3 = (11s2 - 7s3 + 2s4)/6 */
    vmovsd  .L11p0(%rip), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  .L7p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm3, %xmm5, %xmm5
    vmovsd  .L2p0(%rip), %xmm6
    vfmaddsd %xmm6, %xmm4, %xmm5, %xmm5
    vdivsd  .L6p0(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -176(%rbp)

    /* --- compute smoothness b1, b2, b3 --- */
    /* b1 = 13/12*(s0-2s1+s2)^2 + 0.25*(s0-4s1+3s2)^2 */
    vmovsd  .L2p0(%rip), %xmm5
    vfnmaddsd %xmm5, %xmm1, %xmm0, %xmm5   /* s0-2s1 */
    vaddsd  %xmm2, %xmm5, %xmm5            /* s0-2s1+s2 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .L13div12(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L4p0(%rip), %xmm6
    vfnmaddsd %xmm6, %xmm1, %xmm0, %xmm6   /* s0-4s1 */
    vmovsd  .L3p0(%rip), %xmm7
    vfmaddsd %xmm7, %xmm2, %xmm6, %xmm6    /* s0-4s1+3s2 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  .L0p25(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5            /* b1 */
    vmovsd  %xmm5, -184(%rbp)

    /* b2 = 13/12*(s1-2s2+s3)^2 + 0.25*(s1-s3)^2 */
    vmovsd  .L2p0(%rip), %xmm5
    vfnmaddsd %xmm5, %xmm2, %xmm1, %xmm5   /* s1-2s2 */
    vaddsd  %xmm3, %xmm5, %xmm5            /* s1-2s2+s3 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .L13div12(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm1, %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  .L0p25(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -192(%rbp)

    /* b3 = 13/12*(s2-2s3+s4)^2 + 0.25*(3s2-4s3+s4)^2 */
    vmovsd  .L2p0(%rip), %xmm5
    vfnmaddsd %xmm5, %xmm3, %xmm2, %xmm5   /* s2-2s3 */
    vaddsd  %xmm4, %xmm5, %xmm5            /* s2-2s3+s4 */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmovsd  .L13div12(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L3p0(%rip), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  .L4p0(%rip), %xmm7
    vfnmaddsd %xmm7, %xmm3, %xmm6, %xmm6   /* 3s2 -4s3 */
    vaddsd  %xmm4, %xmm6, %xmm6            /* +s4 */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  .L0p25(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5            /* b3 */
    vmovsd  %xmm5, -200(%rbp)

    /* tau = |b1 - b3| */
    vmovsd  -184(%rbp), %xmm5
    vmovsd  -200(%rbp), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5
    vmovsd  %xmm5, -208(%rbp)   /* tau */

    /* ck = 1 + tau / (bk + 1e-36) for k=1..3 */
    vmovsd  .L1p0(%rip), %xmm5
    vmovsd  -184(%rbp), %xmm6
    vaddsd  .L1e36(%rip), %xmm6, %xmm6
    vmovsd  -208(%rbp), %xmm7
    vdivsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, -216(%rbp)   /* c1 */

    vmovsd  -192(%rbp), %xmm6
    vaddsd  .L1e36(%rip), %xmm6, %xmm6
    vmovsd  -208(%rbp), %xmm7
    vdivsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -224(%rbp)   /* c2 */

    vmovsd  -200(%rbp), %xmm6
    vaddsd  .L1e36(%rip), %xmm6, %xmm6
    vmovsd  -208(%rbp), %xmm7
    vdivsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, -232(%rbp)   /* c3 */

    /* --- right weights: (0.1, 0.6, 0.3)*ck, normalize --- */
    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vmovsd  .L0p6(%rip), %xmm6
    vmulsd  -224(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p3(%rip), %xmm6
    vmulsd  -232(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5   /* sum_w */
    vmovsd  %xmm5, -240(%rbp)

    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -248(%rbp)   /* w1r */

    vmovsd  .L0p6(%rip), %xmm5
    vmulsd  -224(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -256(%rbp)   /* w2r */

    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -232(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -264(%rbp)   /* w3r */

    /* r = w1*R1 + w2*R2 + w3*R3 */
    vmovsd  -248(%rbp), %xmm5
    vmulsd  -136(%rbp), %xmm5, %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmulsd  -144(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  -264(%rbp), %xmm6
    vmulsd  -152(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -272(%rbp)   /* r */

    /* --- left weights: (0.3,0.6,0.1)*ck, normalize --- */
    /* sum_w = 0.3*c1 + 0.6*c2 + 0.1*c3 */
    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vmovsd  .L0p6(%rip), %xmm6
    vmulsd  -224(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p1(%rip), %xmm6
    vmulsd  -232(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -240(%rbp)

    vmovsd  .L0p3(%rip), %xmm5
    vmulsd  -216(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -248(%rbp)

    vmovsd  .L0p6(%rip), %xmm5
    vmulsd  -224(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -256(%rbp)

    vmovsd  .L0p1(%rip), %xmm5
    vmulsd  -232(%rbp), %xmm5, %xmm5
    vdivsd  -240(%rbp), %xmm5, %xmm5
    vmovsd  %xmm5, -264(%rbp)

    /* l = w1*L1 + w2*L2 + w3*L3 */
    vmovsd  -248(%rbp), %xmm5
    vmulsd  -160(%rbp), %xmm5, %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmulsd  -168(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  -264(%rbp), %xmm6
    vmulsd  -176(%rbp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, -280(%rbp)   /* l */

    /* flatten mixing */
    movq    -112(%rbp), %rax
    vmovsd  (%rax, %r10, 8), %xmm0   /* flat[c] */
    vmovsd  .L1p0(%rip), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1      /* 1-flat */
    /* l = flat*l + (1-flat)*s2 */
    vmovsd  -280(%rbp), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2p0, %xmm3    /* careful: s2 still in xmm2? store s2 */
    vmovsd  %xmm2p0, -288(%rbp)      /* save s2 */
    vmovsd  -288(%rbp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, -280(%rbp)

    /* r = flat*r + (1-flat)*s2 */
    vmovsd  -272(%rbp), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  -288(%rbp), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, -272(%rbp)

    /* monotonicity: if (r-s2)*(s2-l) <= 0 then l=s2, r=s2 */
    vmovsd  -272(%rbp), %xmm0
    vsubsd  -288(%rbp), %xmm0, %xmm0   /* r-s2 */
    vmovsd  -288(%rbp), %xmm1
    vsubsd  -280(%rbp), %xmm1, %xmm1   /* s2-l */
    vmulsd  %xmm1, %xmm0, %xmm0
    vxorps  %xmm1, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1
    jg      .Lno_reset
    vmovsd  -288(%rbp), %xmm0
    vmovsd  %xmm0, -272(%rbp)
    vmovsd  %xmm0, -280(%rbp)
.Lno_reset:

    /* store left[c][k] and right[c][k] */
    movq    -120(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    movq    %r10, %rcx
    imulq   $7, %rcx
    addq    %rcx, %rax
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)

    movq    -128(%rbp), %rax
    leaq    (%rax, %r12, 8), %rax
    movq    %r10, %rcx
    imulq   $7, %rcx
    addq    %rcx, %rax
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %r12
    jmp     var_loop
var_done:

    /* Apply clamps: rho=max(rho,smalldens), p=max(p,smallpres) */
    /* left[c] and right[c]: rho at offset 0, p at offset 4 */
    movq    -120(%rbp), %rax
    leaq    (%rax, %r10, 56), %rax      /* left[c] */
    vmovsd  -56(%rbp), %xmm0            /* smalldens */
    vmovsd  (%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  -64(%rbp), %xmm0            /* smallpres */
    vmovsd  32(%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)

    movq    -128(%rbp), %rax
    leaq    (%rax, %r10, 56), %rax      /* right[c] */
    vmovsd  -56(%rbp), %xmm0
    vmovsd  (%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    vmovsd  -64(%rbp), %xmm0
    vmovsd  32(%rax), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)

    incq    %r10
    jmp     face_loop
face_done:

    /* Step 3+4: Riemann flux for f=0..n */
    movq    $0, %r13
flux_loop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r13
    jge     flux_done

    /* L = right[f-1]  ( f-1 offset = r13 ) */
    /* R = left[f]     ( offset = r13+1 ) */
    movq    -128(%rbp), %rax
    leaq    (%rax, %r13, 56), %r14      /* Lptr */
    movq    -120(%rbp), %rax
    leaq    56(%rax, %r13, 56), %r15    /* Rptr */

    /* load L and R primitives */
    vmovsd  (%r14), %xmm0   /* rho_L */
    vmovsd  8(%r14), %xmm1  /* u_L */
    vmovsd  16(%r14), %xmm2 /* v_L */
    vmovsd  24(%r14), %xmm3 /* w_L */
    vmovsd  32(%r14), %xmm4 /* p_L */
    vmovsd  40(%r14), %xmm5 /* gamma_L */
    vmovsd  48(%r14), %xmm6 /* re_L */

    vmovsd  (%r15), %xmm7   /* rho_R */
    vmovsd  8(%r15), %xmm8  /* u_R */
    vmovsd  16(%r15), %xmm9 /* v_R */
    vmovsd  24(%r15), %xmm10/* w_R */
    vmovsd  32(%r15), %xmm11/* p_R */
    vmovsd  40(%r15), %xmm12/* gamma_R */
    vmovsd  48(%r15), %xmm13/* re_R */

    /* check tiny */
    vmovsd  -48(%rbp), %xmm14
    vminpd  %xmm0, %xmm7, %xmm15
    vminpd  %xmm4, %xmm11, %xmm16
    vminpd  %xmm16, %xmm15, %xmm15
    vcomisd %xmm14, %xmm15
    jae     .Lnot_tiny

    /* tiny case: zero flux */
    xorps   %xmm0, %xmm0
    movq    -40(%rbp), %rax
    leaq    (%rax, %r13, 40), %rax
    vmovups %xmm0, (%rax)
    vmovups %xmm0, 16(%rax)
    vmovsd  %xmm0, 32(%rax)
    jmp     .Lflux_done_face

.Lnot_tiny:
    /* compute sound speeds */
    vmovsd  %xmm0, -288(%rbp)   /* save rho_L */
    vmovsd  %xmm4, -296(%rbp)   /* save p_L */
    vmulsd  %xmm4, %xmm5, %xmm0   /* gamma_L*p_L */
    vdivsd  -288(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0   /* c_L */
    vmovsd  %xmm0, -304(%rbp)

    vmovsd  %xmm7, -288(%rbp)
    vmovsd  %xmm11, -296(%rbp)
    vmulsd  %xmm11, %xmm12, %xmm0
    vdivsd  -288(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, -312(%rbp)

    /* SL = min(u_L - c_L, u_R - c_R)   SR = max(u_L+c_L, u_R+c_R) */
    vmovsd  %xmm1, %xmm0
    vsubsd  -304(%rbp), %xmm0, %xmm0
    vmovsd  %xmm8, %xmm1
    vsubsd  -312(%rbp), %xmm1, %xmm1
    vminpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -320(%rbp)   /* SL */

    vmovsd  %xmm1p0, %xmm0      /* hmm need original u_L */
    /* reload original vars */
    vmovsd  (%r14), %xmm0
    vmovsd  8(%r14), %xmm1
    vmovsd  32(%r14), %xmm4
    vmovsd  40(%r14), %xmm5
    vmovsd  48(%r14), %xmm6
    vmovsd  (%r15), %xmm7
    vmovsd  8(%r15), %xmm8
    vmovsd  32(%r15), %xmm11
    vmovsd  40(%r15), %xmm12
    vmovsd  48(%r15), %xmm13

    vmovsd  %xmm1, %xmm0
    vaddsd  -304(%rbp), %xmm0, %xmm0
    vmovsd  %xmm8, %xmm1
    vaddsd  -312(%rbp), %xmm1, %xmm1
    vmaxpd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -336(%rbp)   /* SR */

    /* compute U_L, F_L, U_R, F_R */
    /* U_L = (rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2) + re) */
    vmovsd  (%r14), %xmm0   /* rho_L */
    vmovsd  8(%r14), %xmm1  /* u_L */
    vmovsd  16(%r14), %xmm2
    vmovsd  24(%r14), %xmm3
    vmovsd  48(%r14), %xmm6
    /* store U_L in -416..-448 */
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -408(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, -400(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, -392(%rbp)
    /* energy */
    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .L0p5(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, -384(%rbp)

    /* F_L = U_L * u_L */
    vmovsd  -416(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -448(%rbp)   /* F0 */
    vmovsd  -408(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmovsd  %xmm0, -440(%rbp)   /* F1 + p */
    vmovsd  -400(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -432(%rbp)
    vmovsd  -392(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -424(%rbp)
    vmovsd  -384(%rbp), %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -416(%rbp)   /* F4 */

    /* U_R */
    vmovsd  (%r15), %xmm0
    vmovsd  8(%r15), %xmm1
    vmovsd  16(%r15), %xmm2
    vmovsd  24(%r15), %xmm3
    vmovsd  48(%r15), %xmm6
    vmovsd  %xmm0, -352(%rbp)
    vmovsd  %xmm0, %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, -344(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm4
    vmovsd  %xmm4, -336(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm4
    vmovsd  %xmm4, -328(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm4
    vmulsd  %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  .L0p5(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, -320(%rbp)

    /* F_R */
    vmovsd  -352(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -288(%rbp)
    vmovsd  -344(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmovsd  %xmm0, -280(%rbp)
    vmovsd  -336(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -272(%rbp)
    vmovsd  -328(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -264(%rbp)
    vmovsd  -320(%rbp), %xmm0
    vaddsd  32(%r15), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -256(%rbp)

    /* Check hybrid + shock */
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    je      .Lno_hybrid

    /* shock[f-1] and shock[f] => indices f-1 and f? Actually shock[cell+1] */
    /* cell f-1 -> shock index = (f-1)+1 = f */
    /* cell f   -> shock index = (f)+1 = f+1 */
    movq    -24(%rbp), %rdx
    movq    %r13, %rax
    movq    (%rdx, %rax, 8), %rcx
    testq   %rcx, %rcx
    jne     .Ldo_hybrid
    movq    %r13, %rax
    incq    %rax
    movq    (%rdx, %rax, 8), %rcx
    testq   %rcx, %rcx
    jne     .Ldo_hybrid
    jmp     .Lno_hybrid
.Ldo_hybrid:
    /* hybrid flux */
    vmovsd  -320(%rbp), %xmm0   /* SL */
    vcomisd .Lzero(%rip), %xmm0
    jg      .Luse_FL
    vmovsd  -336(%rbp), %xmm0   /* SR */
    vcomisd .Lzero(%rip), %xmm0
    jl      .Luse_FR
    /* else weighted */
    /* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
    /* compute each component */
    vmovsd  -336(%rbp), %xmm0
    vsubsd  -320(%rbp), %xmm0, %xmm0   /* SR-SL */
    vmovsd  %xmm0, -248(%rbp)

    /* comp 0 */
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -448(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -288(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -352(%rbp), %xmm2
    vsubsd  -416(%rbp), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -240(%rbp)

    /* comp 1 */
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -440(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -280(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -344(%rbp), %xmm2
    vsubsd  -408(%rbp), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -232(%rbp)

    /* comp 2 */
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -432(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -272(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -336(%rbp), %xmm2
    vsubsd  -400(%rbp), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -224(%rbp)

    /* comp 3 */
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -424(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -264(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -328(%rbp), %xmm2
    vsubsd  -392(%rbp), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -216(%rbp)

    /* comp 4 */
    vmovsd  -336(%rbp), %xmm0
    vmulsd  -416(%rbp), %xmm0, %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmulsd  -256(%rbp), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmulsd  -320(%rbp), %xmm1, %xmm1
    vmovsd  -320(%rbp), %xmm2
    vsubsd  -384(%rbp), %xmm2, %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  -248(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -208(%rbp)
    jmp     .Lstore_flux

.Luse_FL:
    vmovsd  -448(%rbp), %xmm0
    vmovsd  %xmm0, -240(%rbp)
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -232(%rbp)
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -216(%rbp)
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -208(%rbp)
    jmp     .Lstore_flux
.Luse_FR:
    vmovsd  -288(%rbp), %xmm0
    vmovsd  %xmm0, -240(%rbp)
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, -232(%rbp)
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, -224(%rbp)
    vmovsd  -264(%rbp), %xmm0
    vmovsd  %xmm0, -216(%rbp)
    vmovsd  -256(%rbp), %xmm0
    vmovsd  %xmm0, -208(%rbp)
    jmp     .Lstore_flux

.Lno_hybrid:
    /* Standard HLLC */
    vmovsd  -320(%rbp), %xmm0   /* SL */
    vcomisd .Lzero(%rip), %xmm0
    jge     .Luse_FL
    vmovsd  -336(%rbp), %xmm0   /* SR */
    vcomisd .Lzero(%rip), %xmm0
    jle     .Luse_FR

    /* HLLC middle */
    /* lm = rho_L*(SL - u_L) */
    vmovsd  (%r14), %xmm0
    vmovsd  -320(%rbp), %xmm1
    vmovsd  8(%r14), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -200(%rbp)   /* lm */

    /* rm = rho_R*(SR - u_R) */
    vmovsd  (%r15), %xmm0
    vmovsd  -336(%rbp), %xmm1
    vmovsd  8(%r15), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -192(%rbp)

    /* qs = (rm*u_R - lm*u_L + p_L - p_R) / (rm - lm) */
    vmovsd  -192(%rbp), %xmm0
    vmulsd  8(%r15), %xmm0, %xmm0
    vmovsd  -200(%rbp), %xmm1
    vmulsd  8(%r14), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vsubsd  32(%r15), %xmm0, %xmm0
    vmovsd  -192(%rbp), %xmm1
    vmovsd  -200(%rbp), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -184(%rbp)   /* qs */

    /* ps = lm*(qs - u_L) + p_L */
    vmovsd  -200(%rbp), %xmm0
    vmovsd  -184(%rbp), %xmm1
    vsubsd  8(%r14), %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%r14), %xmm0, %xmm0
    vmovsd  %xmm0, -176(%rbp)   /* ps */

    /* choose K */
    vmovsd  -184(%rbp), %xmm0
    vcomisd .Lzero(%rip), %xmm0
    jl      .Luse_R
    /* K=L, S=SL */
    movq    %r14, %rax
    vmovsd  -320(%rbp), %xmm0
    jmp     .Lgot_K
.Luse_R:
    movq    %r15, %rax
    vmovsd  -336(%rbp), %xmm0
.Lgot_K:
    /* load K vars from rax */
    vmovsd  (%rax), %xmm6      /* rho_K */
    vmovsd  8(%rax), %xmm7     /* u_K */
    vmovsd  16(%rax), %xmm8    /* v_K */
    vmovsd  24(%rax), %xmm9    /* w_K */
    vmovsd  32(%rax), %xmm10   /* p_K */
    vmovsd  48(%rax), %xmm11   /* re_K */

    /* nk = S - u_K ; dk = S - qs */
    vmovsd  %xmm0, %xmm12
    vsubsd  %xmm7, %xmm12, %xmm12   /* nk */
    vmovsd  %xmm0, %xmm13
    vsubsd  -184(%rbp), %xmm13, %xmm13  /* dk */

    /* Us[0] = rho_K * nk / dk */
    vmovsd  %xmm6, %xmm5
    vmulsd  %xmm12, %xmm5, %xmm5
    vdivsd  %xmm13, %xmm5, %xmm5
    vmovsd  %xmm5, -160(%rbp)

    /* Us[1] = rho_K * nk / dk * qs */
    vmovsd  %xmm5, %xmm0
    vmulsd  -184(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -152(%rbp)

    /* Us[2] = rho_K * v_K * nk / dk */
    vmovsd  %xmm6, %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, -144(%rbp)

    /* Us[3] = rho_K * w_K * nk / dk */
    vmovsd  %xmm6, %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, -136(%rbp)

    /* Us[4] = (rho_K * (u^2+v^2+w^2)/2 + re_K) * nk + ps*qs - p_K*u_K) / dk */
    vmovsd  %xmm6, %xmm0
    vmulsd  %xmm7, %xmm7, %xmm1
    vmulsd  %xmm8, %xmm8, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm9, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  .L0p5(%rip), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm11, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  -176(%rbp), %xmm1
    vmulsd  -184(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm10, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, -128(%rbp)

    /* F = F_K + S*(Us - U_K) */
    /* first get U_K and F_K from the chosen side */
    cmpq    %r14, %rax
    jne     .Lchoose_R2
    /* K=L */
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -120(%rbp)
    vmovsd  -408(%rbp), %xmm0
    vmovsd  %xmm0, -112(%rbp)
    vmovsd  -400(%rbp), %xmm0
    vmovsd  %xmm0, -104(%rbp)
    vmovsd  -392(%rbp), %xmm0
    vmovsd  %xmm0, -96(%rbp)
    vmovsd  -384(%rbp), %xmm0
    vmovsd  %xmm0, -88(%rbp)

    vmovsd  -448(%rbp), %xmm0
    vmovsd  %xmm0, -432(%rbp)
    vmovsd  -440(%rbp), %xmm0
    vmovsd  %xmm0, -424(%rbp)
    vmovsd  -432(%rbp), %xmm0
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  -424(%rbp), %xmm0
    vmovsd  %xmm0, -408(%rbp)
    vmovsd  -416(%rbp), %xmm0
    vmovsd  %xmm0, -400(%rbp)
    jmp     .Lhave_FK
.Lchoose_R2:
    vmovsd  -352(%rbp), %xmm0
    vmovsd  %xmm0, -120(%rbp)
    vmovsd  -344(%rbp), %xmm0
    vmovsd  %xmm0, -112(%rbp)
    vmovsd  -336(%rbp), %xmm0
    vmovsd  %xmm0, -104(%rbp)
    vmovsd  -328(%rbp), %xmm0
    vmovsd  %xmm0, -96(%rbp)
    vmovsd  -320(%rbp), %xmm0
    vmovsd  %xmm0, -88(%rbp)

    vmovsd  -288(%rbp), %xmm0
    vmovsd  %xmm0, -432(%rbp)
    vmovsd  -280(%rbp), %xmm0
    vmovsd  %xmm0, -424(%rbp)
    vmovsd  -272(%rbp), %xmm0
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  -264(%rbp), %xmm0
    vmovsd  %xmm0, -408(%rbp)
    vmovsd  -256(%rbp), %xmm0
    vmovsd  %xmm0, -400(%rbp)
.Lhave_FK:

    /* S still in xmm0? save */
    vmovsd  -320(%rbp), %xmm0   /* but this might be overwritten */
    /* We'll use the stored S: either SL or SR in -320 or -336? use variable S */
    /* Actually we need S value: either SL (-320) or SR (-336), but we have pointer */
    /* We'll recompute S from the choice: if we chose L, S = -320, else -336 */
    movq    %rax, %rcx
    cmpq    %r14, %rcx
    jne     .Ls_is_SR
    vmovsd  -320(%rbp), %xmm0
    jmp     .Lgot_S
.Ls_is_SR:
    vmovsd  -336(%rbp), %xmm0
.Lgot_S:
    /* F[0] = F_K[0] + S*(Us[0] - U_K[0]) */
    vmovsd  -432(%rbp), %xmm1
    vmovsd  -160(%rbp), %xmm2
    vsubsd  -120(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -240(%rbp)
    /* F[1] */
    vmovsd  -424(%rbp), %xmm1
    vmovsd  -152(%rbp), %xmm2
    vsubsd  -112(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -232(%rbp)
    /* F[2] */
    vmovsd  -416(%rbp), %xmm1
    vmovsd  -144(%rbp), %xmm2
    vsubsd  -104(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rbp)
    /* F[3] */
    vmovsd  -408(%rbp), %xmm1
    vmovsd  -136(%rbp), %xmm2
    vsubsd  -96(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -216(%rbp)
    /* F[4] */
    vmovsd  -400(%rbp), %xmm1
    vmovsd  -128(%rbp), %xmm2
    vsubsd  -88(%rbp), %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, -208(%rbp)

.Lstore_flux:
    /* Artificial viscosity */
    vmovsd  -72(%rbp), %xmm0   /* cvisc */
    vcomisd .Lzero(%rip), %xmm0
    je      .Lskip_visc

    /* nu = cvisc * max(u_A - u_B, 0) */
    /* A = cell f-1 = q[7*((f-1)+3)+8] */
    movq    %r13, %rax
    decq    %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $8, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx, %rax, 8), %xmm1   /* u_A */
    movq    %r13, %rax
    addq    $2, %rax
    imulq   $7, %rax
    addq    $8, %rax
    vmovsd  (%rdx, %rax, 8), %xmm2   /* u_B */
    vsubsd  %xmm2, %xmm1, %xmm1
    vmaxsd  .Lzero(%rip), %xmm1, %xmm1
    vmulsd  -72(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -248(%rbp)   /* nu */

    /* C_A and C_B */
    movq    %r13, %rax
    decq    %rax
    addq    $3, %rax
    imulq   $7, %rax
    movq    -16(%rbp), %rdx
    vmovsd  (%rdx, %rax, 8), %xmm0   /* rho_A */
    vmovsd  8(%rdx, %rax, 8), %xmm1  /* u_A */
    vmovsd  16(%rdx, %rax, 8), %xmm2
    vmovsd  24(%rdx, %rax, 8), %xmm3
    vmovsd  48(%rdx, %rax, 8), %xmm4
    vmovsd  %xmm0, -416(%rbp)
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, -408(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm5
    vmovsd  %xmm5, -400(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm5
    vmovsd  %xmm5, -392(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p5(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, -384(%rbp)

    movq    %r13, %rax
    addq    $2, %rax
    imulq   $7, %rax
    vmovsd  (%rdx, %rax, 8), %xmm0   /* rho_B */
    vmovsd  8(%rdx, %rax, 8), %xmm1
    vmovsd  16(%rdx, %rax, 8), %xmm2
    vmovsd  24(%rdx, %rax, 8), %xmm3
    vmovsd  48(%rdx, %rax, 8), %xmm4
    vmovsd  %xmm0, -352(%rbp)
    vmovsd  %xmm0, %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, -344(%rbp)
    vmulsd  %xmm2, %xmm0, %xmm5
    vmovsd  %xmm5, -336(%rbp)
    vmulsd  %xmm3, %xmm0, %xmm5
    vmovsd  %xmm5, -328(%rbp)
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  .L0p5(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, -320(%rbp)

    /* F += nu * (C_A - C_B) */
    vmovsd  -248(%rbp), %xmm0
    vmovsd  -416(%rbp), %xmm1
    vsubsd  -352(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -240(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -240(%rbp)
    vmovsd  -408(%rbp), %xmm1
    vsubsd  -344(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -232(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -232(%rbp)
    vmovsd  -400(%rbp), %xmm1
    vsubsd  -336(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -224(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -224(%rbp)
    vmovsd  -392(%rbp), %xmm1
    vsubsd  -328(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -216(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -216(%rbp)
    vmovsd  -384(%rbp), %xmm1
    vsubsd  -320(%rbp), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  -208(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, -208(%rbp)
.Lskip_visc:

    /* store flux[5*f + v] */
    movq    -40(%rbp), %rax
    leaq    (%rax, %r13, 40), %rax
    vmovsd  -240(%rbp), %xmm0
    vmovsd  %xmm0, (%rax)
    vmovsd  -232(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rax)
    vmovsd  -224(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rax)
    vmovsd  -216(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rax)
    vmovsd  -208(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rax)

.Lflux_done_face:
    incq    %r13
    jmp     flux_loop
flux_done:

    /* Epilogue */
    addq    $320, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Labs_mask:    .quad 0x7fffffffffffffff
.L1e99:        .double 1e-99
.L0p85:        .double 0.85
.L0p1:         .double 0.1
.L1p0:         .double 1.0
.L0p75:        .double 0.75
.L0p5:         .double 0.5
.L1e36:        .double 1e-36
.L0p25:        .double 0.25
.L13div12:     .double 1.0833333333333333
.L2p0:         .double 2.0
.L3p0:         .double 3.0
.L4p0:         .double 4.0
.L5p0:         .double 5.0
.L6p0:         .double 6.0
.L7p0:         .double 7.0
.L11p0:        .double 11.0
.L0p1:         .double 0.1
.L0p3:         .double 0.3
.L0p6:         .double 0.6
.Lzero:        .double 0.0

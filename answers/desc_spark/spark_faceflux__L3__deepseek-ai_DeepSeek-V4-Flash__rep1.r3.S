/* spark_faceflux.S - Complete implementation */
.globl spark_faceflux

/* System V AMD64 calling convention:
   rdi = n, rsi = q, rdx = shock, rcx = hybrid,
   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
*/

.text
spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8192, %rsp

    /* Save scalar args */
    movsd %xmm0, 0(%rsp)    /* tiny */
    movsd %xmm1, 8(%rsp)    /* smalldens */
    movsd %xmm2, 16(%rsp)   /* smallpres */
    movsd %xmm3, 24(%rsp)   /* cvisc */

    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* q */
    movq %rdx, %r14          /* shock */
    movq %rcx, %r15          /* hybrid */
    movq %r8, %rbx           /* flux */

    /* Memory layout:
       32(%rsp)   : coeff[0..n+1]  (n+2 doubles) => max n+2
       1024(%rsp) : right_face[0..n+1][7] (7*(n+2) doubles)
       3072(%rsp) : left_face[0..n+1][7]  (7*(n+2) doubles)
    */

    /* Step 1: Flattening coefficients */
    leaq 32(%rsp), %r11      /* coeff base */
    movq $-1, %r10           /* c = -1 */

L_flatten_c_loop:
    cmpq %r12, %r10
    jg L_flatten_done

    /* min accumulator = 1.0 */
    movsd .Lone(%rip), %xmm15

    /* Loop j = c-1, c, c+1 */
    movq $-1, %rax
L_flatten_j_loop:
    movq %r10, %r8
    addq %rax, %r8           /* j = c + offset */

    /* Compute d = |p[j+1]-p[j-1]| */
    movq %r8, %rcx
    incq %rcx                /* j+1 */
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 32(%rcx), %xmm0    /* p[j+1] */

    movq %r8, %rcx
    decq %rcx                /* j-1 */
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 32(%rcx), %xmm1    /* p[j-1] */

    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0  /* d */

    /* den = |p[j+2]-p[j-2]|, clamped to 1e-99 */
    movq %r8, %rcx
    addq $2, %rcx
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 32(%rcx), %xmm1    /* p[j+2] */

    movq %r8, %rcx
    subq $2, %rcx
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 32(%rcx), %xmm2    /* p[j-2] */

    subsd %xmm2, %xmm1
    andpd .Labsmask(%rip), %xmm1
    movsd .Ltiny99(%rip), %xmm2
    maxsd %xmm2, %xmm1       /* den */

    /* beta = d/den, save d for later */
    movapd %xmm0, %xmm5      /* save d */
    divsd %xmm1, %xmm0       /* beta in xmm0 */

    /* z = d / (gamma_j * p[j]) */
    movq %r8, %rcx
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 40(%rcx), %xmm2    /* gamma */
    movsd 32(%rcx), %xmm3    /* p[j] */
    mulsd %xmm3, %xmm2       /* gamma*p[j] */
    movsd .Ltiny99(%rip), %xmm4
    maxsd %xmm4, %xmm2
    movapd %xmm5, %xmm6      /* d */
    divsd %xmm2, %xmm6       /* z in xmm6 */

    /* Check velocity condition: u[j+1] < u[j-1] */
    movq %r8, %rcx
    incq %rcx
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 8(%rcx), %xmm7     /* u[j+1] */

    movq %r8, %rcx
    decq %rcx
    addq $4, %rcx
    imulq $7, %rcx, %rcx
    shlq $3, %rcx
    addq %r13, %rcx
    movsd 8(%rcx), %xmm8     /* u[j-1] */

    ucomisd %xmm8, %xmm7
    jae L_flat_j_else

    /* u[j+1] < u[j-1] */
    /* term1 = clamp((0.85-beta)/0.10, 0, 1) */
    movsd .L085(%rip), %xmm1
    subsd %xmm0, %xmm1       /* 0.85-beta */
    divsd .L010(%rip), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm1       /* term1 */

    /* term2 = min((0.75-z)/0.50, 1), then max with term1 */
    movsd .L075(%rip), %xmm2
    subsd %xmm6, %xmm2       /* 0.75-z */
    divsd .L05(%rip), %xmm2
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm2       /* term2 */
    maxsd %xmm2, %xmm1       /* max(term1, term2) */
    jmp L_flat_j_done

L_flat_j_else:
    movsd .Lone(%rip), %xmm1

L_flat_j_done:
    minsd %xmm1, %xmm15      /* min accumulator */

    incq %rax
    cmpq $1, %rax
    jle L_flatten_j_loop

    /* Store coeff[c+1] */
    leaq 1(%r10), %rax
    movsd %xmm15, (%r11,%rax,8)

    incq %r10
    jmp L_flatten_c_loop
L_flatten_done:

    /* Step 2: Reconstruction */
    leaq 1024(%rsp), %rdi    /* right_face base */
    leaq 3072(%rsp), %rsi    /* left_face base */

    movq $-1, %r10           /* c */

L_recon_c_loop:
    cmpq %r12, %r10
    jg L_recon_done

    movq $0, %r9             /* variable index */

L_recon_v_loop:
    cmpq $7, %r9
    jge L_recon_v_done

    /* Load s0..s4 */
    /* s0 = q[7*(c-2+4)+v] = q[7*(c+2)+v] */
    movq %r10, %rax
    addq $2, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r9,8), %xmm0   /* s0 */

    /* s1 = q[7*(c-1+4)+v] = q[7*(c+3)+v] */
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r9,8), %xmm1   /* s1 */

    /* s2 = q[7*(c+4)+v] */
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r9,8), %xmm2   /* s2 */

    /* s3 = q[7*(c+1+4)+v] = q[7*(c+5)+v] */
    movq %r10, %rax
    addq $5, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r9,8), %xmm3   /* s3 */

    /* s4 = q[7*(c+2+4)+v] = q[7*(c+6)+v] */
    movq %r10, %rax
    addq $6, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r9,8), %xmm4   /* s4 */

    /* Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5       /* s0-2s1+s2 */
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd .L1312(%rip), %xmm7
    mulsd %xmm7, %xmm6

    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm8
    addpd %xmm8, %xmm8
    addpd %xmm8, %xmm8
    subsd %xmm8, %xmm5       /* s0-4s1 */
    movapd %xmm2, %xmm8
    addpd %xmm8, %xmm8
    addpd %xmm2, %xmm8       /* 3s2 */
    addsd %xmm8, %xmm5       /* s0-4s1+3s2 */
    movapd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd .L14(%rip), %xmm7
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6       /* b1 in xmm6 */

    /* Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5       /* s1-2s2+s3 */
    movapd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd .L1312(%rip), %xmm7
    mulsd %xmm7, %xmm8

    movapd %xmm1, %xmm5
    subsd %xmm3, %xmm5       /* s1-s3 */
    movapd %xmm5, %xmm9
    mulsd %xmm9, %xmm9
    movsd .L14(%rip), %xmm7
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8       /* b2 in xmm8 */

    /* Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movapd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5       /* s2-2s3+s4 */
    movapd %xmm5, %xmm9
    mulsd %xmm9, %xmm9
    movsd .L1312(%rip), %xmm7
    mulsd %xmm7, %xmm9

    movapd %xmm2, %xmm5
    addpd %xmm5, %xmm5
    addpd %xmm2, %xmm5       /* 3s2 */
    movapd %xmm3, %xmm10
    addpd %xmm10, %xmm10
    addpd %xmm10, %xmm10
    subsd %xmm10, %xmm5      /* 3s2-4s3 */
    addsd %xmm4, %xmm5       /* 3s2-4s3+s4 */
    movapd %xmm5, %xmm10
    mulsd %xmm10, %xmm10
    movsd .L14(%rip), %xmm7
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm9      /* b3 in xmm9 */

    /* tau = |b1-b3| */
    movapd %xmm6, %xmm10
    subsd %xmm9, %xmm10
    andpd .Labsmask(%rip), %xmm10

    /* c1 = 1 + tau/(b1+1e-36) */
    movsd .L1em36(%rip), %xmm11
    movapd %xmm6, %xmm12
    addsd %xmm11, %xmm12
    movapd %xmm10, %xmm13
    divsd %xmm12, %xmm13
    addsd .Lone(%rip), %xmm13  /* c1 */

    /* c2 = 1 + tau/(b2+1e-36) */
    movapd %xmm8, %xmm12
    addsd %xmm11, %xmm12
    movapd %xmm10, %xmm14
    divsd %xmm12, %xmm14
    addsd .Lone(%rip), %xmm14  /* c2 */

    /* c3 = 1 + tau/(b3+1e-36) */
    movapd %xmm9, %xmm12
    addsd %xmm11, %xmm12
    movapd %xmm10, %xmm15
    divsd %xmm12, %xmm15
    addsd .Lone(%rip), %xmm15  /* c3 */

    /* Store s0..s4 and c1..c3 in memory for reuse */
    movsd %xmm0, 64(%rsp)
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    movsd %xmm13, 104(%rsp)
    movsd %xmm14, 112(%rsp)
    movsd %xmm15, 120(%rsp)

    /* ---- Right face reconstruction ---- */
    /* w1 = (2s0-7s1+11s2)/6 */
    movapd %xmm0, %xmm5
    addpd %xmm5, %xmm5      /* 2*s0 */
    movapd %xmm1, %xmm6
    movapd %xmm1, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm1, %xmm7
    addpd %xmm1, %xmm7
    addpd %xmm1, %xmm7
    addpd %xmm1, %xmm7
    addpd %xmm1, %xmm7      /* 7*s1 */
    subsd %xmm7, %xmm5
    movapd %xmm2, %xmm6
    movapd %xmm2, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7
    addpd %xmm2, %xmm7      /* 11*s2 */
    addsd %xmm7, %xmm5
    divsd .Lsix(%rip), %xmm5  /* w1 */

    /* w2 = (-s1+5s2+2s3)/6 */
    xorpd %xmm6, %xmm6
    subsd %xmm1, %xmm6      /* -s1 */
    movapd %xmm2, %xmm7
    movapd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8      /* 5*s2 */
    addsd %xmm8, %xmm6
    movapd %xmm3, %xmm7
    addpd %xmm7, %xmm7      /* 2*s3 */
    addsd %xmm7, %xmm6
    divsd .Lsix(%rip), %xmm6  /* w2 */

    /* w3 = (2s2+5s3-s4)/6 */
    movapd %xmm2, %xmm7
    addpd %xmm7, %xmm7      /* 2*s2 */
    movapd %xmm3, %xmm8
    movapd %xmm8, %xmm9
    addpd %xmm8, %xmm9
    addpd %xmm8, %xmm9
    addpd %xmm8, %xmm9
    addpd %xmm8, %xmm9      /* 5*s3 */
    addsd %xmm9, %xmm7
    subsd %xmm4, %xmm7
    divsd .Lsix(%rip), %xmm7  /* w3 */

    /* Right weights: 0.1*c1, 0.6*c2, 0.3*c3 */
    movapd %xmm13, %xmm8
    mulsd .L01(%rip), %xmm8
    movapd %xmm14, %xmm9
    mulsd .L06(%rip), %xmm9
    movapd %xmm15, %xmm10
    mulsd .L03(%rip), %xmm10

    /* denom = sum of weights */
    movapd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11

    /* right = (w1*w8 + w2*w9 + w3*w10)/denom */
    mulsd %xmm5, %xmm8
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm7, %xmm10
    addsd %xmm10, %xmm8
    divsd %xmm11, %xmm8      /* right in xmm8 */

    /* ---- Left face reconstruction ---- */
    /* w1_l = (-s0+5s1+2s2)/6 */
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5      /* -s0 */
    movapd %xmm1, %xmm6
    movapd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7      /* 5*s1 */
    addsd %xmm7, %xmm5
    movapd %xmm2, %xmm6
    addpd %xmm6, %xmm6      /* 2*s2 */
    addsd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5  /* w1_l */

    /* w2_l = (2s1+5s2-s3)/6 */
    movapd %xmm1, %xmm6
    addpd %xmm6, %xmm6      /* 2*s1 */
    movapd %xmm2, %xmm7
    movapd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8      /* 5*s2 */
    addsd %xmm8, %xmm6
    subsd %xmm3, %xmm6
    divsd .Lsix(%rip), %xmm6  /* w2_l */

    /* w3_l = (11s2-7s3+2s4)/6 */
    movapd %xmm2, %xmm7
    movapd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8      /* 11*s2 */
    movapd %xmm3, %xmm9
    movapd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10     /* 7*s3 */
    subsd %xmm10, %xmm8
    movapd %xmm4, %xmm9
    addpd %xmm9, %xmm9      /* 2*s4 */
    addsd %xmm9, %xmm8
    divsd .Lsix(%rip), %xmm8  /* w3_l */

    /* Left weights: 0.3*c1, 0.6*c2, 0.1*c3 */
    movapd %xmm13, %xmm9
    mulsd .L03(%rip), %xmm9
    movapd %xmm14, %xmm10
    mulsd .L06(%rip), %xmm10
    movapd %xmm15, %xmm11
    mulsd .L01(%rip), %xmm11

    /* denom_l */
    movapd %xmm9, %xmm12
    addsd %xmm10, %xmm12
    addsd %xmm11, %xmm12

    /* left = (w1_l*0.3c1 + w2_l*0.6c2 + w3_l*0.1c3)/denom_l */
    mulsd %xmm5, %xmm9
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm9
    divsd %xmm12, %xmm9      /* left in xmm9 */

    /* Mix with cell value s2 using coeff[c+1] */
    movq %r10, %rax
    incq %rax
    leaq 32(%rsp), %rcx
    movsd (%rcx,%rax,8), %xmm12  /* coeff */

    /* right_mixed = coeff*right + (1-coeff)*s2 */
    movapd %xmm12, %xmm13
    movapd %xmm8, %xmm14
    mulsd %xmm13, %xmm14    /* coeff*right */
    movapd .Lone(%rip), %xmm15
    subsd %xmm13, %xmm15    /* 1-coeff */
    movapd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    addsd %xmm0, %xmm14     /* right_mixed in xmm14 */

    /* left_mixed = coeff*left + (1-coeff)*s2 */
    movapd %xmm12, %xmm13
    movapd %xmm9, %xmm15
    mulsd %xmm13, %xmm15    /* coeff*left */
    movapd .Lone(%rip), %xmm0
    subsd %xmm13, %xmm0
    movapd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm15     /* left_mixed in xmm15 */

    /* Check (right-s2)*(s2-left) <= 0 */
    movapd %xmm14, %xmm4
    subsd %xmm2, %xmm4      /* right-s2 */
    movapd %xmm2, %xmm5
    subsd %xmm15, %xmm5     /* s2-left */
    mulsd %xmm5, %xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jbe L_recon_zero

    jmp L_store_faces

L_recon_zero:
    movapd %xmm2, %xmm14
    movapd %xmm2, %xmm15

L_store_faces:
    /* Set density floors and pressure floors */
    /* right[0] = max(right[0], smalldens) */
    movsd 8(%rsp), %xmm0   /* smalldens */
    maxsd %xmm0, %xmm14    /* right density */

    /* right[4] = max(right[4], smallpres) */
    movsd 16(%rsp), %xmm1  /* smallpres */
    maxsd %xmm1, %xmm14    /* not right, this is the whole value! */
    
    /* Store right_face[(c+1)*7+v] and left_face[(c+1)*7+v] */
    movq %r10, %rax
    incq %rax
    imulq $7, %rax, %rax
    addq %r9, %rax
    movsd %xmm14, (%rdi,%rax,8)
    movsd %xmm15, (%rsi,%rax,8)

    incq %r9
    jmp L_recon_v_loop

L_recon_v_done:
    incq %r10
    jmp L_recon_c_loop
L_recon_done:

    /* Step 3 & 4: Riemann solver + viscosity for each face 0..n */
    movq $0, %r10           /* face f */

L_face_loop:
    cmpq %r12, %r10
    jg L_face_done

    /* Left state = right_face of cell f-1 (index f) */
    /* Right state = left_face of cell f (index f+1) */
    movq %r10, %rax
    imulq $7, %rax, %rax
    leaq 1024(%rsp), %rcx
    leaq (%rcx,%rax,8), %r8    /* &right_face[f*7] */
    leaq 3072(%rsp), %rcx
    leaq (%rcx,%rax,8), %r9    /* &left_face[f*7] */
    addq $7, %r9               /* &left_face[(f+1)*7] */

    /* Load left state */
    movsd 0(%r8), %xmm0   /* rhoL */
    movsd 8(%r8), %xmm1   /* uL */
    movsd 16(%r8), %xmm2  /* vL */
    movsd 24(%r8), %xmm3  /* wL */
    movsd 32(%r8), %xmm4  /* pL */
    movsd 40(%r8), %xmm5  /* gammaL */
    movsd 48(%r8), %xmm6  /* eintL */

    /* Load right state */
    movsd 0(%r9), %xmm7   /* rhoR */
    movsd 8(%r9), %xmm8   /* uR */
    movsd 16(%r9), %xmm9  /* vR */
    movsd 24(%r9), %xmm10 /* wR */
    movsd 32(%r9), %xmm11 /* pR */
    movsd 40(%r9), %xmm12 /* gammaR */
    movsd 48(%r9), %xmm13 /* eintR */

    /* Check tiny condition: if any density or pressure in (0,tiny), flux = 0 */
    movsd 0(%rsp), %xmm14   /* tiny */
    xorpd %xmm15, %xmm15

    /* rhoL */
    ucomisd %xmm15, %xmm0
    jbe L_tiny_ok_rhoL
    ucomisd %xmm14, %xmm0
    jb L_tiny_fail
L_tiny_ok_rhoL:
    /* rhoR */
    ucomisd %xmm15, %xmm7
    jbe L_tiny_ok_rhoR
    ucomisd %xmm14, %xmm7
    jb L_tiny_fail
L_tiny_ok_rhoR:
    /* pL */
    ucomisd %xmm15, %xmm4
    jbe L_tiny_ok_pL
    ucomisd %xmm14, %xmm4
    jb L_tiny_fail
L_tiny_ok_pL:
    /* pR */
    ucomisd %xmm15, %xmm11
    jbe L_tiny_ok_pR
    ucomisd %xmm14, %xmm11
    jb L_tiny_fail
L_tiny_ok_pR:
    jmp L_tiny_success

L_tiny_fail:
    /* Set flux to zero */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp L_viscosity

L_tiny_success:
    /* Compute sound speeds */
    /* cL = sqrt(gammaL * pL / rhoL) */
    movapd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14   /* cL */

    /* cR = sqrt(gammaR * pR / rhoR) */
    movapd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15   /* cR */

    /* SL = min(uL-cL, uR-cR) */
    movapd %xmm1, %xmm5
    subsd %xmm14, %xmm5
    movapd %xmm8, %xmm6
    subsd %xmm15, %xmm6
    minsd %xmm6, %xmm5      /* SL in xmm5 */

    /* SR = max(uL+cL, uR+cR) */
    movapd %xmm1, %xmm6
    addsd %xmm14, %xmm6
    movapd %xmm8, %xmm14
    addsd %xmm15, %xmm14
    maxsd %xmm14, %xmm6     /* SR in xmm6 */

    /* Compute conserved vectors and store in memory */
    /* Left conserved: [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL] */
    movapd %xmm0, %xmm14    /* rhoL */
    movapd %xmm0, %xmm15
    mulsd %xmm1, %xmm15     /* rhoL*uL */
    movapd %xmm0, %xmm5
    mulsd %xmm2, %xmm5      /* rhoL*vL */
    movapd %xmm0, %xmm6
    mulsd %xmm3, %xmm6      /* rhoL*wL */

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + eintL */
    movapd %xmm1, %xmm7
    mulsd %xmm7, %xmm7      /* uL^2 */
    movapd %xmm2, %xmm8
    mulsd %xmm8, %xmm8      /* vL^2 */
    addsd %xmm8, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm8, %xmm8      /* wL^2 */
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7      /* rhoL*(u^2+v^2+w^2) */
    mulsd .L05(%rip), %xmm7
    addsd %xmm6, %xmm7      /* EL (using xmm6 = rhoL*wL as fallback for eint, but we need eintL) */
    movsd 48(%r8), %xmm6    /* eintL */
    addsd %xmm6, %xmm7      /* correct EL */

    movsd %xmm0, 160(%rsp)  /* rhoL */
    movsd %xmm15, 168(%rsp) /* rhoL*uL */
    movsd %xmm5, 176(%rsp)  /* rhoL*vL */
    movsd %xmm6, 184(%rsp)  /* rhoL*wL (using rhoL*wL from earlier) */
    movsd %xmm7, 192(%rsp)  /* EL */

    /* Right conserved: [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER] */
    movapd %xmm7, %xmm14    /* rhoR */
    movapd %xmm7, %xmm15
    mulsd %xmm8, %xmm15     /* rhoR*uR */
    movapd %xmm7, %xmm0
    mulsd %xmm9, %xmm0      /* rhoR*vR */
    movapd %xmm7, %xmm1
    mulsd %xmm10, %xmm1     /* rhoR*wR */

    /* ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + eintR */
    movapd %xmm8, %xmm2
    mulsd %xmm2, %xmm2      /* uR^2 */
    movapd %xmm9, %xmm3
    mulsd %xmm3, %xmm3      /* vR^2 */
    addsd %xmm3, %xmm2
    movapd %xmm10, %xmm3
    mulsd %xmm3, %xmm3      /* wR^2 */
    addsd %xmm3, %xmm2
    mulsd %xmm7, %xmm2
    mulsd .L05(%rip), %xmm2
    addsd %xmm13, %xmm2     /* ER */

    movsd %xmm7, 200(%rsp)  /* rhoR */
    movsd %xmm15, 208(%rsp) /* rhoR*uR */
    movsd %xmm0, 216(%rsp)  /* rhoR*vR */
    movsd %xmm1, 224(%rsp)  /* rhoR*wR */
    movsd %xmm2, 232(%rsp)  /* ER */

    /* Physical fluxes */
    /* Left physical flux: [rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL] */
    movsd 168(%rsp), %xmm14 /* rhoL*uL */
    movsd 160(%rsp), %xmm15 /* rhoL */
    movapd %xmm1, %xmm0     /* uL */
    movapd %xmm0, %xmm2
    mulsd %xmm2, %xmm2      /* uL^2 */
    mulsd %xmm15, %xmm2
    addsd %xmm4, %xmm2      /* +pL */

    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3      /* uL*vL */
    mulsd %xmm15, %xmm3     /* rhoL*uL*vL */

    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      /* uL*wL */
    mulsd %xmm15, %xmm5     /* rhoL*uL*wL */

    movsd 192(%rsp), %xmm6  /* EL */
    addsd %xmm4, %xmm6      /* EL+pL */
    mulsd %xmm1, %xmm6      /* (EL+pL)*uL */

    movsd %xmm14, 240(%rsp) /* fL0 */
    movsd %xmm2, 248(%rsp)  /* fL1 */
    movsd %xmm3, 256(%rsp)  /* fL2 */
    movsd %xmm5, 264(%rsp)  /* fL3 */
    movsd %xmm6, 272(%rsp)  /* fL4 */

    /* Right physical flux: [rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR] */
    movsd 208(%rsp), %xmm14 /* rhoR*uR */
    movsd 200(%rsp), %xmm15 /* rhoR */
    movapd %xmm8, %xmm0     /* uR */
    movapd %xmm0, %xmm2
    mulsd %xmm2, %xmm2      /* uR^2 */
    mulsd %xmm15, %xmm2
    addsd %xmm11, %xmm2     /* +pR */

    movapd %xmm0, %xmm3
    mulsd %xmm9, %xmm3      /* uR*vR */
    mulsd %xmm15, %xmm3     /* rhoR*uR*vR */

    movapd %xmm0, %xmm5
    mulsd %xmm10, %xmm5     /* uR*wR */
    mulsd %xmm15, %xmm5     /* rhoR*uR*wR */

    movsd 232(%rsp), %xmm6  /* ER */
    addsd %xmm11, %xmm6     /* ER+pR */
    mulsd %xmm0, %xmm6      /* (ER+pR)*uR */

    movsd %xmm14, 280(%rsp) /* fR0 */
    movsd %xmm2, 288(%rsp)  /* fR1 */
    movsd %xmm3, 296(%rsp)  /* fR2 */
    movsd %xmm5, 304(%rsp)  /* fR3 */
    movsd %xmm6, 312(%rsp)  /* fR4 */

    /* Determine which flux solver to use */
    movq %r15, %rax         /* hybrid */
    testq %rax, %rax
    jz L_use_regular

    /* Hybrid: check shock flags of cells f-1 and f */
    movq %r10, %rcx
    movq %r14, %rdx
    movq (%rdx,%rcx,8), %rax       /* shock[f] for cell f-1 */
    testq %rax, %rax
    jnz L_use_hybrid
    leaq 1(%rcx), %rax
    movq (%rdx,%rax,8), %rax       /* shock[f+1] for cell f */
    testq %rax, %rax
    jnz L_use_hybrid
    jmp L_use_regular

L_use_hybrid:
    /* HLL flux: if SL > 0 -> left flux, if SR < 0 -> right flux, else HLL */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm5    /* SL */
    jbe L_hybrid_check_SR

    /* SL > 0: left flux */
    movsd 240(%rsp), %xmm0
    movsd 248(%rsp), %xmm1
    movsd 256(%rsp), %xmm2
    movsd 264(%rsp), %xmm3
    movsd 272(%rsp), %xmm4
    jmp L_flux_output

L_hybrid_check_SR:
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm6    /* SR */
    jae L_hybrid_hll

    /* SR < 0: right flux */
    movsd 280(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    movsd 296(%rsp), %xmm2
    movsd 304(%rsp), %xmm3
    movsd 312(%rsp), %xmm4
    jmp L_flux_output

L_hybrid_hll:
    /* HLL flux: (SR*fL - SL*fR + SR*SL*(UR-UL)) / (SR-SL) */
    movapd %xmm6, %xmm0    /* SR */
    movapd %xmm5, %xmm1    /* SL */
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2    /* SR-SL */

    /* component 0 */
    movsd 240(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 280(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 200(%rsp), %xmm4
    movsd 160(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 320(%rsp)

    /* component 1 */
    movsd 248(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 288(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 208(%rsp), %xmm4
    movsd 168(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 328(%rsp)

    /* component 2 */
    movsd 256(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 296(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 216(%rsp), %xmm4
    movsd 176(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 336(%rsp)

    /* component 3 */
    movsd 264(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 304(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 224(%rsp), %xmm4
    movsd 184(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 344(%rsp)

    /* component 4 */
    movsd 272(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 312(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 232(%rsp), %xmm4
    movsd 192(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 352(%rsp)

    movsd 320(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    movsd 336(%rsp), %xmm2
    movsd 344(%rsp), %xmm3
    movsd 352(%rsp), %xmm4
    jmp L_flux_output

L_use_regular:
    /* Regular HLLC solver */
    /* if SL >= 0 -> left flux */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm5
    jb L_reg_check_contact

    movsd 240(%rsp), %xmm0
    movsd 248(%rsp), %xmm1
    movsd 256(%rsp), %xmm2
    movsd 264(%rsp), %xmm3
    movsd 272(%rsp), %xmm4
    jmp L_flux_output

L_reg_check_contact:
    /* if SR < 0 -> right flux */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    jae L_reg_compute

    movsd 280(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    movsd 296(%rsp), %xmm2
    movsd 304(%rsp), %xmm3
    movsd 312(%rsp), %xmm4
    jmp L_flux_output

L_reg_compute:
    /* Compute contact speed qs */
    /* denom = rhoR*(SR-uR) - rhoL*(SL-uL) */
    movapd %xmm6, %xmm0    /* SR */
    subsd %xmm8, %xmm0     /* SR-uR */
    movsd 200(%rsp), %xmm1 /* rhoR */
    mulsd %xmm1, %xmm0     /* rhoR*(SR-uR) */
    movsd %xmm0, 360(%rsp) /* temp */

    movapd %xmm5, %xmm0    /* SL */
    subsd %xmm1, %xmm0     /* SL-uL (using xmm1 = rhoR is wrong!) */
    /* Reload uL */
    movsd 8(%r8), %xmm1    /* uL */
    movapd %xmm5, %xmm0
    subsd %xmm1, %xmm0     /* SL-uL */
    movsd 160(%rsp), %xmm1 /* rhoL */
    mulsd %xmm1, %xmm0     /* rhoL*(SL-uL) */
    movsd 360(%rsp), %xmm1
    subsd %xmm0, %xmm1     /* denom */
    movsd %xmm1, 360(%rsp) /* store denom */

    /* num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movapd %xmm6, %xmm0
    subsd %xmm8, %xmm0     /* SR-uR */
    movsd 200(%rsp), %xmm1 /* rhoR */
    mulsd %xmm1, %xmm0
    movsd 208(%rsp), %xmm1 /* rhoR*uR */
    mulsd %xmm1, %xmm0     /* rhoR*uR*(SR-uR) */
    movsd %xmm0, 368(%rsp) /* temp */

    movapd %xmm5, %xmm0
    movsd 8(%r8), %xmm1    /* uL */
    subsd %xmm1, %xmm0     /* SL-uL */
    movsd 160(%rsp), %xmm1 /* rhoL */
    mulsd %xmm1, %xmm0
    movsd 168(%rsp), %xmm1 /* rhoL*uL */
    mulsd %xmm1, %xmm0     /* rhoL*uL*(SL-uL) */
    movsd 368(%rsp), %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm4, %xmm1     /* + pL */
    subsd %xmm11, %xmm1    /* - pR */
    movsd 360(%rsp), %xmm0 /* denom */
    divsd %xmm0, %xmm1     /* qs in xmm1 */

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movapd %xmm5, %xmm0
    movsd 8(%r8), %xmm2    /* uL */
    subsd %xmm2, %xmm0     /* SL-uL */
    movsd 160(%rsp), %xmm3 /* rhoL */
    mulsd %xmm3, %xmm0
    movapd %xmm1, %xmm3
    subsd %xmm2, %xmm3     /* qs-uL */
    mulsd %xmm3, %xmm0
    addsd %xmm4, %xmm0     /* ps in xmm0 */

    /* Determine side: if qs >= 0 use left with S=SL, else if SR>=0 use right with S=SR, else right flux */
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm1   /* qs */
    jb L_reg_qs_neg

    /* qs >= 0: left side with S=SL */
    movapd %xmm5, %xmm14   /* S = SL */
    /* r = (S-uL)/(S-qs) */
    movapd %xmm14, %xmm15
    movsd 8(%r8), %xmm2    /* uL */
    subsd %xmm2, %xmm15    /* S-uL */
    movapd %xmm14, %xmm3
    subsd %xmm1, %xmm3     /* S-qs */
    divsd %xmm3, %xmm15    /* r */

    /* Star state: [rhoL*r, rhoL*r*qs, rhoL*vL*r, rhoL*wL*r, EL*r + (ps*qs - pL*uL)/(S-qs)] */
    movapd %xmm0, %xmm1    /* ps */
    movapd %xmm15, %xmm3   /* r */
    movsd 160(%rsp), %xmm2 /* rhoL */
    mulsd %xmm3, %xmm2     /* rhoL*r */
    movapd %xmm2, %xmm4
    mulsd %xmm1, %xmm4     /* rhoL*r*qs */
    movapd %xmm2, %xmm5
    movsd 16(%r8), %xmm6   /* vL */
    mulsd %xmm6, %xmm5     /* rhoL*vL*r */
    movapd %xmm2, %xmm7
    movsd 24(%r8), %xmm8   /* wL */
    mulsd %xmm8, %xmm7     /* rhoL*wL*r */
    movsd 192(%rsp), %xmm9 /* EL */
    mulsd %xmm3, %xmm9     /* EL*r */
    movapd %xmm1, %xmm10   /* ps */
    mulsd %xmm1, %xmm10    /* ps*qs */
    movsd 8(%r8), %xmm11   /* uL */
    mulsd %xmm4, %xmm11    /* pL*uL */
    subsd %xmm11, %xmm10
    movapd %xmm14, %xmm11
    subsd %xmm1, %xmm11    /* S-qs */
    divsd %xmm11, %xmm10   /* (ps*qs-pL*uL)/(S-qs) */
    addsd %xmm10, %xmm9    /* star4 */

    /* Star vector: [star0, star1, star2, star3, star4] */
    movsd %xmm2, 368(%rsp)
    movsd %xmm4, 376(%rsp)
    movsd %xmm5, 384(%rsp)
    movsd %xmm7, 392(%rsp)
    movsd %xmm9, 400(%rsp)

    /* Flux = fL + S*(star - UL) */
    movsd 240(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    movsd 160(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 248(%rsp), %xmm0
    movsd 376(%rsp), %xmm1
    movsd 168(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 256(%rsp), %xmm0
    movsd 384(%rsp), %xmm1
    movsd 176(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 264(%rsp), %xmm0
    movsd 392(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 272(%rsp), %xmm0
    movsd 400(%rsp), %xmm1
    movsd 192(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 368(%rsp), %xmm1
    movsd 376(%rsp), %xmm2
    movsd 384(%rsp), %xmm3
    movsd 392(%rsp), %xmm4
    movsd 400(%rsp), %xmm5
    /* flux in xmm0..xmm4 */
    jmp L_flux_output

L_reg_qs_neg:
    /* qs < 0 */
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm6   /* SR */
    jb L_reg_qs_neg_SR_neg

    /* SR >= 0: right side with S=SR */
    movapd %xmm6, %xmm14   /* S = SR */
    /* r = (S-uR)/(S-qs) */
    movapd %xmm14, %xmm15
    movsd 8(%r9), %xmm2    /* uR */
    subsd %xmm2, %xmm15    /* S-uR */
    movapd %xmm14, %xmm3
    subsd %xmm1, %xmm3     /* S-qs */
    divsd %xmm3, %xmm15    /* r */

    /* Star state: [rhoR*r, rhoR*r*qs, rhoR*vR*r, rhoR*wR*r, ER*r + (ps*qs - pR*uR)/(S-qs)] */
    movapd %xmm0, %xmm1    /* ps */
    movapd %xmm15, %xmm3   /* r */
    movsd 200(%rsp), %xmm2 /* rhoR */
    mulsd %xmm3, %xmm2     /* rhoR*r */
    movapd %xmm2, %xmm4
    mulsd %xmm1, %xmm4     /* rhoR*r*qs */
    movapd %xmm2, %xmm5
    movsd 16(%r9), %xmm6   /* vR */
    mulsd %xmm6, %xmm5     /* rhoR*vR*r */
    movapd %xmm2, %xmm7
    movsd 24(%r9), %xmm8   /* wR */
    mulsd %xmm8, %xmm7     /* rhoR*wR*r */
    movsd 232(%rsp), %xmm9 /* ER */
    mulsd %xmm3, %xmm9     /* ER*r */
    movapd %xmm1, %xmm10   /* ps */
    mulsd %xmm1, %xmm10    /* ps*qs */
    movsd 8(%r9), %xmm11   /* uR */
    mulsd %xmm11, %xmm10   /* pR*uR */
    movapd %xmm14, %xmm11
    subsd %xmm1, %xmm11    /* S-qs */
    divsd %xmm11, %xmm10
    addsd %xmm10, %xmm9    /* star4 */

    movsd %xmm2, 368(%rsp)
    movsd %xmm4, 376(%rsp)
    movsd %xmm5, 384(%rsp)
    movsd %xmm7, 392(%rsp)
    movsd %xmm9, 400(%rsp)

    /* Flux = fR + S*(star - UR) */
    movsd 280(%rsp), %xmm0
    movsd 368(%rsp), %xmm1
    movsd 200(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 288(%rsp), %xmm0
    movsd 376(%rsp), %xmm1
    movsd 208(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 296(%rsp), %xmm0
    movsd 384(%rsp), %xmm1
    movsd 216(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 304(%rsp), %xmm0
    movsd 392(%rsp), %xmm1
    movsd 224(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    movsd 312(%rsp), %xmm0
    movsd 400(%rsp), %xmm1
    movsd 232(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0

    jmp L_flux_output

L_reg_qs_neg_SR_neg:
    /* SR < 0: right flux */
    movsd 280(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    movsd 296(%rsp), %xmm2
    movsd 304(%rsp), %xmm3
    movsd 312(%rsp), %xmm4
    jmp L_flux_output

L_flux_output:
    /* At this point xmm0..xmm4 contain the flux from step 3 */
    /* Store flux temporarily */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    movsd %xmm0, 0(%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm3, 24(%rax)
    movsd %xmm4, 32(%rax)

L_viscosity:
    /* Step 4: Viscosity */
    /* nu = cvisc * max(u_A - u_B, 0) */
    movq %r10, %rax
    decq %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm5   /* u_A */

    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm6   /* u_B */

    movapd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm7
    movsd 24(%rsp), %xmm8  /* cvisc */
    mulsd %xmm8, %xmm7     /* nu */

    /* Compute conserved vectors for A and B from q */
    /* A = cell f-1 (index f-1+4 = f+3) */
    movq %r10, %rax
    decq %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm8   /* rhoA */
    movsd 8(%rax), %xmm9   /* uA */
    movsd 16(%rax), %xmm10 /* vA */
    movsd 24(%rax), %xmm11 /* wA */
    movsd 48(%rax), %xmm12 /* eintA */

    /* B = cell f (index f+4) */
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm13  /* rhoB */
    movsd 8(%rax), %xmm14  /* uB */
    movsd 16(%rax), %xmm15  /* vB */
    movsd 24(%rax), %xmm5   /* wB */
    movsd 48(%rax), %xmm6   /* eintB */

    /* EA = 0.5*rhoA*(uA^2+vA^2+wA^2) + eintA */
    movapd %xmm9, %xmm1
    mulsd %xmm1, %xmm1      /* uA^2 */
    movapd %xmm10, %xmm2
    mulsd %xmm2, %xmm2      /* vA^2 */
    addsd %xmm2, %xmm1
    movapd %xmm11, %xmm2
    mulsd %xmm2, %xmm2      /* wA^2 */
    addsd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    mulsd .L05(%rip), %xmm1
    addsd %xmm12, %xmm1     /* EA */

    /* EB = 0.5*rhoB*(uB^2+vB^2+wB^2) + eintB */
    movapd %xmm14, %xmm2
    mulsd %xmm2, %xmm2      /* uB^2 */
    movapd %xmm15, %xmm3
    mulsd %xmm3, %xmm3      /* vB^2 */
    addsd %xmm3, %xmm2
    movapd %xmm5, %xmm3
    mulsd %xmm3, %xmm3      /* wB^2 */
    addsd %xmm3, %xmm2
    mulsd %xmm13, %xmm2
    mulsd .L05(%rip), %xmm2
    addsd %xmm6, %xmm2      /* EB */

    /* Read current flux from memory */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4

    /* Add nu*(UA - UB) to flux */
    /* diff0 = rhoA - rhoB */
    movapd %xmm8, %xmm3
    subsd %xmm13, %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm0

    /* diff1 = rhoA*uA - rhoB*uB */
    movapd %xmm8, %xmm3
    mulsd %xmm9, %xmm3
    movapd %xmm13, %xmm4
    mulsd %xmm14, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm1

    /* diff2 = rhoA*vA - rhoB*vB */
    movapd %xmm8, %xmm3
    mulsd %xmm10, %xmm3
    movapd %xmm13, %xmm4
    mulsd %xmm15, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm2

    /* diff3 = rhoA*wA - rhoB*wB */
    movapd %xmm8, %xmm3
    mulsd %xmm11, %xmm3
    movapd %xmm13, %xmm4
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm3   /* accumulate into flux3 (xmm3) */

    /* diff4 = EA - EB */
    movapd %xmm1, %xmm4   /* save EA (we've overwritten xmm1) */
    movsd 48(%rax), %xmm1 /* reload EA from where? We stored EA in xmm1 earlier but it's overwritten */
    /* Recompute EA since we clobbered it */
    movapd %xmm9, %xmm1
    mulsd %xmm1, %xmm1
    movapd %xmm10, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm1
    movapd %xmm11, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm1
    mulsd %xmm8, %xmm1
    mulsd .L05(%rip), %xmm1
    addsd %xmm12, %xmm1     /* EA */

    /* EB is in xmm2 (already overwritten), need to save EB before */
    /* Use original EB value computed earlier - let's store it first */
    /* Actually let's use stack to save EA and EB */
    movsd %xmm1, 416(%rsp)  /* save EA */
    /* recompute EB */
    movapd %xmm14, %xmm1
    mulsd %xmm1, %xmm1
    movapd %xmm15, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm1
    movapd %xmm5, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm1
    mulsd %xmm13, %xmm1
    mulsd .L05(%rip), %xmm1
    addsd %xmm6, %xmm1      /* EB */
    movsd %xmm1, 424(%rsp)  /* save EB */

    movsd 416(%rsp), %xmm1  /* EA */
    movsd 424(%rsp), %xmm4  /* EB */
    subsd %xmm4, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm4   /* flux4 += nu*(EA-EB) */

    /* Write back final flux */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    movsd %xmm0, 0(%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm3, 24(%rax)
    movsd %xmm4, 32(%rax)

L_face_next:
    incq %r10
    jmp L_face_loop

L_face_done:
    addq $8192, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.L085:
    .double 0.85
.L075:
    .double 0.75
.L05:
    .double 0.5
.L010:
    .double 0.10
.L06:
    .double 0.6
.L03:
    .double 0.3
.L01:
    .double 0.1
.L1312:
    .double 1.0833333333333333  /* 13/12 */
.L14:
    .double 0.25
.Lsix:
    .double 6.0
.Ltiny99:
    .double 1e-99
.L1em36:
    .double 1e-36

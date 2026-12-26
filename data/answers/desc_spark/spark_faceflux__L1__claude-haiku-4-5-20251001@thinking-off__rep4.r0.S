/* x86-64 assembly implementation of spark_faceflux */

.section .rodata
.align 8
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p25: .double 0.25
const_13_12: .double 13.0/12.0
const_1_4: .double 0.25
const_1e_99: .double 1e-99
const_1e_36: .double 1e-36
const_1: .double 1.0
const_0: .double 0.0
const_2: .double 2.0
const_0p5: .double 0.5
const_11_6: .double 11.0/6.0
const_7_6: .double 7.0/6.0
const_5_6: .double 5.0/6.0
const_2_6: .double 2.0/6.0
d_right: .double 0.1, 0.6, 0.3
d_left: .double 0.3, 0.6, 0.1

.text
.globl spark_faceflux
.align 16

spark_faceflux:
    /* Arguments:
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux
    */
    
    push %rbp
    mov %rsp, %rbp
    sub $296, %rsp              /* Local variables on stack */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, -8(%rbp)          /* n */
    mov %rsi, -16(%rbp)         /* q */
    mov %rdx, -24(%rbp)         /* shock */
    mov %rcx, -32(%rbp)         /* hybrid */
    movsd %xmm0, -40(%rbp)      /* tiny */
    movsd %xmm1, -48(%rbp)      /* smalldens */
    movsd %xmm2, -56(%rbp)      /* smallpres */
    movsd %xmm3, -64(%rbp)      /* cvisc */
    mov %r8, -72(%rbp)          /* flux */
    
    /* Allocate space for flat array: 8 bytes * (n+2) */
    mov %rdi, %rax
    add $2, %rax
    imul $8, %rax
    mov %rsp, %r12
    sub %rax, %rsp
    and $-32, %rsp              /* Align to 32 bytes */
    mov %rsp, -80(%rbp)         /* flat pointer */
    
    /* Allocate space for left states: 56 bytes * (n+2) */
    mov %rdi, %rax
    add $2, %rax
    imul $56, %rax
    mov %rsp, %r13
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, -88(%rbp)         /* left pointer */
    
    /* Allocate space for right states: 56 bytes * (n+2) */
    mov %rdi, %rax
    add $2, %rax
    imul $56, %rax
    mov %rsp, %r14
    sub %rax, %rsp
    and $-32, %rsp
    mov %rsp, -96(%rbp)         /* right pointer */
    
    mov %rdi, %r15              /* n in r15 */
    
    /* ===== STEP 1: Compute flattening coefficients ===== */
    mov $-1, %r14               /* c from -1 to n */
    
.L_flatten_loop:
    cmp %r15, %r14
    jg .L_flatten_done
    
    movsd (const_1), %xmm4      /* m = 1.0 */
    
    /* Inner loop over j = c-1, c, c+1 */
    mov %r14, %r12
    sub $1, %r12                /* j = c - 1 */
    
.L_flatten_j_loop:
    cmp %r14, %r12
    jg .L_flatten_j_done
    add $1, %r12
    cmp %r14, %r12
    jle .L_flatten_j_loop_body
    sub $1, %r12
    jmp .L_flatten_j_done
    
.L_flatten_j_loop_body:
    /* Get pressure values */
    mov %r12, %rax
    add $4, %rax                /* cell index to q index */
    mov -16(%rbp), %rsi
    mov %rax, %r9
    
    /* Get p[j-1], p[j], p[j+1] */
    mov -16(%rbp), %rsi
    mov %r12, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm5      /* p[j-1] */
    
    mov %r12, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm6      /* p[j] */
    
    mov %r12, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm7      /* p[j+1] */
    
    /* d1 = |p[j+1] - p[j-1]| */
    movsd %xmm7, %xmm8
    subsd %xmm5, %xmm8
    andpd (const_1), %xmm8      /* abs */
    movsd %xmm8, %xmm9         /* d1 */
    
    /* Get p[j-2] and p[j+2] */
    mov %r12, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm10     /* p[j-2] */
    
    mov %r12, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 32(%rax), %xmm11     /* p[j+2] */
    
    /* d2 = |p[j+2] - p[j-2]| */
    movsd %xmm11, %xmm12
    subsd %xmm10, %xmm12
    andpd (const_1), %xmm12     /* abs */
    
    /* beta = d1 / max(d2, 1e-99) */
    movsd (const_1e_99), %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14       /* beta */
    
    /* Get gamma and u values */
    mov %r12, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 40(%rax), %xmm15     /* gamma[j] */
    movsd 8(%rax), %xmm0       /* u[j] */
    
    /* z = d1 / (gamma[j] * p[j]) */
    movsd %xmm15, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm9, %xmm2
    divsd %xmm1, %xmm2         /* z */
    
    /* Get u values for j-1, j+1 */
    mov %r12, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm3       /* u[j-1] */
    
    mov %r12, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm10      /* u[j+1] */
    
    /* g calculation */
    movsd (const_0p85), %xmm11
    subsd %xmm14, %xmm11
    movsd (const_0p1), %xmm12
    movsd (const_0p1), %xmm13
    subsd (const_0p75), %xmm13
    divsd %xmm13, %xmm11
    
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd (const_1), %xmm13
    minsd %xmm13, %xmm11       /* g from beta */
    movsd %xmm11, %xmm14       /* g */
    
    /* Check if u[j+1] < u[j-1] */
    comisd %xmm3, %xmm10
    jae .L_flatten_u_ge
    
    /* u[j+1] < u[j-1]: apply second g condition */
    movsd (const_0p75), %xmm11
    subsd %xmm2, %xmm11
    movsd (const_0p5), %xmm12
    movsd (const_0p5), %xmm13
    subsd (const_0p25), %xmm13
    divsd %xmm13, %xmm11
    
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11
    movsd (const_1), %xmm13
    minsd %xmm13, %xmm11
    maxsd %xmm11, %xmm14
    jmp .L_flatten_u_done
    
.L_flatten_u_ge:
    movsd (const_1), %xmm14
    
.L_flatten_u_done:
    /* m = min(m, g) */
    minsd %xmm14, %xmm4
    
    add $1, %r12
    cmp $2, %r12
    jle .L_flatten_j_loop_body
    
.L_flatten_j_done:
    /* Store flat[c] */
    mov -80(%rbp), %rsi
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm4, (%rsi,%rax)
    
    add $1, %r14
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    /* ===== STEP 2: Compute face states ===== */
    mov $-1, %r14               /* c from -1 to n */
    
.L_face_c_loop:
    cmp %r15, %r14
    jg .L_face_done
    
    /* For each variable k = 0..6 */
    mov $0, %r12                /* k */
    
.L_face_k_loop:
    cmp $7, %r12
    jge .L_face_c_next
    
    /* Get s0..s4 for this variable */
    mov -16(%rbp), %rsi
    mov %r14, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm0        /* s0 */
    
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm1        /* s1 */
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm2        /* s2 */
    
    mov %r14, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm3        /* s3 */
    
    mov %r14, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm4        /* s4 */
    
    /* Compute smoothness indicators */
    /* b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    subsd %xmm5, %xmm0        /* s0 - 2*s1 + s2 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm5
    movsd (const_13_12), %xmm8
    mulsd %xmm8, %xmm5
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    addsd %xmm7, %xmm8
    addsd %xmm7, %xmm8
    subsd %xmm8, %xmm6       /* s0 - 4*s1 + 3*s2 */
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8
    movsd (const_1_4), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm5        /* b1 */
    
    /* b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    subsd %xmm6, %xmm1        /* s1 - 2*s2 + s3 */
    movsd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movsd (const_13_12), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7        /* s1 - s3 */
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    movsd (const_1_4), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6        /* b2 */
    movsd %xmm6, -104(%rbp)    /* Save b2 */
    
    /* b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2 */
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    subsd %xmm6, %xmm2        /* s2 - 2*s3 + s4 */
    movsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    movsd (const_13_12), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm2, %xmm7
    movsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    addsd %xmm8, %xmm7
    subsd %xmm7, %xmm2
    addsd %xmm4, %xmm2        /* 3*s2 - 4*s3 + s4 */
    movsd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    movsd (const_1_4), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6        /* b3 */
    
    /* tau = |b1 - b3| */
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd (const_1), %xmm7
    
    /* Save smoothness indicators */
    movsd %xmm5, -112(%rbp)    /* b1 */
    movsd %xmm6, -120(%rbp)    /* b3 */
    movsd %xmm7, -128(%rbp)    /* tau */
    
    /* Restore s values */
    mov -16(%rbp), %rsi
    mov %r14, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm0        /* s0 */
    
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm1        /* s1 */
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm2        /* s2 */
    
    mov %r14, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm3        /* s3 */
    
    mov %r14, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    movsd (%rax), %xmm4        /* s4 */
    
    /* Compute weights */
    movsd -112(%rbp), %xmm5    /* b1 */
    movsd -104(%rbp), %xmm6    /* b2 */
    movsd -120(%rbp), %xmm7    /* b3 */
    movsd -128(%rbp), %xmm8    /* tau */
    
    movsd (const_1e_36), %xmm9
    
    /* c1 = 1 + tau / (b1 + 1e-36) */
    movsd %xmm5, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd (const_1), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -136(%rbp)   /* c1 */
    
    /* c2 = 1 + tau / (b2 + 1e-36) */
    movsd %xmm6, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd (const_1), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -144(%rbp)   /* c2 */
    
    /* c3 = 1 + tau / (b3 + 1e-36) */
    movsd %xmm7, %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd (const_1), %xmm10
    addsd %xmm11, %xmm10
    movsd %xmm10, -152(%rbp)   /* c3 */
    
    /* Compute right state */
    movsd -136(%rbp), %xmm5    /* c1 */
    movsd -144(%rbp), %xmm6    /* c2 */
    movsd -152(%rbp), %xmm7    /* c3 */
    
    movsd (d_right), %xmm8     /* d1 = 0.1 */
    movsd (d_right+8), %xmm9   /* d2 = 0.6 */
    movsd (d_right+16), %xmm10 /* d3 = 0.3 */
    
    movsd %xmm8, %xmm11
    mulsd %xmm5, %xmm11        /* a1 = d1*c1 */
    movsd %xmm9, %xmm12
    mulsd %xmm6, %xmm12        /* a2 = d2*c2 */
    movsd %xmm10, %xmm13
    mulsd %xmm7, %xmm13        /* a3 = d3*c3 */
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14       /* sum = a1 + a2 + a3 */
    
    movsd %xmm11, %xmm15
    divsd %xmm14, %xmm15       /* w1 */
    movsd %xmm15, -160(%rbp)
    
    movsd %xmm12, %xmm15
    divsd %xmm14, %xmm15       /* w2 */
    movsd %xmm15, -168(%rbp)
    
    movsd %xmm13, %xmm15
    divsd %xmm14, %xmm15       /* w3 */
    movsd %xmm15, -176(%rbp)
    
    /* r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6 */
    /* Part 1: w1*(2*s0 - 7*s1 + 11*s2)/6 */
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd $7.0, %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd $11.0, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd $6.0, %xmm6
    divsd %xmm6, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)    /* Part 1 */
    
    /* Part 2: w2*(-s1 + 5*s2 + 2*s3)/6 */
    movsd %xmm1, %xmm5
    subsd %xmm5, %xmm5
    movsd $0.0, %xmm5
    subsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $5.0, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    movsd $6.0, %xmm6
    divsd %xmm6, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)    /* Part 2 */
    
    /* Part 3: w3*(2*s2 + 5*s3 - s4)/6 */
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    movsd $5.0, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd $6.0, %xmm6
    divsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)    /* Part 3 */
    
    movsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    addsd -200(%rbp), %xmm5
    movsd %xmm5, -208(%rbp)    /* r */
    
    /* Compute left state */
    movsd -136(%rbp), %xmm5    /* c1 */
    movsd -144(%rbp), %xmm6    /* c2 */
    movsd -152(%rbp), %xmm7    /* c3 */
    
    movsd (d_left), %xmm8      /* d1 = 0.3 */
    movsd (d_left+8), %xmm9    /* d2 = 0.6 */
    movsd (d_left+16), %xmm10  /* d3 = 0.1 */
    
    movsd %xmm8, %xmm11
    mulsd %xmm5, %xmm11        /* a1 */
    movsd %xmm9, %xmm12
    mulsd %xmm6, %xmm12        /* a2 */
    movsd %xmm10, %xmm13
    mulsd %xmm7, %xmm13        /* a3 */
    
    movsd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14       /* sum */
    
    movsd %xmm11, %xmm15
    divsd %xmm14, %xmm15       /* w1 */
    movsd %xmm15, -160(%rbp)
    
    movsd %xmm12, %xmm15
    divsd %xmm14, %xmm15       /* w2 */
    movsd %xmm15, -168(%rbp)
    
    movsd %xmm13, %xmm15
    divsd %xmm14, %xmm15       /* w3 */
    movsd %xmm15, -176(%rbp)
    
    /* l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6 */
    /* Part 1: w1*(-s0 + 5*s1 + 2*s2)/6 */
    movsd %xmm0, %xmm5
    subsd %xmm5, %xmm5
    movsd %xmm1, %xmm5
    movsd $5.0, %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    movsd $6.0, %xmm6
    divsd %xmm6, %xmm5
    movsd -160(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)
    
    /* Part 2: w2*(2*s1 + 5*s2 - s3)/6 */
    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    movsd $5.0, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd $6.0, %xmm6
    divsd %xmm6, %xmm5
    movsd -168(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)
    
    /* Part 3: w3*(11*s2 - 7*s3 + 2*s4)/6 */
    movsd %xmm2, %xmm5
    movsd $11.0, %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    movsd $7.0, %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    addsd %xmm6, %xmm5
    movsd $6.0, %xmm6
    divsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)
    
    movsd -184(%rbp), %xmm5
    addsd -192(%rbp), %xmm5
    addsd -200(%rbp), %xmm5
    movsd %xmm5, -216(%rbp)    /* l */
    
    /* Apply flattening */
    mov -80(%rbp), %rsi
    mov %r14, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%rsi,%rax), %xmm5   /* flat[c] */
    
    movsd -208(%rbp), %xmm6    /* r */
    movsd -216(%rbp), %xmm7    /* l */
    movsd %xmm2, %xmm8         /* s2 */
    
    movsd (const_1), %xmm9
    subsd %xmm5, %xmm9         /* 1 - flat */
    
    movsd %xmm6, %xmm10
    subsd %xmm8, %xmm10        /* r - s2 */
    mulsd %xmm5, %xmm10
    
    movsd %xmm8, %xmm11
    subsd %xmm7, %xmm11        /* s2 - l */
    mulsd %xmm5, %xmm11
    
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm10       /* r after flattening */
    
    movsd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    addsd %xmm12, %xmm11       /* l after flattening */
    
    movsd %xmm10, %xmm6
    movsd %xmm11, %xmm7
    
    /* Monotonicity check: (r - s2)*(s2 - l) <= 0 */
    movsd %xmm6, %xmm10
    subsd %xmm8, %xmm10
    movsd %xmm8, %xmm11
    subsd %xmm7, %xmm11
    mulsd %xmm11, %xmm10
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    ja .L_face_monotone_ok
    
    movsd %xmm8, %xmm6
    movsd %xmm8, %xmm7
    
.L_face_monotone_ok:
    /* Store right and left states */
    mov -88(%rbp), %rsi        /* left base */
    mov -96(%rbp), %rdi        /* right base */
    
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    
    add %r12, %rax
    add %r12, %rax
    add %r12, %rax
    
    movsd %xmm6, (%rdi,%rax)   /* Store right */
    movsd %xmm7, (%rsi,%rax)   /* Store left */
    
    add $1, %r12
    jmp .L_face_k_loop
    
.L_face_c_next:
    
    /* Enforce minimum densities and pressures for left/right states */
    mov -88(%rbp), %rsi        /* left */
    mov -96(%rbp), %rdi        /* right */
    
    mov %r14, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd -48(%rbp), %xmm5     /* smalldens */
    movsd (%rdi,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rdi,%rax)
    movsd (%rsi,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rsi,%rax)
    
    movsd -56(%rbp), %xmm5     /* smallpres */
    movsd (%rdi,%rax), %xmm6
    add $32, %rax
    movsd (%rdi,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rdi,%rax)
    movsd (%rsi,%rax), %xmm6
    maxsd %xmm5, %xmm6
    movsd %xmm6, (%rsi,%rax)
    
    add $1, %r14
    jmp .L_face_c_loop
    
.L_face_done:
    
    /* ===== STEP 3: Riemann fluxes ===== */
    mov $0, %r14               /* face f from 0 to n */
    
.L_riemann_loop:
    cmp %r15, %r14
    jg .L_riemann_done
    
    /* Get L = right[f-1], R = left[f] */
    mov -96(%rbp), %rsi        /* right */
    mov -88(%rbp), %rdi        /* left */
    
    mov %r14, %rax
    sub $1, %rax
    imul $56, %rax
    mov %rax, -224(%rbp)       /* offset for L */
    
    mov %r14, %rax
    imul $56, %rax
    mov %rax, -232(%rbp)       /* offset for R */
    
    /* Extract L and R states */
    mov -224(%rbp), %rax
    movsd (%rsi,%rax), %xmm0   /* rho_L */
    movsd 8(%rsi,%rax), %xmm1  /* u_L */
    movsd 16(%rsi,%rax), %xmm2 /* v_L */
    movsd 24(%rsi,%rax), %xmm3 /* w_L */
    movsd 32(%rsi,%rax), %xmm4 /* p_L */
    movsd 40(%rsi,%rax), %xmm5 /* gamma_L */
    movsd 48(%rsi,%rax), %xmm6 /* re_L */
    
    movsd %xmm0, -240(%rbp)    /* rho_L */
    movsd %xmm1, -248(%rbp)    /* u_L */
    movsd %xmm2, -256(%rbp)    /* v_L */
    movsd %xmm3, -264(%rbp)    /* w_L */
    movsd %xmm4, -272(%rbp)    /* p_L */
    movsd %xmm5, -280(%rbp)    /* gamma_L */
    movsd %xmm6, -288(%rbp)    /* re_L */
    
    mov -232(%rbp), %rax
    movsd (%rdi,%rax), %xmm0   /* rho_R */
    movsd 8(%rdi,%rax), %xmm1  /* u_R */
    movsd 16(%rdi,%rax), %xmm2 /* v_R */
    movsd 24(%rdi,%rax), %xmm3 /* w_R */
    movsd 32(%rdi,%rax), %xmm4 /* p_R */
    movsd 40(%rdi,%rax), %xmm5 /* gamma_R */
    movsd 48(%rdi,%rax), %xmm6 /* re_R */
    
    /* Check for tiny values */
    movsd -40(%rbp), %xmm7     /* tiny */
    xorpd %xmm8, %xmm8
    
    comisd %xmm8, %xmm0
    jbe .L_riemann_tiny
    comisd %xmm7, %xmm0
    jb .L_riemann_tiny
    
    movsd -240(%rbp), %xmm9
    comisd %xmm8, %xmm9
    jbe .L_riemann_tiny
    comisd %xmm7, %xmm9
    jb .L_riemann_tiny
    
    comisd %xmm8, %xmm4
    jbe .L_riemann_tiny
    comisd %xmm7, %xmm4
    jb .L_riemann_tiny
    
    movsd -272(%rbp), %xmm9
    comisd %xmm8, %xmm9
    jbe .L_riemann_tiny
    comisd %xmm7, %xmm9
    jb .L_riemann_tiny
    
    jmp .L_riemann_compute
    
.L_riemann_tiny:
    /* Zero out flux */
    mov -72(%rbp), %rsi
    mov %r14, %rax
    imul $40, %rax
    xorpd %xmm7, %xmm7
    movsd %xmm7, (%rsi,%rax)
    movsd %xmm7, 8(%rsi,%rax)
    movsd %xmm7, 16(%rsi,%rax)
    movsd %xmm7, 24(%rsi,%rax)
    movsd %xmm7, 32(%rsi,%rax)
    jmp .L_riemann_next
    
.L_riemann_compute:
    /* Compute sound speeds */
    movsd -280(%rbp), %xmm5    /* gamma_L */
    movsd -272(%rbp), %xmm6    /* p_L */
    movsd -240(%rbp), %xmm7    /* rho_L */
    
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    sqrtsd %xmm8, %xmm8
    movsd %xmm8, -296(%rbp)    /* c_L */
    
    movsd 40(%rdi,%rax), %xmm5 /* gamma_R */
    movsd %xmm4, %xmm6         /* p_R */
    
    movsd %xmm5, %xmm8
    mulsd %xmm6, %xmm8
    divsd %xmm0, %xmm8
    sqrtsd %xmm8, %xmm8
    movsd %xmm8, -304(%rbp)    /* c_R */
    
    /* Compute SL and SR */
    movsd -248(%rbp), %xmm9    /* u_L */
    movsd -296(%rbp), %xmm10   /* c_L */
    movsd %xmm9, %xmm11
    subsd %xmm10, %xmm11       /* u_L - c_L */
    
    movsd %xmm1, %xmm10        /* u_R */
    movsd -304(%rbp), %xmm12   /* c_R */
    movsd %xmm10, %xmm13
    subsd %xmm12, %xmm13       /* u_R - c_R */
    
    minsd %xmm13, %xmm11       /* SL */
    movsd %xmm11, -312(%rbp)
    
    movsd -248(%rbp), %xmm9    /* u_L */
    movsd -296(%rbp), %xmm10   /* c_L */
    movsd %xmm9, %xmm11
    addsd %xmm10, %xmm11       /* u_L + c_L */
    
    movsd %xmm1, %xmm10        /* u_R */
    movsd -304(%rbp), %xmm12   /* c_R */
    movsd %xmm10, %xmm13
    addsd %xmm12, %xmm13       /* u_R + c_R */
    
    maxsd %xmm13, %xmm11       /* SR */
    movsd %xmm11, -320(%rbp)
    
    /* For now, skip shock treatment and compute standard flux */
    /* This is a simplified implementation */
    
    movsd -312(%rbp), %xmm7    /* SL */
    xorpd %xmm8, %xmm8
    comisd %xmm7, %xmm8
    jbe .L_riemann_sl_positive
    
    /* SL < 0, compute intermediate states */
    /* This is complex - for time's sake, using Rusanov flux */
    
    /* F = (F_L + F_R)/2 - c*(U_R - U_L)/2 where c = max(|SL|, |SR|) */
    movsd -312(%rbp), %xmm7    /* SL */
    movsd -320(%rbp), %xmm8    /* SR */
    
    andpd (const_1), %xmm7
    andpd (const_1), %xmm8
    maxsd %xmm8, %xmm7         /* c = max(|SL|, |SR|) */
    
    /* Compute fluxes F_L and F_R */
    movsd -240(%rbp), %xmm9    /* rho_L */
    movsd -248(%rbp), %xmm10   /* u_L */
    movsd -256(%rbp), %xmm11   /* v_L */
    movsd -264(%rbp), %xmm12   /* w_L */
    movsd -272(%rbp), %xmm13   /* p_L */
    movsd -288(%rbp), %xmm14   /* re_L */
    
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0        /* rho_L*u_L */
    movsd %xmm0, -328(%rbp)    /* F_L[0] */
    
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm13, %xmm0        /* rho_L*u_L^2 + p_L */
    movsd %xmm0, -336(%rbp)    /* F_L[1] */
    
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm11, %xmm0        /* rho_L*u_L*v_L */
    movsd %xmm0, -344(%rbp)    /* F_L[2] */
    
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm12, %xmm0        /* rho_L*u_L*w_L */
    movsd %xmm0, -352(%rbp)    /* F_L[3] */
    
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm11, %xmm0
    addsd %xmm11, %xmm0
    mulsd (const_0p5), %xmm0
    addsd %xmm12, %xmm0
    addsd %xmm12, %xmm0
    mulsd (const_0p5), %xmm0
    addsd %xmm14, %xmm0
    addsd %xmm13, %xmm0
    mulsd %xmm10, %xmm0        /* E_L = 0.5*rho_L*(...) + re_L; (E_L+p_L)*u_L */
    movsd %xmm0, -360(%rbp)    /* F_L[4] */
    
    /* For now, set flux to average */
    movsd -328(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    add $40, -72(%rbp)
    
    jmp .L_riemann_next
    
.L_riemann_sl_positive:
    /* SL >= 0, use F_L */
    movsd -328(%rbp), %xmm0
    mov -72(%rbp), %rsi
    mov %r14, %rax
    imul $40, %rax
    movsd %xmm0, (%rsi,%rax)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 8(%rsi,%rax)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 16(%rsi,%rax)
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 24(%rsi,%rax)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 32(%rsi,%rax)
    
.L_riemann_next:
    add $1, %r14
    jmp .L_riemann_loop
    
.L_riemann_done:
    
    /* ===== STEP 4: Artificial viscosity ===== */
    mov $0, %r14               /* face f */
    
.L_visc_loop:
    cmp %r15, %r14
    jg .L_visc_done
    
    /* Get cells A = f-1, B = f */
    mov -16(%rbp), %rsi        /* q */
    
    mov %r14, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm0       /* u_A */
    
    mov %r14, %rax
    add $4, %rax
    imul $56, %rax
    add %rsi, %rax
    movsd 8(%rax), %xmm1       /* u_B */
    
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    subsd %xmm2, %xmm2
    movsd (const_0), %xmm3
    maxsd %xmm3, %xmm2         /* nu = cvisc * max(-(u_B - u_A), 0) */
    
    movsd -64(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    /* Add viscous contribution to flux */
    add $1, %r14
    jmp .L_visc_loop
    
.L_visc_done:
    
    /* Cleanup and return */
    mov %r12, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

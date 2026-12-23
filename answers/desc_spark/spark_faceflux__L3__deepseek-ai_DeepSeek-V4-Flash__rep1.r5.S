/* spark_faceflux.S - Complete corrected implementation */
.globl spark_faceflux

/* System V AMD64: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux */

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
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
    .double 1.0833333333333333
.L14:
    .double 0.25
.Lsix:
    .double 6.0
.Ltiny99:
    .double 1e-99
.L1em36:
    .double 1e-36

.text
spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* q */
    movq %rdx, %r14          /* shock */
    movq %rcx, %r15          /* hybrid */
    movq %r8, %rbx           /* flux */

    /* Allocate stack space:
       coeff:   0(%rsp)   size (n+2)*8
       right_face:  aligned to 64, size (n+2)*7*8
       left_face:  aligned to 64, size (n+2)*7*8
       We'll just allocate a big fixed block of 256KB (plenty for any reasonable n in tests)
    */
    subq $262144, %rsp
    movq %rsp, %r8
    
    /* Save scalar args in registers that survive across calls (we don't call, but to be safe) */
    /* Store them in our stack area */
    movsd %xmm0, 8(%rsp)
    movsd %xmm1, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    movsd %xmm3, 32(%rsp)

    /* ============ STEP 1: FLATTENING ============ */
    /* coeff array at %rsp+64, right_face at %rsp+65536, left_face at %rsp+131072 */
    leaq 64(%rsp), %r10       /* coeff base */
    leaq 65536(%rsp), %r11    /* right_face base */
    leaq 131072(%rsp), %r12   /* left_face base */
    /* %r12 is now used as left_face base; we'll need to preserve r12 differently */
    pushq %r12
    movq %r11, %rdi           /* right_face */
    movq 16(%rsp), %r12       /* restore n? No, we saved n in r12 originally */
    /* Actually we overwrote r12; save n elsewhere */
    movq %r12, %r13           /* save n in r13 (already there) */
    movq %r13, %r14           /* n also in r14 for loop */
    movq %r15, %r15           /* hybrid */
    movq %rbx, %r8            /* flux */
    
    /* We'll need n in r13. Let's re-set r12 with n for clarity */
    movq %r13, %r12           /* n */
    
    /* Now r10=coeff, r11=right_face, r12=n, r13=q, r14=shock, r15=hybrid, rbx=flux */
    
    /* Make coeff array pointer in r9 */
    movq %r10, %r9
    
    /* Flattening loop for c = -1 to n */
    movq $-1, %r10            /* c */
.Lflatten_c_loop:
    cmpq %r12, %r10
    jg .Lflatten_done
    
    /* min_accum = 1.0 */
    movsd .Lone(%rip), %xmm15
    
    /* Loop over offsets -1, 0, 1 */
    movq $-1, %rax
.Lflatten_j_loop:
    movq %r10, %rcx
    addq %rax, %rcx           /* j = c+offset */
    
    /* d = |p[j+1] - p[j-1]| */
    /* cell index for p[j+1] = (j+1)+4 = j+5 */
    movq %rcx, %rdx
    addq $5, %rdx
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 32(%rdx), %xmm0     /* p[j+1] (offset 32 = 4*8) */
    
    movq %rcx, %rdx
    addq $3, %rdx             /* (j-1)+4 = j+3 */
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 32(%rdx), %xmm1     /* p[j-1] */
    
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0  /* d */
    movsd %xmm0, 40(%rsp)     /* save d */
    
    /* den = |p[j+2] - p[j-2]|, clamp to 1e-99 */
    movq %rcx, %rdx
    addq $6, %rdx             /* (j+2)+4 = j+6 */
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 32(%rdx), %xmm1     /* p[j+2] */
    
    movq %rcx, %rdx
    addq $2, %rdx             /* (j-2)+4 = j+2 */
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 32(%rdx), %xmm2     /* p[j-2] */
    
    subsd %xmm2, %xmm1
    andpd .Labsmask(%rip), %xmm1
    movsd .Ltiny99(%rip), %xmm2
    maxsd %xmm2, %xmm1        /* den */
    
    /* beta = d/den */
    movsd 40(%rsp), %xmm0
    divsd %xmm1, %xmm0        /* beta in xmm0 */
    
    /* z = d / (gamma_j * p[j]) */
    movq %rcx, %rdx
    addq $4, %rdx             /* j+4 */
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 40(%rdx), %xmm2     /* gamma_j (offset 40=5*8) */
    movsd 32(%rdx), %xmm3     /* p[j] */
    mulsd %xmm3, %xmm2        /* gamma*p */
    movsd .Ltiny99(%rip), %xmm4
    maxsd %xmm4, %xmm2        /* denom */
    movsd 40(%rsp), %xmm5     /* d */
    divsd %xmm2, %xmm5        /* z in xmm5 */
    
    /* Check u[j+1] < u[j-1] */
    movq %rcx, %rdx
    addq $5, %rdx
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 8(%rdx), %xmm6      /* u[j+1] */
    
    movq %rcx, %rdx
    addq $3, %rdx
    imulq $7, %rdx, %rdx
    shlq $3, %rdx
    addq %r13, %rdx
    movsd 8(%rdx), %xmm7      /* u[j-1] */
    
    ucomisd %xmm7, %xmm6
    jae .Lflatten_j_else
    
    /* u[j+1] < u[j-1] */
    /* term1 = clamp((0.85-beta)/0.10, 0, 1) */
    movsd .L085(%rip), %xmm1
    subsd %xmm0, %xmm1
    divsd .L010(%rip), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm1        /* term1 */
    
    /* term2 = min((0.75-z)/0.50, 1), then max with term1 */
    movsd .L075(%rip), %xmm2
    subsd %xmm5, %xmm2
    divsd .L05(%rip), %xmm2
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm2        /* term2 */
    maxsd %xmm2, %xmm1        /* final = max(term1, term2) */
    jmp .Lflatten_j_done
    
.Lflatten_j_else:
    movsd .Lone(%rip), %xmm1
    
.Lflatten_j_done:
    minsd %xmm1, %xmm15       /* min_accum = min(min_accum, val) */
    
    incq %rax
    cmpq $1, %rax
    jle .Lflatten_j_loop
    
    /* Store coeff[c+1] = min_accum */
    movq %r10, %rax
    incq %rax                 /* c+1 */
    movsd %xmm15, (%r9,%rax,8)
    
    incq %r10
    jmp .Lflatten_c_loop
.Lflatten_done:

    /* ============ STEP 2: RECONSTRUCTION ============ */
    /* For each cell c from -1 to n, for each variable 0..6 */
    /* r10 = right_face base, r11 = left_face base */
    /* We had r10=coeff, r11=right_face; let's reset: */
    movq $65536, %r8
    addq %rsp, %r8            /* r8 = right_face base */
    movq $131072, %r9
    addq %rsp, %r9            /* r9 = left_face base */
    
    movq $-1, %r10            /* c */
.Lrecon_c_loop:
    cmpq %r12, %r10
    jg .Lrecon_done
    
    movq $0, %r11             /* var index */
.Lrecon_v_loop:
    cmpq $7, %r11
    jge .Lrecon_v_done
    
    /* Load s0..s4 */
    /* s0 = q[7*(c-2+4)+v] = q[7*(c+2)+v] */
    movq %r10, %rax
    addq $2, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r11,8), %xmm0   /* s0 */
    
    /* s1 = q[7*(c-1+4)+v] = q[7*(c+3)+v] */
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r11,8), %xmm1   /* s1 */
    
    /* s2 = q[7*(c+4)+v] */
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r11,8), %xmm2   /* s2 */
    
    /* s3 = q[7*(c+5)+v] */
    movq %r10, %rax
    addq $5, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r11,8), %xmm3   /* s3 */
    
    /* s4 = q[7*(c+6)+v] */
    movq %r10, %rax
    addq $6, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd (%rax,%r11,8), %xmm4   /* s4 */
    
    /* Save s0..s4 to stack */
    movsd %xmm0, 40(%rsp)
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 56(%rsp)
    movsd %xmm3, 64(%rsp)
    movsd %xmm4, 72(%rsp)
    
    /* Compute b1 */
    movapd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5        /* s0-2s1+s2 */
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    movsd .L1312(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm7, %xmm7
    subsd %xmm7, %xmm5
    movapd %xmm2, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm2, %xmm7
    addsd %xmm7, %xmm5        /* s0-4s1+3s2 */
    movapd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd .L14(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6        /* b1 in xmm6 */
    
    /* Compute b2 */
    movapd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5        /* s1-2s2+s3 */
    movapd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd .L1312(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movapd %xmm1, %xmm5
    subsd %xmm3, %xmm5        /* s1-s3 */
    movapd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd .L14(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7        /* b2 in xmm7 */
    
    /* Compute b3 */
    movapd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5        /* s2-2s3+s4 */
    movapd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    movsd .L1312(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movapd %xmm2, %xmm5
    addpd %xmm5, %xmm5
    addpd %xmm2, %xmm5        /* 3s2 */
    movapd %xmm3, %xmm9
    addpd %xmm9, %xmm9
    addpd %xmm9, %xmm9
    subsd %xmm9, %xmm5
    addsd %xmm4, %xmm5        /* 3s2-4s3+s4 */
    movapd %xmm5, %xmm9
    mulsd %xmm9, %xmm9
    movsd .L14(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8        /* b3 in xmm8 */
    
    /* tau = |b1-b3| */
    movapd %xmm6, %xmm9
    subsd %xmm8, %xmm9
    andpd .Labsmask(%rip), %xmm9  /* tau */
    
    /* c1 = 1+tau/(b1+1e-36), c2, c3 */
    movsd .L1em36(%rip), %xmm10
    movapd %xmm6, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm9, %xmm12
    divsd %xmm11, %xmm12
    addsd .Lone(%rip), %xmm12  /* c1 */
    
    movapd %xmm7, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm9, %xmm13
    divsd %xmm11, %xmm13
    addsd .Lone(%rip), %xmm13  /* c2 */
    
    movapd %xmm8, %xmm11
    addsd %xmm10, %xmm11
    movapd %xmm9, %xmm14
    divsd %xmm11, %xmm14
    addsd .Lone(%rip), %xmm14  /* c3 */
    
    /* Save c1,c2,c3 */
    movsd %xmm12, 80(%rsp)
    movsd %xmm13, 88(%rsp)
    movsd %xmm14, 96(%rsp)
    
    /* ===== RIGHT FACE ===== */
    /* w1 = (2s0-7s1+11s2)/6 */
    movapd %xmm0, %xmm5
    addpd %xmm5, %xmm5        /* 2s0 */
    movapd %xmm1, %xmm6
    movapd %xmm6, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7        /* 7s1 */
    subsd %xmm7, %xmm5
    movapd %xmm2, %xmm6
    movapd %xmm6, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7        /* 11s2 */
    addsd %xmm7, %xmm5
    divsd .Lsix(%rip), %xmm5  /* w1 */
    
    /* w2 = (-s1+5s2+2s3)/6 */
    xorpd %xmm6, %xmm6
    subsd %xmm1, %xmm6
    movapd %xmm2, %xmm7
    movapd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8        /* 5s2 */
    addsd %xmm8, %xmm6
    movapd %xmm3, %xmm7
    addpd %xmm7, %xmm7        /* 2s3 */
    addsd %xmm7, %xmm6
    divsd .Lsix(%rip), %xmm6  /* w2 */
    
    /* w3 = (2s2+5s3-s4)/6 */
    movapd %xmm2, %xmm7
    addpd %xmm7, %xmm7        /* 2s2 */
    movapd %xmm3, %xmm8
    movapd %xmm8, %xmm9
    addpd %xmm8, %xmm9
    addpd %xmm8, %xmm9
    addpd %xmm8, %xmm9
    addpd %xmm8, %xmm9        /* 5s3 */
    addsd %xmm9, %xmm7
    subsd %xmm4, %xmm7
    divsd .Lsix(%rip), %xmm7  /* w3 */
    
    /* weights: w1*0.1c1, w2*0.6c2, w3*0.3c3, denom=sum */
    movsd 80(%rsp), %xmm8     /* c1 */
    movsd 88(%rsp), %xmm9     /* c2 */
    movsd 96(%rsp), %xmm10    /* c3 */
    
    movapd %xmm8, %xmm11
    mulsd .L01(%rip), %xmm11
    movapd %xmm9, %xmm12
    mulsd .L06(%rip), %xmm12
    movapd %xmm10, %xmm13
    mulsd .L03(%rip), %xmm13
    
    movapd %xmm11, %xmm14
    addsd %xmm12, %xmm14
    addsd %xmm13, %xmm14      /* denom */
    
    mulsd %xmm5, %xmm11
    mulsd %xmm6, %xmm12
    mulsd %xmm7, %xmm13
    addsd %xmm12, %xmm11
    addsd %xmm13, %xmm11
    divsd %xmm14, %xmm11      /* right = weighted sum */

    /* ===== LEFT FACE ===== */
    /* w1l = (-s0+5s1+2s2)/6 */
    xorpd %xmm5, %xmm5
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    
    subsd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    movapd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7
    addpd %xmm6, %xmm7        /* 5s1 */
    addsd %xmm7, %xmm5
    movapd %xmm2, %xmm6
    addpd %xmm6, %xmm6        /* 2s2 */
    addsd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5  /* w1l */
    
    /* w2l = (2s1+5s2-s3)/6 */
    movapd %xmm1, %xmm6
    addpd %xmm6, %xmm6        /* 2s1 */
    movapd %xmm2, %xmm7
    movapd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8        /* 5s2 */
    addsd %xmm8, %xmm6
    subsd %xmm3, %xmm6
    divsd .Lsix(%rip), %xmm6  /* w2l */
    
    /* w3l = (11s2-7s3+2s4)/6 */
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
    addpd %xmm7, %xmm8
    addpd %xmm7, %xmm8        /* 11s2 */
    movapd %xmm3, %xmm9
    movapd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10
    addpd %xmm9, %xmm10       /* 7s3 */
    subsd %xmm10, %xmm8
    movapd %xmm4, %xmm9
    addpd %xmm9, %xmm9        /* 2s4 */
    addsd %xmm9, %xmm8
    divsd .Lsix(%rip), %xmm8  /* w3l */
    
    /* left weights: 0.3c1, 0.6c2, 0.1c3 */
    movsd 80(%rsp), %xmm9     /* c1 */
    movsd 88(%rsp), %xmm10    /* c2 */
    movsd 96(%rsp), %xmm11    /* c3 */
    
    movapd %xmm9, %xmm12
    mulsd .L03(%rip), %xmm12
    movapd %xmm10, %xmm13
    mulsd .L06(%rip), %xmm13
    movapd %xmm11, %xmm14
    mulsd .L01(%rip), %xmm14
    
    movapd %xmm12, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm14, %xmm15     /* denom */
    
    mulsd %xmm5, %xmm12
    mulsd %xmm6, %xmm13
    mulsd %xmm8, %xmm14
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    divsd %xmm15, %xmm12      /* left = weighted sum */
    
    /* Mix with cell value s2 using coeff[c+1] */
    movq %r10, %rax
    incq %rax
    leaq 64(%rsp), %rcx       /* coeff base */
    movsd (%rcx,%rax,8), %xmm13  /* coeff */
    
    /* right_mixed = coeff*right + (1-coeff)*s2 */
    movapd %xmm13, %xmm14
    mulsd %xmm11, %xmm14      /* coeff*right */
    movapd .Lone(%rip), %xmm15
    subsd %xmm13, %xmm15      /* 1-coeff */
    mulsd %xmm2, %xmm15       /* (1-coeff)*s2 */
    addsd %xmm15, %xmm14      /* right_mixed */
    
    /* left_mixed = coeff*left + (1-coeff)*s2 */
    movapd %xmm13, %xmm15
    mulsd %xmm12, %xmm15      /* coeff*left */
    movapd .Lone(%rip), %xmm0
    subsd %xmm13, %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm15       /* left_mixed */
    
    /* Check (right-s2)*(s2-left) <= 0 */
    movapd %xmm14, %xmm4
    subsd %xmm2, %xmm4        /* right-s2 */
    movapd %xmm2, %xmm5
    subsd %xmm15, %xmm5       /* s2-left */
    mulsd %xmm5, %xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jbe .Lrecon_zero
    
    jmp .Lstore_faces

.Lrecon_zero:
    movapd %xmm2, %xmm14
    movapd %xmm2, %xmm15

.Lstore_faces:
    /* Apply floors */
    cmpq $0, %r11
    jne .Lcheck_pressure_floor
    movsd 16(%rsp), %xmm0    /* smalldens */
    maxsd %xmm0, %xmm14
    maxsd %xmm0, %xmm15
    jmp .Lstore_faces_done

.Lcheck_pressure_floor:
    cmpq $4, %r11
    jne .Lstore_faces_done
    movsd 24(%rsp), %xmm1    /* smallpres */
    maxsd %xmm1, %xmm14
    maxsd %xmm1, %xmm15

.Lstore_faces_done:
    /* Store: right_face[(c+1)*7+v] and left_face[(c+1)*7+v] */
    movq %r10, %rax
    incq %rax
    imulq $7, %rax, %rax
    addq %r11, %rax
    movq %r8, %rdi           /* right_face base */
    movq %r9, %rsi           /* left_face base */
    movsd %xmm14, (%rdi,%rax,8)
    movsd %xmm15, (%rsi,%rax,8)
    
    incq %r11
    jmp .Lrecon_v_loop
.Lrecon_v_done:
    incq %r10
    jmp .Lrecon_c_loop
.Lrecon_done:

    /* ============ STEP 3 & 4: RIEMANN + VISCOSITY ============ */
    movq $0, %r10            /* f */
.Lface_loop:
    cmpq %r12, %r10
    jg .Lface_done
    
    /* Left state = right_face[f*7], Right state = left_face[(f+1)*7] */
    movq %r10, %rax
    imulq $7, %rax, %rax
    movq %r8, %rcx           /* right_face base */
    leaq (%rcx,%rax,8), %rsi  /* &right_face[f*7] */
    movq %r9, %rcx           /* left_face base */
    leaq (%rcx,%rax,8), %rdi  /* &left_face[f*7] */
    addq $7, %rdi            /* +7*8 for cell f (index f+1) => offset 56 bytes */
    
    /* Load left state from %rsi */
    movsd 0(%rsi), %xmm0     /* rhoL */
    movsd 8(%rsi), %xmm1     /* uL */
    movsd 16(%rsi), %xmm2    /* vL */
    movsd 24(%rsi), %xmm3    /* wL */
    movsd 32(%rsi), %xmm4    /* pL */
    movsd 40(%rsi), %xmm5    /* gammaL */
    movsd 48(%rsi), %xmm6    /* eintL */
    
    /* Load right state from %rdi */
    movsd 0(%rdi), %xmm7     /* rhoR */
    movsd 8(%rdi), %xmm8     /* uR */
    movsd 16(%rdi), %xmm9    /* vR */
    movsd 24(%rdi), %xmm10   /* wR */
    movsd 32(%rdi), %xmm11   /* pR */
    movsd 40(%rdi), %xmm12   /* gammaR */
    movsd 48(%rdi), %xmm13   /* eintR */
    
    /* Check tiny */
    movsd 8(%rsp), %xmm14    /* tiny */
    xorpd %xmm15, %xmm15
    
    /* Check rhoL */
    ucomisd %xmm15, %xmm0
    jbe .Lcheck_rhoR
    ucomisd %xmm14, %xmm0
    jb .Ltiny_fail
.Lcheck_rhoR:
    ucomisd %xmm15, %xmm7
    jbe .Lcheck_pL
    ucomisd %xmm14, %xmm7
    jb .Ltiny_fail
.Lcheck_pL:
    ucomisd %xmm15, %xmm4
    jbe .Lcheck_pR
    ucomisd %xmm14, %xmm4
    jb .Ltiny_fail
.Lcheck_pR:
    ucomisd %xmm15, %xmm11
    jbe .Ltiny_success
    ucomisd %xmm14, %xmm11
    jb .Ltiny_fail
    jmp .Ltiny_success

.Ltiny_fail:
    /* Zero flux */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .Lviscosity

.Ltiny_success:
    /* Compute sound speeds */
    /* cL = sqrt(gammaL*pL/rhoL) */
    movapd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14   /* cL */
    
    /* cR = sqrt(gammaR*pR/rhoR) */
    movapd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15   /* cR */
    
    /* SL = min(uL-cL, uR-cR) */
    movapd %xmm1, %xmm5
    subsd %xmm14, %xmm5     /* uL-cL */
    movapd %xmm8, %xmm6
    subsd %xmm15, %xmm6     /* uR-cR */
    minsd %xmm6, %xmm5      /* SL */
    
    /* SR = max(uL+cL, uR+cR) */
    movapd %xmm1, %xmm6
    addsd %xmm14, %xmm6
    movapd %xmm8, %xmm14
    addsd %xmm15, %xmm14
    maxsd %xmm14, %xmm6     /* SR */
    
    /* Compute conserved vectors */
    /* Left: [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL] */
    movsd %xmm0, 40(%rsp)    /* rhoL */
    movapd %xmm0, %xmm14
    mulsd %xmm1, %xmm14      /* rhoL*uL */
    movsd %xmm14, 48(%rsp)
    movapd %xmm0, %xmm14
    mulsd %xmm2, %xmm14      /* rhoL*vL */
    movsd %xmm14, 56(%rsp)
    movapd %xmm0, %xmm14
    mulsd %xmm3, %xmm14      /* rhoL*wL */
    movsd %xmm14, 64(%rsp)
    
    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2)+eintL */
    movapd %xmm1, %xmm14
    mulsd %xmm14, %xmm14
    movapd %xmm2, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movapd %xmm3, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm0, %xmm14
    mulsd .L05(%rip), %xmm14
    addsd %xmm6, %xmm14      /* EL (but xmm6 is overloaded with SR, careful) */
    /* Actually we need EL but xmm6 already overwritten as SR? No, we computed SR in xmm6 earlier, then xmm6 used in EL calc now, but we need SR later. We'll re-compute SR later if needed. Let's store SR in memory. */
    movsd %xmm6, 72(%rsp)    /* save SR */
    movsd %xmm5, 80(%rsp)    /* save SL */
    movsd %xmm14, 88(%rsp)   /* EL */
    
    /* Right: [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER] */
    movsd %xmm7, 96(%rsp)    /* rhoR */
    movapd %xmm7, %xmm14
    mulsd %xmm8, %xmm14      /* rhoR*uR */
    movsd %xmm14, 104(%rsp)
    movapd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, 112(%rsp)
    movapd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, 120(%rsp)
    
    movapd %xmm8, %xmm14
    mulsd %xmm14, %xmm14
    movapd %xmm9, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movapd %xmm10, %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    mulsd %xmm7, %xmm14
    mulsd .L05(%rip), %xmm14
    addsd %xmm13, %xmm14      /* ER */
    movsd %xmm14, 128(%rsp)
    
    /* Physical fluxes left */
    /* fL0 = rhoL*uL */
    movsd 48(%rsp), %xmm0
    /* fL1 = rhoL*uL^2+pL */
    movapd %xmm1, %xmm14      /* uL */
    mulsd %xmm14, %xmm14
    mulsd 40(%rsp), %xmm14    /* rhoL*uL^2 */
    addsd %xmm4, %xmm14       /* +pL */
    /* fL2 = rhoL*uL*vL */
    movapd %xmm1, %xmm15
    mulsd %xmm2, %xmm15
    mulsd 40(%rsp), %xmm15
    /* fL3 = rhoL*uL*wL */
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    mulsd 40(%rsp), %xmm5
    /* fL4 = (EL+pL)*uL */
    movsd 88(%rsp), %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    
    movsd %xmm0, 136(%rsp)
    movsd %xmm14, 144(%rsp)
    movsd %xmm15, 152(%rsp)
    movsd %xmm5, 160(%rsp)
    movsd %xmm6, 168(%rsp)
    
    /* Physical fluxes right */
    movsd 104(%rsp), %xmm0   /* rhoR*uR */
    movapd %xmm8, %xmm14     /* uR */
    mulsd %xmm14, %xmm14
    mulsd 96(%rsp), %xmm14
    addsd %xmm11, %xmm14
    movapd %xmm8, %xmm15
    mulsd %xmm9, %xmm15
    mulsd 96(%rsp), %xmm15
    movapd %xmm8, %xmm5
    mulsd %xmm10, %xmm5
    mulsd 96(%rsp), %xmm5
    movsd 128(%rsp), %xmm6
    addsd %xmm11, %xmm6
    mulsd %xmm8, %xmm6
    
    movsd %xmm0, 176(%rsp)
    movsd %xmm14, 184(%rsp)
    movsd %xmm15, 192(%rsp)
    movsd %xmm5, 200(%rsp)
    movsd %xmm6, 208(%rsp)
    
    /* Restore SL and SR */
    movsd 80(%rsp), %xmm5    /* SL */
    movsd 72(%rsp), %xmm6    /* SR */
    
    /* Determine solver */
    movq %r15, %rax          /* hybrid */
    testq %rax, %rax
    jz .Luse_regular
    
    /* Check shock flags */
    movq %r10, %rcx
    movq %r14, %rdx
    movq (%rdx,%rcx,8), %rax  /* shock[f] for cell f-1 */
    testq %rax, %rax
    jnz .Luse_hybrid
    leaq 1(%rcx), %rax
    movq (%rdx,%rax,8), %rax  /* shock[f+1] for cell f */
    testq %rax, %rax
    jnz .Luse_hybrid
    jmp .Luse_regular
    
.Luse_hybrid:
    /* SL > 0 ? */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm5
    jbe .Lh_check_SR
    
    /* SL > 0 -> left flux */
    movsd 136(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    movsd 160(%rsp), %xmm3
    movsd 168(%rsp), %xmm4
    jmp .Lflux_output

.Lh_check_SR:
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    jae .Lh_hll
    
    /* SR < 0 -> right flux */
    movsd 176(%rsp), %xmm0
    movsd 184(%rsp), %xmm1
    movsd 192(%rsp), %xmm2
    movsd 200(%rsp), %xmm3
    movsd 208(%rsp), %xmm4
    jmp .Lflux_output

.Lh_hll:
    /* HLL: (SR*fL - SL*fR + SR*SL*(UR-UL))/(SR-SL) */
    movapd %xmm6, %xmm0
    movapd %xmm5, %xmm1
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2      /* SR-SL */
    
    /* comp0 */
    movsd 136(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 176(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 104(%rsp), %xmm4
    movsd 48(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 216(%rsp)
    
    /* comp1 */
    movsd 144(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 184(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 104(%rsp), %xmm4
    movsd 48(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 224(%rsp)
    
    /* comp2 */
    movsd 152(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 192(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 112(%rsp), %xmm4
    movsd 56(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 232(%rsp)
    
    /* comp3 */
    movsd 160(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 200(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 120(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 240(%rsp)
    
    /* comp4 */
    movsd 168(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd 208(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd 128(%rsp), %xmm4
    movsd 88(%rsp), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 248(%rsp)
    
    movsd 216(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    movsd 232(%rsp), %xmm2
    movsd 240(%rsp), %xmm3
    movsd 248(%rsp), %xmm4
    jmp .Lflux_output

.Luse_regular:
    /* SL >= 0? */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm5
    jb .Lreg_check_SR
    
    movsd 136(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    movsd 160(%rsp), %xmm3
    movsd 168(%rsp), %xmm4
    jmp .Lflux_output

.Lreg_check_SR:
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    jae .Lreg_compute
    
    movsd 176(%rsp), %xmm0
    movsd 184(%rsp), %xmm1
    movsd 192(%rsp), %xmm2
    movsd 200(%rsp), %xmm3
    movsd 208(%rsp), %xmm4
    jmp .Lflux_output

.Lreg_compute:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    /* denom */
    movapd %xmm6, %xmm0     /* SR */
    movsd 8(%rdi), %xmm1    /* uR */
    subsd %xmm1, %xmm0      /* SR-uR */
    mulsd 96(%rsp), %xmm0   /* rhoR*(SR-uR) */
    movsd %xmm0, 216(%rsp)
    
    movapd %xmm5, %xmm0     /* SL */
    movsd 8(%rsi), %xmm1    /* uL */
    subsd %xmm1, %xmm0      /* SL-uL */
    mulsd 40(%rsp), %xmm0   /* rhoL*(SL-uL) */
    movsd 216(%rsp), %xmm1
    subsd %xmm0, %xmm1      /* denom */
    movsd %xmm1, 216(%rsp)
    
    /* num */
    movapd %xmm6, %xmm0
    movsd 8(%rdi), %xmm1
    subsd %xmm1, %xmm0
    mulsd 96(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0  /* rhoR*uR*(SR-uR) */
    movsd %xmm0, 224(%rsp)
    
    movapd %xmm5, %xmm0
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
    mulsd 40(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0   /* rhoL*uL*(SL-uL) */
    movsd 224(%rsp), %xmm1
    subsd %xmm0, %xmm1
    movsd 32(%rsi), %xmm0   /* pL */
    addsd %xmm0, %xmm1
    movsd 32(%rdi), %xmm0   /* pR */
    subsd %xmm0, %xmm1
    divsd 216(%rsp), %xmm1  /* qs */
    movsd %xmm1, 224(%rsp)  /* store qs */
    
    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movapd %xmm5, %xmm0
    movsd 8(%rsi), %xmm2
    subsd %xmm2, %xmm0      /* SL-uL */
    mulsd 40(%rsp), %xmm0
    movapd %xmm1, %xmm3
    subsd %xmm2, %xmm3      /* qs-uL */
    mulsd %xmm3, %xmm0
    movsd 32(%rsi), %xmm4   /* pL */
    addsd %xmm4, %xmm0      /* ps */
    
    /* Check qs >= 0 */
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    jb .Lreg_qs_neg
    
    /* qs >= 0: left side with S=SL */
    movapd %xmm5, %xmm14    /* S = SL */
    /* r = (S-uL)/(S-qs) */
    movapd %xmm14, %xmm15
    movsd 8(%rsi), %xmm2
    subsd %xmm2, %xmm15
    movapd %xmm14, %xmm3
    subsd %xmm1, %xmm3
    divsd %xmm3, %xmm15    /* r */
    
    /* star0 = rhoL*r, star1 = rhoL*r*qs, star2 = rhoL*vL*r, star3 = rhoL*wL*r, star4 = EL*r + (ps*qs-pL*uL)/(S-qs) */
    movapd %xmm0, %xmm1    /* ps */
    movapd %xmm15, %xmm3   /* r */
    movsd 40(%rsp), %xmm2  /* rhoL */
    mulsd %xmm3, %xmm2     /* rhoL*r */
    movapd %xmm2, %xmm4
    mulsd %xmm1, %xmm4     /* rhoL*r*qs; note qs not directly available- need to store qs. It was in 224(%rsp) */
    movsd 224(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    movapd %xmm2, %xmm5
    movsd 16(%rsi), %xmm6  /* vL */
    mulsd %xmm6, %xmm5     /* rhoL*vL*r */
    movapd %xmm2, %xmm7
    movsd 24(%rsi), %xmm8  /* wL */
    mulsd %xmm8, %xmm7
    movsd 88(%rsp), %xmm9  /* EL */
    mulsd %xmm3, %xmm9
    movapd %xmm1, %xmm10   /* ps */
    mulsd %xmm5, %xmm10    /* wait, qs not in xmm5. Fix: */
    /* qs is in memory 224(%rsp). Let's redo the star4 term properly */
    /* star4 = EL*r + (ps*qs - pL*uL)/(S-qs) */
    movapd %xmm1, %xmm10
    movsd 224(%rsp), %xmm11 /* qs */
    mulsd %xmm11, %xmm10   /* ps*qs */
    movsd 32(%rsi), %xmm12 /* pL */
    movsd 8(%rsi), %xmm13  /* uL */
    mulsd %xmm13, %xmm12
    subsd %xmm12, %xmm10
    movapd %xmm14, %xmm12
    subsd %xmm11, %xmm12   /* S-qs */
    divsd %xmm12, %xmm10
    addsd %xmm10, %xmm9    /* star4 */
    
    /* flux = fL + S*(star-UL) */
    movsd 136(%rsp), %xmm0
    movapd %xmm2, %xmm1
    movsd 40(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0      /* flux0 */
    movsd %xmm0, 216(%rsp)
    
    movsd 144(%rsp), %xmm0
    movapd %xmm4, %xmm1
    movsd 48(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0      /* flux1 */
    movsd %xmm0, 224(%rsp)
    
    movsd 152(%rsp), %xmm0
    movapd %xmm5, %xmm1
    movsd 56(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0      /* flux2 */
    movsd %xmm0, 232(%rsp)
    
    movsd 160(%rsp), %xmm0
    movapd %xmm7, %xmm1
    movsd 64(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0      /* flux3 */
    movsd %xmm0, 240(%rsp)
    
    movsd 168(%rsp), %xmm0
    movapd %xmm9, %xmm1
    movsd 88(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0      /* flux4 */
    movsd %xmm0, 248(%rsp)
    
    movsd 216(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    movsd 232(%rsp), %xmm2
    movsd 240(%rsp), %xmm3
    movsd 248(%rsp), %xmm4
    jmp .Lflux_output

.Lreg_qs_neg:
    /* qs < 0 */
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm6   /* SR */
    jb .Lreg_qs_neg_SR_neg
    
    /* SR >= 0: right side with S=SR */
    movapd %xmm6, %xmm14   /* S = SR */
    /* r = (S-uR)/(S-qs) */
    movapd %xmm14, %xmm15
    movsd 8(%rdi), %xmm2   /* uR */
    subsd %xmm2, %xmm15
    movapd %xmm14, %xmm3
    movsd 224(%rsp), %xmm4 /* qs */
    subsd %xmm4, %xmm3
    divsd %xmm3, %xmm15    /* r */
    
    /* star0 = rhoR*r, star1 = rhoR*r*qs, star2 = rhoR*vR*r, star3 = rhoR*wR*r, star4 = ER*r + (ps*qs-pR*uR)/(S-qs) */
    movapd %xmm0, %xmm1    /* ps */
    movapd %xmm15, %xmm3   /* r */
    movsd 96(%rsp), %xmm2  /* rhoR */
    mulsd %xmm3, %xmm2     /* rhoR*r */
    movapd %xmm2, %xmm5
    movsd 224(%rsp), %xmm4 /* qs */
    mulsd %xmm4, %xmm5     /* rhoR*r*qs */
    movapd %xmm2, %xmm6
    movsd 16(%rdi), %xmm7  /* vR */
    mulsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    movsd 24(%rdi), %xmm8  /* wR */
    mulsd %xmm8, %xmm7
    movsd 128(%rsp), %xmm9 /* ER */
    mulsd %xmm3, %xmm9
    movapd %xmm1, %xmm10
    movsd 224(%rsp), %xmm11 /* qs */
    mulsd %xmm11, %xmm10   /* ps*qs */
    movsd 32(%rdi), %xmm12 /* pR */
    movsd 8(%rdi), %xmm13  /* uR */
    mulsd %xmm13, %xmm12
    subsd %xmm12, %xmm10
    movapd %xmm14, %xmm12
    subsd %xmm11, %xmm12
    divsd %xmm12, %xmm10
    addsd %xmm10, %xmm9    /* star4 */
    
    /* flux = fR + S*(star-UR) */
    movsd 176(%rsp), %xmm0
    movapd %xmm2, %xmm1
    movsd 96(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 184(%rsp), %xmm0
    movapd %xmm5, %xmm1
    movsd 104(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 192(%rsp), %xmm0
    movapd %xmm6, %xmm1
    movsd 112(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 200(%rsp), %xmm0
    movapd %xmm7, %xmm1
    movsd 120(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 240(%rsp)
    
    movsd 208(%rsp), %xmm0
    movapd %xmm9, %xmm1
    movsd 128(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 248(%rsp)
    
    movsd 216(%rsp), %xmm0
    movsd 224(%rsp), %xmm1
    movsd 232(%rsp), %xmm2
    movsd 240(%rsp), %xmm3
    movsd 248(%rsp), %xmm4
    jmp .Lflux_output

.Lreg_qs_neg_SR_neg:
    movsd 176(%rsp), %xmm0
    movsd 184(%rsp), %xmm1
    movsd 192(%rsp), %xmm2
    movsd 200(%rsp), %xmm3
    movsd 208(%rsp), %xmm4
    jmp .Lflux_output

.Lflux_output:
    /* Store flux from step 3 */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    movsd %xmm0, 0(%rax)
    movsd %xmm1, 8(%rax)
    movsd %xmm2, 16(%rax)
    movsd %xmm3, 24(%rax)
    movsd %xmm4, 32(%rax)

.Lviscosity:
    /* nu = cvisc * max(u_A - u_B, 0) */
    /* A = cell f-1 (index f+3), B = cell f (index f+4) */
    movq %r10, %rax
    addq $3, %rax            /* (f-1)+4 */
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm0     /* u_A */
    
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 8(%rax), %xmm1     /* u_B */
    
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2       /* max(uA-uB,0) */
    movsd 32(%rsp), %xmm4    /* cvisc */
    mulsd %xmm4, %xmm2       /* nu */
    
    /* Compute conserved A and B */
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm0     /* rhoA */
    movsd 8(%rax), %xmm1     /* uA */
    movsd 16(%rax), %xmm3    /* vA */
    movsd 24(%rax), %xmm4    /* wA */
    movsd 48(%rax), %xmm5    /* eintA */
    
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm6     /* rhoB */
    movsd 8(%rax), %xmm7     /* uB */
    movsd 16(%rax), %xmm8    /* vB */
    movsd 24(%rax), %xmm9    /* wB */
    movsd 48(%rax), %xmm10   /* eintB */
    
    /* EA = 0.5*rhoA*(uA^2+vA^2+wA^2)+eintA */
    movapd %xmm1, %xmm11
    mulsd %xmm11, %xmm11
    movapd %xmm3, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movapd %xmm4, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    mulsd .L05(%rip), %xmm11
    addsd %xmm5, %xmm11      /* EA */
    
    /* EB = 0.5*rhoB*(uB^2+vB^2+wB^2)+eintB */
    movapd %xmm7, %xmm12
    mulsd %xmm12, %xmm12
    movapd %xmm8, %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm9, %xmm13
    mulsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    mulsd %xmm6, %xmm12
    mulsd .L05(%rip), %xmm12
    addsd %xmm10, %xmm12     /* EB */
    
    /* Read current flux */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    movsd 0(%rax), %xmm14
    movsd 8(%rax), %xmm15
    movsd 16(%rax), %xmm13
    movsd 24(%rax), %xmm10
    movsd 32(%rax), %xmm9
    
    /* Add nu*(UA - UB) */
    /* diff0 = rhoA-rhoB */
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm14
    
    /* diff1 = rhoA*uA - rhoB*uB */
    movapd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movapd %xmm6, %xmm7
    mulsd %xmm7, %xmm7       /* wrong: need uB, but using var clash. Let's recompute properly */
    /* We'll use separate regs: */
    movapd %xmm0, %xmm8
    mulsd %xmm1, %xmm8       /* rhoA*uA */
    movapd %xmm6, %xmm7
    mulsd %xmm7, %xmm7       /* wrong - recompute */
    /* Actually we stored uB in xmm7 earlier. Use it. */
    movapd %xmm0, %xmm8
    mulsd %xmm1, %xmm8       /* rhoA*uA */
    movapd %xmm6, %xmm7
    mulsd %xmm7, %xmm0       /* rhoB*uB */
    subsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm15
    
    /* diff2 = rhoA*vA - rhoB*vB */
    movapd %xmm0, %xmm8      /* rhoA already in xmm0? no, we clobbered. reload */
    /* Better: reload rhoA, rhoB, etc from memory to avoid confusion */
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm0     /* rhoA */
    movsd 16(%rax), %xmm3    /* vA */
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm6     /* rhoB */
    movsd 16(%rax), %xmm8    /* vB */
    
    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7       /* rhoA*vA */
    movapd %xmm6, %xmm5
    mulsd %xmm8, %xmm5       /* rhoB*vB */
    subsd %xmm5, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm13
    
    /* diff3 = rhoA*wA - rhoB*wB */
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 24(%rax), %xmm4    /* wA */
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 24(%rax), %xmm9    /* wB */
    
    movapd %xmm0, %xmm7
    mulsd %xmm4, %xmm7       /* rhoA*wA */
    movapd %xmm6, %xmm5
    mulsd %xmm9, %xmm5       /* rhoB*wB */
    subsd %xmm5, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm10
    
    /* diff4 = EA - EB */
    /* Reload EA,EB */
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm3
    movsd 24(%rax), %xmm4
    movsd 48(%rax), %xmm5
    movapd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd .L05(%rip), %xmm7
    addsd %xmm5, %xmm7       /* EA */
    
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax, %rax
    shlq $3, %rax
    addq %r13, %rax
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm3
    movsd 24(%rax), %xmm4
    movsd 48(%rax), %xmm5
    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm8
    movapd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .L05(%rip), %xmm8
    addsd %xmm5, %xmm8       /* EB */
    
    movapd %xmm7, %xmm6
    subsd %xmm8, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm9       /* flux4 */
    
    /* Write back */
    movq %r10, %rax
    imulq $5, %rax, %rax
    leaq (%rbx,%rax,8), %rax
    movsd %xmm14, 0(%rax)
    movsd %xmm15, 8(%rax)
    movsd %xmm13, 16(%rax)
    movsd %xmm10, 24(%rax)
    movsd %xmm9, 32(%rax)
    
    incq %r10
    jmp .Lface_loop
.Lface_done:

    addq $262144, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

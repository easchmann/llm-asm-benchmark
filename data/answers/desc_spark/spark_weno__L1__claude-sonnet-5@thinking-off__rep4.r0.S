/* spark_weno: WENO5 reconstruction (x86-64, SysV, AT&T syntax)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * Args: rdi=n  rsi=q  rdx=flat  xmm0=smalldens  xmm1=smallpres
 *       rcx=qm  r8=qp
 *
 * q layout: value v of cell idx (idx in [-2, n+1]) is q[7*(idx+2)+v].
 * For output cell i, variable v, stencil cells are i-2..i+2, i.e.
 * q index = 7*(i+k)+v for k = 0..4 (k=0 -> i-2, ..., k=4 -> i+2).
 */

    .text
    .globl spark_weno
    .type spark_weno,@function

spark_weno:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    /* Stack locals (after pushes, rsp is 16-byte aligned minus 48;
       allocate 160 bytes, plenty, keep 16-byte alignment). */
    sub  $160, %rsp

    movq %rdi, %r15          /* n */
    movq %rsi, %r14          /* q */
    movq %rdx, %r13          /* flat */
    movq %rcx, %r12          /* qm */
    movq %r8,  %rbp          /* qp */
    movsd %xmm0, 0(%rsp)     /* smalldens */
    movsd %xmm1, 8(%rsp)     /* smallpres */

    xor %rbx, %rbx           /* i = 0 */

.Louter_loop:
    cmp %r15, %rbx
    jge .Ldone

    movsd (%r13,%rbx,8), %xmm0
    movsd %xmm0, 16(%rsp)       /* f */
    movsd .Lone(%rip), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)       /* 1-f */

    xor %rcx, %rcx              /* v = 0 */

.Linner_loop:
    cmp $7, %rcx
    jge .Linner_done

    /* Load s0..s4 = variable v of cells i-2..i+2
       q index = 7*(i+k)+v, k=0..4 */
    lea (%rbx,%rcx), %rax       /* not used directly; compute per k */

    mov %rbx, %rax              /* rax = i+0 */
    imul $7, %rax, %rdx
    add %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm0
    movsd %xmm0, 32(%rsp)       /* s0 */

    lea 1(%rbx), %rax
    imul $7, %rax, %rdx
    add %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm0
    movsd %xmm0, 40(%rsp)       /* s1 */

    lea 2(%rbx), %rax
    imul $7, %rax, %rdx
    add %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm0
    movsd %xmm0, 48(%rsp)       /* s2 */

    lea 3(%rbx), %rax
    imul $7, %rax, %rdx
    add %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm0
    movsd %xmm0, 56(%rsp)       /* s3 */

    lea 4(%rbx), %rax
    imul $7, %rax, %rdx
    add %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm0
    movsd %xmm0, 64(%rsp)       /* s4 */

    /* ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---- */
    movsd 32(%rsp), %xmm0        /* s0 */
    movsd 40(%rsp), %xmm1        /* s1 */
    mulsd .Ltwo(%rip), %xmm1
    subsd %xmm1, %xmm0           /* s0-2*s1 */
    addsd 48(%rsp), %xmm0        /* +s2 */
    mulsd %xmm0, %xmm0
    mulsd .Lc13_12(%rip), %xmm0  /* term1 */

    movsd 32(%rsp), %xmm1
    movsd 40(%rsp), %xmm2
    mulsd .Lfour(%rip), %xmm2
    subsd %xmm2, %xmm1           /* s0-4*s1 */
    movsd 48(%rsp), %xmm2
    mulsd .Lthree(%rip), %xmm2
    addsd %xmm2, %xmm1           /* s0-4*s1+3*s2 */
    mulsd %xmm1, %xmm1
    mulsd .Lc1_4(%rip), %xmm1    /* term2 */

    addsd %xmm1, %xmm0           /* b1 */
    movsd %xmm0, 72(%rsp)        /* b1 */

    /* ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    mulsd .Ltwo(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd 56(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc13_12(%rip), %xmm0

    movsd 40(%rsp), %xmm1
    subsd 56(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .Lc1_4(%rip), %xmm1

    addsd %xmm1, %xmm0
    movsd %xmm0, 80(%rsp)        /* b2 */

    /* ---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ---- */
    movsd 48(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd .Ltwo(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd .Lc13_12(%rip), %xmm0

    movsd 48(%rsp), %xmm1
    mulsd .Lthree(%rip), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd .Lfour(%rip), %xmm2
    subsd %xmm2, %xmm1
    addsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd .Lc1_4(%rip), %xmm1

    addsd %xmm1, %xmm0
    movsd %xmm0, 88(%rsp)        /* b3 */

    /* tau = |b1 - b3| */
    movsd 72(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd .Labsmask(%rip), %xmm1
    andpd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)        /* tau */

    /* c1 = 1 + tau/(b1+eps) */
    movsd 72(%rsp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd 96(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, 104(%rsp)       /* c1 */

    /* c2 = 1 + tau/(b2+eps) */
    movsd 80(%rsp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd 96(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, 112(%rsp)       /* c2 */

    /* c3 = 1 + tau/(b3+eps) */
    movsd 88(%rsp), %xmm0
    addsd .Leps(%rip), %xmm0
    movsd 96(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, 120(%rsp)       /* c3 */

    /* ===== right face ===== */
    movsd .Ld1r(%rip), %xmm0
    mulsd 104(%rsp), %xmm0       /* a1 */
    movsd .Ld2r(%rip), %xmm1
    mulsd 112(%rsp), %xmm1       /* a2 */
    movsd .Ld3r(%rip), %xmm2
    mulsd 120(%rsp), %xmm2       /* a3 */

    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3           /* sum */

    divsd %xmm3, %xmm0           /* w1 */
    divsd %xmm3, %xmm1           /* w2 */
    divsd %xmm3, %xmm2           /* w3 */

    /* poly1r = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd 32(%rsp), %xmm4
    mulsd .Ltwo(%rip), %xmm4
    movsd 40(%rsp), %xmm5
    mulsd .Lseven(%rip), %xmm5
    subsd %xmm5, %xmm4
    movsd 48(%rsp), %xmm5
    mulsd .Leleven(%rip), %xmm5
    addsd %xmm5, %xmm4
    divsd .Lsix(%rip), %xmm4
    mulsd %xmm0, %xmm4            /* w1 * poly1r */

    /* poly2r = (-s1 + 5*s2 + 2*s3)/6 */
    movsd 40(%rsp), %xmm5
    mulsd .Lnegone(%rip), %xmm5
    movsd 48(%rsp), %xmm6
    mulsd .Lfive(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd 56(%rsp), %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    mulsd %xmm1, %xmm5            /* w2 * poly2r */
    addsd %xmm5, %xmm4

    /* poly3r = (2*s2 + 5*s3 - s4)/6 */
    movsd 48(%rsp), %xmm5
    mulsd .Ltwo(%rip), %xmm5
    movsd 56(%rsp), %xmm6
    mulsd .Lfive(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd 64(%rsp), %xmm5
    divsd .Lsix(%rip), %xmm5
    mulsd %xmm2, %xmm5            /* w3 * poly3r */
    addsd %xmm5, %xmm4             /* r (unblended) */

    /* blend: r = f*r + (1-f)*s2 */
    mulsd 16(%rsp), %xmm4
    movsd 48(%rsp), %xmm6
    mulsd 24(%rsp), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, 128(%rsp)        /* r final (pre-monotonicity) */

    /* ===== left face ===== */
    movsd .Ld1l(%rip), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd .Ld2l(%rip), %xmm1
    mulsd 112(%rsp), %xmm1
    movsd .Ld3l(%rip), %xmm2
    mulsd 120(%rsp), %xmm2

    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    divsd %xmm3, %xmm0            /* w1 */
    divsd %xmm3, %xmm1            /* w2 */
    divsd %xmm3, %xmm2            /* w3 */

    /* poly1l = (-s0 + 5*s1 + 2*s2)/6 */
    movsd 32(%rsp), %xmm4
    mulsd .Lnegone(%rip), %xmm4
    movsd 40(%rsp), %xmm5
    mulsd .Lfive(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd 48(%rsp), %xmm5
    mulsd .Ltwo(%rip), %xmm5
    addsd %xmm5, %xmm4
    divsd .Lsix(%rip), %xmm4
    mulsd %xmm0, %xmm4             /* w1*poly1l */

    /* poly2l = (2*s1 + 5*s2 - s3)/6 */
    movsd 40(%rsp), %xmm5
    mulsd .Ltwo(%rip), %xmm5
    movsd 48(%rsp), %xmm6
    mulsd .Lfive(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd 56(%rsp), %xmm5
    divsd .Lsix(%rip), %xmm5
    mulsd %xmm1, %xmm5             /* w2*poly2l */
    addsd %xmm5, %xmm4

    /* poly3l = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd 48(%rsp), %xmm5
    mulsd .Leleven(%rip), %xmm5
    movsd 56(%rsp), %xmm6
    mulsd .Lseven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd 64(%rsp), %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    mulsd %xmm2, %xmm5             /* w3*poly3l */
    addsd %xmm5, %xmm4              /* l (unblended) */

    /* blend: l = f*l + (1-f)*s2 */
    mulsd 16(%rsp), %xmm4
    movsd 48(%rsp), %xmm6
    mulsd 24(%rsp), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, 136(%rsp)          /* l final (pre-monotonicity) */

    /* monotonicity check: if (r-s2)*(s2-l) <= 0 then r=s2, l=s2 */
    movsd 128(%rsp), %xmm0          /* r */
    movsd 48(%rsp), %xmm1           /* s2 */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2              /* r - s2 */

    movsd 136(%rsp), %xmm3          /* l */
    movsd %xmm1, %xmm4
    subsd %xmm3, %xmm4              /* s2 - l */

    mulsd %xmm4, %xmm2              /* (r-s2)*(s2-l) */

    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm2             /* compare product with 0 */
    jbe .Lmono_flat

    /* keep r,l as-is */
    movsd 128(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    jmp .Lstore_rl

.Lmono_flat:
    movsd 48(%rsp), %xmm0            /* r = s2 */
    movsd 48(%rsp), %xmm1            /* l = s2 */

.Lstore_rl:
    /* xmm0 = r (goes to qp), xmm1 = l (goes to qm) */

    /* apply smalldens/smallpres clamps:
       v==0 -> density, clamp with smalldens
       v==4 -> pressure, clamp with smallpres */
    cmp $0, %rcx
    je .Lclamp_dens
    cmp $4, %rcx
    je .Lclamp_pres
    jmp .Lstore_final

.Lclamp_dens:
    movsd 0(%rsp), %xmm2             /* smalldens */
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    jmp .Lstore_final

.Lclamp_pres:
    movsd 8(%rsp), %xmm2             /* smallpres */
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1

.Lstore_final:
    /* store into qp[7*i+v] = r (xmm0), qm[7*i+v] = l (xmm1) */
    mov %rbx, %rax
    imul $7, %rax, %rdx
    add %rcx, %rdx
    movsd %xmm0, (%rbp,%rdx,8)        /* qp */
    movsd %xmm1, (%r12,%rdx,8)        /* qm */

    inc %rcx
    jmp .Linner_loop

.Linner_done:
    inc %rbx
    jmp .Louter_loop

.Ldone:
    add $160, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Lc13_12: .double 1.0833333333333333
.Lc1_4:   .double 0.25
.Leps:    .double 1e-36
.Lone:    .double 1.0
.Lsix:    .double 6.0
.Ltwo:    .double 2.0
.Lthree:  .double 3.0
.Lfour:   .double 4.0
.Lfive:   .double 5.0
.Lseven:  .double 7.0
.Leleven: .double 11.0
.Lnegone: .double -1.0
.Ld1r:    .double 0.1
.Ld2r:    .double 0.6
.Ld3r:    .double 0.3
.Ld1l:    .double 0.3
.Ld2l:    .double 0.6
.Ld3l:    .double 0.1
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0

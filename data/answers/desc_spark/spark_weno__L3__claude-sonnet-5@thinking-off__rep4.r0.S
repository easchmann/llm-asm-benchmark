/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 */
    .data
    .align 16
c_two:      .double 2.0
c_three:    .double 3.0
c_four:     .double 4.0
c_five:     .double 5.0
c_seven:    .double 7.0
c_eleven:   .double 11.0
c_1312:     .double 1.0833333333333333
c_quarter:  .double 0.25
c_sixth:    .double 0.16666666666666666
c_one:      .double 1.0
c_zero:     .double 0.0
c_eps:      .double 1e-36
c_p1:       .double 0.1
c_p6:       .double 0.6
c_p3:       .double 0.3
c_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl spark_weno
    .type spark_weno,@function

/*
 * Register usage across the function body:
 *   rbx = n
 *   r12 = q
 *   r13 = flat
 *   r14 = qm
 *   r15 = qp
 *   r9  = i
 *   xmm13 = smalldens (never touched inside loops)
 *   xmm14 = smallpres (never touched inside loops)
 *
 * Inner (per variable) temporaries use xmm0-xmm12, xmm15.
 * xmm15 holds flat[i] for the duration of the 7-variable loop; it is
 * saved/restored around the per-variable math via the stack whenever
 * we need more scratch, but in this version we simply keep flat[i]
 * in a stack slot instead of a register to avoid any risk of clobber.
 */

spark_weno:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp        /* local stack: [0]=flat_i, [8]=s2(right mix base), [16]=spare */

    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %r14
    mov %r8,  %r15
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14

    xor %r9, %r9
    test %rbx, %rbx
    jle .Lfunc_done

.Lrow_loop:
    cmp %rbx, %r9
    jge .Lfunc_done

    mov %r9, %r10
    imul $56, %r10, %r10
    lea (%r12,%r10), %rax      /* rax = &q[row i] = s0 row */

    movsd (%r13,%r9,8), %xmm0
    movsd %xmm0, 0(%rsp)        /* stash flat[i] */

    mov %r9, %r10
    imul $56, %r10, %r10
    lea (%r14,%r10), %rcx       /* qm out row */
    lea (%r15,%r10), %rdx       /* qp out row */

    xor %r11, %r11

.Lvar_loop:
    cmp $7, %r11
    jge .Lvar_done

    mov %r11, %r8
    shl $3, %r8

    movsd 0(%rax,%r8), %xmm0       /* s0 */
    movsd 56(%rax,%r8), %xmm1      /* s1 */
    movsd 112(%rax,%r8), %xmm2     /* s2 */
    movsd 168(%rax,%r8), %xmm3     /* s3 */
    movsd 224(%rax,%r8), %xmm4     /* s4 */

    /* ---------- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---------- */
    movsd %xmm1, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6             /* t1 */
    mulsd %xmm6, %xmm6             /* t1^2 */

    movsd %xmm1, %xmm7
    mulsd c_four(%rip), %xmm7
    movsd %xmm0, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm2, %xmm9
    mulsd c_three(%rip), %xmm9
    addsd %xmm9, %xmm8             /* t2 */
    mulsd %xmm8, %xmm8             /* t2^2 */

    mulsd c_1312(%rip), %xmm6
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm6
    movsd %xmm6, %xmm9              /* b1 */

    /* ---------- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---------- */
    movsd %xmm2, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6

    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7

    mulsd c_1312(%rip), %xmm6
    mulsd c_quarter(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm10              /* b2 */

    /* ---------- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---------- */
    movsd %xmm3, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6

    movsd %xmm2, %xmm7
    mulsd c_three(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd c_four(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7

    mulsd c_1312(%rip), %xmm6
    mulsd c_quarter(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, %xmm11               /* b3 */

    /* tau = |b1 - b3| */
    movsd %xmm9, %xmm12
    subsd %xmm11, %xmm12
    andpd c_absmask(%rip), %xmm12     /* tau */

    /* ck1 = 1 + tau/(b1+eps) */
    movsd %xmm9, %xmm5
    addsd c_eps(%rip), %xmm5
    movsd %xmm12, %xmm6
    divsd %xmm5, %xmm6
    addsd c_one(%rip), %xmm6          /* ck1 -> xmm6 */

    /* ck2 = 1 + tau/(b2+eps) */
    movsd %xmm10, %xmm5
    addsd c_eps(%rip), %xmm5
    movsd %xmm12, %xmm7
    divsd %xmm5, %xmm7
    addsd c_one(%rip), %xmm7          /* ck2 -> xmm7 */

    /* ck3 = 1 + tau/(b3+eps) */
    movsd %xmm11, %xmm5
    addsd c_eps(%rip), %xmm5
    movsd %xmm12, %xmm8
    divsd %xmm5, %xmm8
    addsd c_one(%rip), %xmm8          /* ck3 -> xmm8 */

    /* s0..s4 still intact in xmm0..xmm4 */

    /* ---------- RIGHT candidates ---------- */
    /* r1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd %xmm0, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm1, %xmm12
    mulsd c_seven(%rip), %xmm12
    subsd %xmm12, %xmm5
    movsd %xmm2, %xmm12
    mulsd c_eleven(%rip), %xmm12
    addsd %xmm12, %xmm5
    mulsd c_sixth(%rip), %xmm5         /* r1 -> xmm5 */

    /* r2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd %xmm2, %xmm12
    mulsd c_five(%rip), %xmm12
    subsd %xmm1, %xmm12
    movsd %xmm3, %xmm15b
    /* xmm15 is free to use here (flat[i] is on stack, not in xmm15) */
    movsd %xmm3, %xmm15
    mulsd c_two(%rip), %xmm15
    addsd %xmm15, %xmm12
    mulsd c_sixth(%rip), %xmm12         /* r2 -> xmm12 */

    /* r3 = (2 s2 + 5 s3 - s4)/6 */
    movsd %xmm2, %xmm15
    mulsd c_two(%rip), %xmm15
    movsd %xmm3, %xmm0b_tmp
    /* need another scratch; s0 (xmm0) no longer needed after this point for right-face,
       but IS needed for left-face below, so don't clobber xmm0. Use stack slot instead. */
    movsd %xmm3, 16(%rsp)
    movsd 16(%rsp), %xmm1b_unused
    /* straightforward: */
    movsd %xmm3, %xmm15
    mulsd c_five(%rip), %xmm15
    movsd %xmm2, %xmm1b_unused2
    jmp .Lr3_calc

.Lr3_calc:
    movsd %xmm2, %xmm15b
    nop

    /* Clean r3 computation using unused regs: r3 needs s2,s3,s4 which are xmm2,xmm3,xmm4.
       Use xmm15 as scratch result accumulator, but save/restore flat is on stack already (safe). */
    movsd %xmm2, %xmm15
    mulsd c_two(%rip), %xmm15
    movsd %xmm3, %xmm0
    mulsd c_five(%rip), %xmm0
    addsd %xmm0, %xmm15
    subsd %xmm4, %xmm15
    mulsd c_sixth(%rip), %xmm15          /* r3 -> xmm15 */

    /* NOTE: xmm0 (s0) just got clobbered! We need s0 again for LEFT face r1-analog.
       Reload s0 from memory now. */
    movsd 0(%rax,%r8), %xmm0              /* reload s0 */

    /* weights for right: w1=0.1*ck1,w2=0.6*ck2,w3=0.3*ck3 */
    movsd %xmm6, %xmm1
    mulsd c_p1(%rip), %xmm1               /* w1 */
    movsd %xmm7, %xmm2b_tmp
    jmp .Lweights_right

.Lweights_right:
    movsd %xmm7, %xmm3b_tmp
    nop
    /* recompute cleanly: w2 from ck2(xmm7), w3 from ck3(xmm8) */
    movsd %xmm7, %xmm2
    mulsd c_p6(%rip), %xmm2                /* w2  -- but xmm2 held s2! already consumed above, safe now */
    movsd %xmm8, %xmm3
    mulsd c_p3(%rip), %xmm3                /* w3  -- xmm3 held s3, already consumed, safe now */

    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4                     /* sum of weights, xmm4 (s4 already consumed, safe) */

    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm2
    divsd %xmm4, %xmm3

    mulsd %xmm5, %xmm1     /* w1*r1 */
    mulsd %xmm12, %xmm2    /* w2*r2 */
    mulsd %xmm15, %xmm3    /* w3*r3 */
    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4      /* xmm4 = right face value */
    movsd %xmm4, 16(%rsp)   /* stash right face */

    /* ---------- LEFT candidates ----------
       need fresh s0..s4; reload all */
    movsd 0(%rax,%r8), %xmm0
    movsd 56(%rax,%r8), %xmm1
    movsd 112(%rax,%r8), %xmm2
    movsd 168(%rax,%r8), %xmm3
    movsd 224(%rax,%r8), %xmm4

    /* l1 = (-s0 + 5 s1 + 2 s2)/6 */
    movsd %xmm1, %xmm5
    mulsd c_five(%rip), %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm2, %xmm15
    mulsd c_two(%rip), %xmm15
    addsd %xmm15, %xmm5
    mulsd c_sixth(%rip), %xmm5            /* l1 -> xmm5 */

    /* l2 = (2 s1 + 5 s2 - s3)/6 */
    movsd %xmm1, %xmm12
    mulsd c_two(%rip), %xmm12
    movsd %xmm2, %xmm15
    mulsd c_five(%rip), %xmm15
    addsd %xmm15, %xmm12
    subsd %xmm3, %xmm12
    mulsd c_sixth(%rip), %xmm12            /* l2 -> xmm12 */

    /* l3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd %xmm2, %xmm15
    mulsd c_eleven(%rip), %xmm15
    movsd %xmm3, %xmm0
    mulsd c_seven(%rip), %xmm0
    subsd %xmm0, %xmm15
    movsd %xmm4, %xmm0
    mulsd c_two(%rip), %xmm0
    addsd %xmm0, %xmm15
    mulsd c_sixth(%rip), %xmm15             /* l3 -> xmm15 */

    /* reload s2 (needed later for mixing) since xmm2 still holds it - good, untouched.
       weights for left: w1=0.3*ck1, w2=0.6*ck2, w3=0.1*ck3 (ck1,ck2,ck3 in xmm6,xmm7,xmm8 - still valid, never touched since computed) */
    movsd %xmm6, %xmm0
    mulsd c_p3(%rip), %xmm0                 /* w1 */
    movsd %xmm7, %xmm1
    mulsd c_p6(%rip), %xmm1                 /* w2 */
    movsd %xmm8, %xmm3
    mulsd c_p1(%rip), %xmm3                 /* w3 */

    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    addsd %xmm3, %xmm4                       /* sum */

    divsd %xmm4, %xmm0
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm3

    mulsd %xmm5, %xmm0      /* w1*l1 */
    mulsd %xmm12, %xmm1     /* w2*l2 */
    mulsd %xmm15, %xmm3     /* w3*l3 */
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    addsd %xmm3, %xmm4       /* xmm4 = left face value */

    /* now: xmm2 = s2 (cell center value, intact)
             16(%rsp) = right face value
             xmm4 = left face value
       mix with flat: face = flat*face + (1-flat)*s2 */
    movsd 0(%rsp), %xmm6     /* flat[i] */
    movsd 16(%rsp), %xmm7    /* right */

    /* mixed_right = flat*right + (1-flat)*s2 */
    movsd c_one(%rip), %xmm8
    subsd %xmm6, %xmm8        /* 1-flat */
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9        /* (1-flat)*s2 */
    movsd %xmm6, %xmm10
    mulsd %xmm7, %xmm10       /* flat*right */
    addsd %xmm9, %xmm10        /* mixed right -> xmm10 */

    /* mixed_left = flat*left + (1-flat)*s2 */
    movsd %xmm2, %xmm11
    mulsd %xmm8, %xmm11        /* (1-flat)*s2  (reuse xmm8 = 1-flat) */
    movsd %xmm6, %xmm12
    mulsd %xmm4, %xmm12         /* flat*left */
    addsd %xmm11, %xmm12         /* mixed left -> xmm12 */

    /* monotonicity check: (right - s2)*(s2 - left) <= 0 => both = s2 */
    movsd %xmm10, %xmm13b_unused
    /* use safe temps: xmm5, xmm15 now free */
    movsd %xmm10, %xmm5
    subsd %xmm2, %xmm5          /* right - s2 */
    movsd %xmm2, %xmm15
    subsd %xmm12, %xmm15        /* s2 - left */
    mulsd %xmm15, %xmm5         /* product */

    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm5
    ja .Lstore_face             /* product > 0 : keep values */
    /* else set both to s2 */
    movsd %xmm2, %xmm10
    movsd %xmm2, %xmm12

.Lstore_face:
    /* xmm10 = right(qp), xmm12 = left(qm) for this variable */
    movsd %xmm12, 0(%rcx,%r8)
    movsd %xmm10, 0(%rdx,%r8)

    add $1, %r11
    jmp .Lvar_loop

.Lvar_done:
    /* clamp density (var 0) and pressure (var 4) to smalldens/smallpres on both faces */
    movsd 0(%rcx), %xmm0        /* qm density */
    maxsd %xmm13, %xmm0
    movsd %xmm0, 0(%rcx)
    movsd 0(%rdx), %xmm0        /* qp density */
    maxsd %xmm13, %xmm0
    movsd %xmm0, 0(%rdx)

    movsd 32(%rcx), %xmm0       /* qm pressure, var4 offset=4*8=32 */
    maxsd %xmm14, %xmm0
    movsd %xmm0, 32(%rcx)
    movsd 32(%rdx), %xmm0       /* qp pressure */
    maxsd %xmm14, %xmm0
    movsd %xmm0, 32(%rdx)

    add $1, %r9
    jmp .Lrow_loop

.Lfunc_done:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_weno, .-spark_weno

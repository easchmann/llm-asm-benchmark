/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *             rcx=qm, r8=qp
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
c_eps:      .double 1e-36
c_p1:       .double 0.1
c_p6:       .double 0.6
c_p3:       .double 0.3
c_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x0000000000000000

    .text
    .globl spark_weno
    .type spark_weno,@function

/*
 * Persistent registers across the row loop:
 *   rbx = n
 *   r12 = q
 *   r13 = flat
 *   r14 = qm
 *   r15 = qp
 *   rbp = i (row index)
 *   xmm13 = smalldens
 *   xmm14 = smallpres
 *
 * Stack: 16 bytes reserved (aligned), used as scratch:
 *   0(%rsp)  = flat[i]
 *   8(%rsp)  = right face value (scratch)
 */

spark_weno:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %r14
    mov %r8,  %r15
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14

    xor %rbp, %rbp
    test %rbx, %rbx
    jle .Lfunc_done

.Lrow_loop:
    cmp %rbx, %rbp
    jge .Lfunc_done

    /* row base for s0 (cell i-2): byte offset = 56*i  from q */
    mov %rbp, %r9
    imul $56, %r9, %r9
    lea (%r12,%r9), %rax        /* rax = &q[cell i-2], row stride 56 */

    movsd (%r13,%rbp,8), %xmm0
    movsd %xmm0, 0(%rsp)        /* stash flat[i] */

    mov %rbp, %r9
    imul $56, %r9, %r9
    lea (%r14,%r9), %rcx        /* qm out row for cell i */
    lea (%r15,%r9), %rdx        /* qp out row for cell i */

    xor %r11, %r11

.Lvar_loop:
    cmp $7, %r11
    jge .Lvar_done

    mov %r11, %r10
    shl $3, %r10                /* byte offset of variable within a cell row */

    movsd 0(%rax,%r10), %xmm0       /* s0 */
    movsd 56(%rax,%r10), %xmm1      /* s1 */
    movsd 112(%rax,%r10), %xmm2     /* s2 */
    movsd 168(%rax,%r10), %xmm3     /* s3 */
    movsd 224(%rax,%r10), %xmm4     /* s4 */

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
    addsd %xmm8, %xmm6             /* b1 -> xmm6 */

    /* ---------- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---------- */
    movsd %xmm2, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm1, %xmm7
    subsd %xmm5, %xmm7
    addsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7

    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8

    mulsd c_1312(%rip), %xmm7
    mulsd c_quarter(%rip), %xmm8
    addsd %xmm8, %xmm7              /* b2 -> xmm7 */

    /* ---------- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---------- */
    movsd %xmm3, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm2, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8

    movsd %xmm2, %xmm9
    mulsd c_three(%rip), %xmm9
    movsd %xmm3, %xmm15
    mulsd c_four(%rip), %xmm15
    subsd %xmm15, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9

    mulsd c_1312(%rip), %xmm8
    mulsd c_quarter(%rip), %xmm9
    addsd %xmm9, %xmm8               /* b3 -> xmm8 */

    /* tau = |b1 - b3| */
    movsd %xmm6, %xmm9
    subsd %xmm8, %xmm9
    andpd c_absmask(%rip), %xmm9     /* tau -> xmm9 */

    /* ck1 = 1 + tau/(b1+eps) -> xmm10 */
    movsd %xmm6, %xmm10
    addsd c_eps(%rip), %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11
    movsd c_one(%rip), %xmm10
    addsd %xmm11, %xmm10             /* ck1 -> xmm10 */

    /* ck2 = 1 + tau/(b2+eps) -> xmm11 */
    movsd %xmm7, %xmm12
    addsd c_eps(%rip), %xmm12
    movsd %xmm9, %xmm11
    divsd %xmm12, %xmm11
    addsd c_one(%rip), %xmm11         /* ck2 -> xmm11 */

    /* ck3 = 1 + tau/(b3+eps) -> xmm12 */
    movsd %xmm8, %xmm15
    addsd c_eps(%rip), %xmm15
    movsd %xmm9, %xmm12
    divsd %xmm15, %xmm12
    addsd c_one(%rip), %xmm12         /* ck3 -> xmm12 */

    /* reload s0..s4 fresh (xmm0..xmm4 preserved actually, but reload for safety) */
    movsd 0(%rax,%r10), %xmm0
    movsd 56(%rax,%r10), %xmm1
    movsd 112(%rax,%r10), %xmm2
    movsd 168(%rax,%r10), %xmm3
    movsd 224(%rax,%r10), %xmm4

    /* ---------- RIGHT candidates ---------- */
    /* r1 = (2 s0 - 7 s1 + 11 s2)/6 -> xmm5 */
    movsd %xmm0, %xmm5
    mulsd c_two(%rip), %xmm5
    movsd %xmm1, %xmm15
    mulsd c_seven(%rip), %xmm15
    subsd %xmm15, %xmm5
    movsd %xmm2, %xmm15
    mulsd c_eleven(%rip), %xmm15
    addsd %xmm15, %xmm5
    mulsd c_sixth(%rip), %xmm5

    /* r2 = (-s1 + 5 s2 + 2 s3)/6 -> xmm15 */
    movsd %xmm2, %xmm15
    mulsd c_five(%rip), %xmm15
    subsd %xmm1, %xmm15
    movsd %xmm3, 8(%rsp)
    movsd 8(%rsp), %xmm1
    mulsd c_two(%rip), %xmm1
    addsd %xmm1, %xmm15
    mulsd c_sixth(%rip), %xmm15

    /* r3 = (2 s2 + 5 s3 - s4)/6 -> xmm1 */
    movsd %xmm2, %xmm1
    mulsd c_two(%rip), %xmm1
    movsd 8(%rsp), %xmm0
    mulsd c_five(%rip), %xmm0
    addsd %xmm0, %xmm1
    subsd %xmm4, %xmm1
    mulsd c_sixth(%rip), %xmm1

    /* weights for right: w1=0.1*ck1, w2=0.6*ck2, w3=0.3*ck3 */
    movsd %xmm10, %xmm6
    mulsd c_p1(%rip), %xmm6          /* w1 */
    movsd %xmm11, %xmm7
    mulsd c_p6(%rip), %xmm7          /* w2 */
    movsd %xmm12, %xmm8
    mulsd c_p3(%rip), %xmm8          /* w3 */

    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9               /* sum */

    divsd %xmm9, %xmm6
    divsd %xmm9, %xmm7
    divsd %xmm9, %xmm8

    mulsd %xmm5, %xmm6    /* w1*r1 */
    mulsd %xmm15, %xmm7   /* w2*r2 */
    mulsd %xmm1, %xmm8    /* w3*r3 */
    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9     /* right face value -> xmm9 */
    movsd %xmm9, 8(%rsp)   /* stash right face */

    /* ---------- LEFT candidates: reload fresh s0..s4 ---------- */
    movsd 0(%rax,%r10), %xmm0
    movsd 56(%rax,%r10), %xmm1
    movsd 112(%rax,%r10), %xmm2
    movsd 168(%rax,%r10), %xmm3
    movsd 224(%rax,%r10), %xmm4

    /* l1 = (-s0 + 5 s1 + 2 s2)/6 -> xmm5 */
    movsd %xmm1, %xmm5
    mulsd c_five(%rip), %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm2, %xmm15
    mulsd c_two(%rip), %xmm15
    addsd %xmm15, %xmm5
    mulsd c_sixth(%rip), %xmm5

    /* l2 = (2 s1 + 5 s2 - s3)/6 -> xmm15 */
    movsd %xmm1, %xmm15
    mulsd c_two(%rip), %xmm15
    movsd %xmm2, %xmm0
    mulsd c_five(%rip), %xmm0
    addsd %xmm0, %xmm15
    subsd %xmm3, %xmm15

    mulsd c_sixth(%rip), %xmm15

    /* l3 = (11 s2 - 7 s3 + 2 s4)/6 -> xmm0 */
    movsd %xmm2, %xmm0
    mulsd c_eleven(%rip), %xmm0
    movsd %xmm3, %xmm6
    mulsd c_seven(%rip), %xmm6
    subsd %xmm6, %xmm0
    movsd %xmm4, %xmm6
    mulsd c_two(%rip), %xmm6
    addsd %xmm6, %xmm0
    mulsd c_sixth(%rip), %xmm0

    /* weights for left: w1=0.3*ck1, w2=0.6*ck2, w3=0.1*ck3
       ck1,ck2,ck3 still in xmm10,xmm11,xmm12 (untouched since computed) */
    movsd %xmm10, %xmm6
    mulsd c_p3(%rip), %xmm6          /* w1 */
    movsd %xmm11, %xmm7
    mulsd c_p6(%rip), %xmm7          /* w2 */
    movsd %xmm12, %xmm8
    mulsd c_p1(%rip), %xmm8          /* w3 */

    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9               /* sum */

    divsd %xmm9, %xmm6
    divsd %xmm9, %xmm7
    divsd %xmm9, %xmm8

    mulsd %xmm5, %xmm6     /* w1*l1 */
    mulsd %xmm15, %xmm7    /* w2*l2 */
    mulsd %xmm0, %xmm8     /* w3*l3 */
    movsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9      /* left face value -> xmm9 */

    /* reload s2 (cell center) fresh for mixing */
    movsd 112(%rax,%r10), %xmm2

    movsd 0(%rsp), %xmm6     /* flat[i] */
    movsd 8(%rsp), %xmm7     /* right face */
    /* xmm9 = left face value */

    movsd c_one(%rip), %xmm8
    subsd %xmm6, %xmm8        /* 1-flat -> xmm8 */

    /* mixed_right = flat*right + (1-flat)*s2 -> xmm10 */
    movsd %xmm2, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm6, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10

    /* mixed_left = flat*left + (1-flat)*s2 -> xmm12 */
    movsd %xmm2, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm6, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm12

    /* monotonicity check: (right - s2)*(s2 - left) <= 0 => both = s2 */
    movsd %xmm10, %xmm5
    subsd %xmm2, %xmm5          /* right - s2 */
    movsd %xmm2, %xmm15
    subsd %xmm12, %xmm15        /* s2 - left */
    mulsd %xmm15, %xmm5         /* product */

    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm5
    ja .Lstore_face              /* product > 0 : keep values */
    movsd %xmm2, %xmm10
    movsd %xmm2, %xmm12

.Lstore_face:
    movsd %xmm12, 0(%rcx,%r10)
    movsd %xmm10, 0(%rdx,%r10)

    add $1, %r11
    jmp .Lvar_loop

.Lvar_done:
    /* clamp density (var0, offset 0) and pressure (var4, offset 32) */
    movsd 0(%rcx), %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, 0(%rcx)
    movsd 0(%rdx), %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, 0(%rdx)

    movsd 32(%rcx), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 32(%rcx)
    movsd 32(%rdx), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, 32(%rdx)

    add $1, %rbp
    jmp .Lrow_loop

.Lfunc_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size spark_weno, .-spark_weno

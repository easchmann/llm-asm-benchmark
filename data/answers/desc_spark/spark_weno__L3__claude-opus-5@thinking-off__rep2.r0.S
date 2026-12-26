    .text
    .section .rodata
    .align 8
.LC13_12:   .double 1.0833333333333333   /* 13/12 */
.LC0_25:    .double 0.25
.LC1e36:    .double 1e-36
.LCone:     .double 1.0
.LC0_1:     .double 0.1
.LC0_6:     .double 0.6
.LC0_3:     .double 0.3
.LCsixth:   .double 0.16666666666666666  /* 1/6 */
.LCtwo:     .double 2.0
.LCseven:   .double 7.0
.LCeleven:  .double 11.0
.LCfive:    .double 5.0
.LCfour:    .double 4.0
.LCthree:   .double 3.0
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
.LCzero:    .double 0.0

    .text
    .globl spark_weno
    .type spark_weno, @function

/* void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)
   rdi = n
   rsi = q
   rdx = flat
   xmm0 = smalldens
   xmm1 = smallpres
   rcx = qm
   r8  = qp
*/
spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    test    %rdi, %rdi
    jle     .Ldone

    /* stash smalldens / smallpres on the stack */
    movsd   %xmm0, -72(%rbp)        /* smalldens */
    movsd   %xmm1, -80(%rbp)        /* smallpres */

    mov     %rdi, %r15              /* n */
    mov     %rsi, %r14              /* q base (cell -2, var 0) */
    mov     %rdx, %r13              /* flat */
    mov     %rcx, %rbx              /* qm */
    mov     %r8,  %r12              /* qp */

    xor     %r11, %r11              /* i = 0 */

.Lcell_loop:
    /* base pointer for s0 of this cell: q + 7*i*8 = q + 56*i */
    mov     %r11, %rax
    imul    $56, %rax, %rax
    lea     (%r14,%rax), %r9        /* &q[7*i] -> s0 of var 0 */

    /* output pointers for this cell: qm + 56*i, qp + 56*i */
    lea     (%rbx,%rax), %r10       /* qm cell */
    mov     %rax, %rsi
    add     %r12, %rsi              /* qp cell  (rsi reused) */
    mov     %rsi, -88(%rbp)

    /* flat[i] */
    movsd   (%r13,%r11,8), %xmm15   /* f */
    movsd   .LCone(%rip), %xmm14
    subsd   %xmm15, %xmm14          /* 1 - f */

    xor     %rcx, %rcx              /* v = 0 */

.Lvar_loop:
    /* load s0..s4 : offsets v*8 + k*56 */
    movsd   0(%r9,%rcx,8), %xmm0    /* s0 */
    movsd   56(%r9,%rcx,8), %xmm1   /* s1 */
    movsd   112(%r9,%rcx,8), %xmm2  /* s2 */
    movsd   168(%r9,%rcx,8), %xmm3  /* s3 */
    movsd   224(%r9,%rcx,8), %xmm4  /* s4 */

    /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6            /* 2 s1 */
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5            /* t = s0 - 2s1 + s2 */
    mulsd   %xmm5, %xmm5
    mulsd   .LC13_12(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .LCfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .LCthree(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* s0 - 4s1 + 3s2 */
    mulsd   %xmm6, %xmm6
    mulsd   .LC0_25(%rip), %xmm6
    addsd   %xmm6, %xmm5            /* xmm5 = b1 */

    /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    movsd   %xmm1, %xmm6
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC13_12(%rip), %xmm6

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC0_25(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* xmm6 = b2 */

    /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
    movsd   %xmm2, %xmm7
    movsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC13_12(%rip), %xmm7

    movsd   %xmm2, %xmm8
    mulsd   .LCthree(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .LCfour(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8            /* 3s2 - 4s3 + s4 */
    mulsd   %xmm8, %xmm8
    mulsd   .LC0_25(%rip), %xmm8
    addsd   %xmm8, %xmm7            /* xmm7 = b3 */

    /* tau = |b1 - b3| */
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LCabs(%rip), %xmm8     /* xmm8 = tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd   .LC1e36(%rip), %xmm9
    movsd   .LCone(%rip), %xmm10

    addsd   %xmm9, %xmm5            /* b1 + eps */
    addsd   %xmm9, %xmm6
    addsd   %xmm9, %xmm7

    movsd   %xmm8, %xmm11
    divsd   %xmm5, %xmm11
    addsd   %xmm10, %xmm11          /* c1 */
    movsd   %xmm8, %xmm12
    divsd   %xmm6, %xmm12
    addsd   %xmm10, %xmm12          /* c2 */
    movsd   %xmm8, %xmm13
    divsd   %xmm7, %xmm13
    addsd   %xmm10, %xmm13          /* c3 */

    /* ---------- right face ---------- */
    /* weights 0.1 c1, 0.6 c2, 0.3 c3 */
    movsd   %xmm11, %xmm5
    mulsd   .LC0_1(%rip), %xmm5     /* w1 */
    movsd   %xmm12, %xmm6
    mulsd   .LC0_6(%rip), %xmm6     /* w2 */
    movsd   %xmm13, %xmm7
    mulsd   .LC0_3(%rip), %xmm7     /* w3 */

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8            /* sum */

    /* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd   %xmm0, %xmm9
    mulsd   .LCtwo(%rip), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   .LCseven(%rip), %xmm10
    subsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   .LCeleven(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm5, %xmm9            /* w1 * 6*p1 */

    /* p2 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd   %xmm2, %xmm10
    mulsd   .LCfive(%rip), %xmm10
    subsd   %xmm1, %xmm10
    movsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9

    /* p3 = (2 s2 + 5 s3 - s4)/6 */
    movsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .LCfive(%rip), %xmm11
    addsd   %xmm11, %xmm10
    subsd   %xmm4, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9

    divsd   %xmm8, %xmm9
    mulsd   .LCsixth(%rip), %xmm9   /* xmm9 = right face value */

    /* ---------- left face ---------- */
    /* weights 0.3 c1, 0.6 c2, 0.1 c3 */
    movsd   %xmm11, %xmm11          /* (no-op placeholder) */
    movsd   %xmm12, %xmm6
    mulsd   .LC0_6(%rip), %xmm6     /* w2 */
    /* recompute c1, c3 scaled: need c1 and c3 again */
    movsd   %xmm5, %xmm10           /* 0.1*c1 */
    mulsd   .LCthree(%rip), %xmm10   /* 0.3*c1 */
    movsd   %xmm7, %xmm11           /* 0.3*c3 */
    mulsd   .LCsixth(%rip), %xmm11
    addsd   %xmm11, %xmm11           /* (0.3/6)*2 = 0.1*c3 */

    movsd   %xmm10, %xmm5           /* w1 = 0.3 c1 */
    movsd   %xmm11, %xmm7           /* w3 = 0.1 c3 */

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8            /* sum */

    /* p1 = (-s0 + 5 s1 + 2 s2)/6 */
    movsd   %xmm1, %xmm10
    mulsd   .LCfive(%rip), %xmm10
    subsd   %xmm0, %xmm10
    movsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, %xmm12          /* accumulator (c2 no longer needed) */

    /* p2 = (2 s1 + 5 s2 - s3)/6 */
    movsd   %xmm1, %xmm10
    addsd   %xmm10, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   .LCfive(%rip), %xmm11
    addsd   %xmm11, %xmm10
    subsd   %xmm3, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm12

    /* p3 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd   %xmm2, %xmm10
    mulsd   .LCeleven(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .LCseven(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm12

    divsd   %xmm8, %xmm12
    mulsd   .LCsixth(%rip), %xmm12  /* xmm12 = left face value */

    /* ---------- flattening ---------- */
    /* face = f*face + (1-f)*s2 */
    movsd   %xmm2, %xmm10
    mulsd   %xmm14, %xmm10          /* (1-f)*s2 */

    mulsd   %xmm15, %xmm9
    addsd   %xmm10, %xmm9           /* right */
    mulsd   %xmm15, %xmm12
    addsd   %xmm10, %xmm12          /* left */

    /* ---------- monotonicity check ---------- */
    /* (right - s2)*(s2 - left) <= 0  ->  both = s2 */
    movsd   %xmm9, %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm12, %xmm6
    mulsd   %xmm6, %xmm5

    xorpd   %xmm7, %xmm7
    cmpsd   $2, %xmm7, %xmm5        /* mask = (prod <= 0) ? all1 : 0  */
    /* NOTE: cmpsd $2 computes xmm5 <= xmm7, i.e. prod <= 0 */

    /* blend: result = mask ? s2 : value */
    movsd   %xmm5, %xmm6
    andpd   %xmm2, %xmm6            /* mask & s2 */
    movsd   %xmm5, %xmm7
    andnpd  %xmm9, %xmm7            /* ~mask & right */
    orpd    %xmm6, %xmm7            /* right final */

    movsd   %xmm5, %xmm8
    andnpd  %xmm12, %xmm8
    orpd    %xmm6, %xmm8            /* left final */

    /* store: qm = left face, qp = right face */
    movsd   %xmm8, (%r10,%rcx,8)
    mov     -88(%rbp), %rax
    movsd   %xmm7, (%rax,%rcx,8)

    inc     %rcx
    cmp     $7, %rcx
    jl      .Lvar_loop

    /* ---------- floors ---------- */
    mov     -88(%rbp), %rax         /* qp cell */
    movsd   -72(%rbp), %xmm0        /* smalldens */
    movsd   -80(%rbp), %xmm1        /* smallpres */

    movsd   0(%r10), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%r10)
    movsd   32(%r10), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r10)

    movsd   0(%rax), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, 0(%rax)
    movsd   32(%rax), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rax)

    inc     %r11
    cmp     %r15, %r11
    jl      .Lcell_loop

.Ldone:
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spark_weno, .-spark_weno
    .section .note.GNU-stack,"",@progbits

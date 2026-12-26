/* call-id: 351216 */
/* void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)
   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
   rcx = qm, r8 = qp
*/

        .text
        .globl  spark_weno
        .type   spark_weno, @function

spark_weno:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp               /* scratch area, does not clobber saves */

        test    %rdi, %rdi
        jle     .Ldone

        /* Save scalars into the freshly allocated scratch area */
        movsd   %xmm0, 0(%rsp)          /* smalldens */
        movsd   %xmm1, 8(%rsp)          /* smallpres */

        mov     %rdi, %r9               /* n */
        mov     %rsi, %r10              /* q base (points at cell -2) */
        mov     %rdx, %r11              /* flat */
        /* rcx = qm, r8 = qp */

        xor     %rbx, %rbx              /* i = 0 */

.Lcell_loop:
        /* f = flat[i] */
        movsd   (%r11,%rbx,8), %xmm15   /* f */

        /* base pointer for cell i-2 variable 0: q + 7*i*8 */
        mov     %rbx, %rax
        imul    $56, %rax, %rax         /* 7*8*i */
        lea     (%r10,%rax), %r12       /* &q[7*i] == variable 0 of cell i-2 */

        /* output base: 7*i*8 */
        lea     (%rcx,%rax), %r13       /* &qm[7*i] */
        lea     (%r8,%rax), %r14        /* &qp[7*i] */

        xor     %r15, %r15              /* v = 0 */

.Lvar_loop:
        /* Load s0..s4: stride 56 bytes */
        movsd   (%r12,%r15,8), %xmm0            /* s0 */
        movsd   56(%r12,%r15,8), %xmm1          /* s1 */
        movsd   112(%r12,%r15,8), %xmm2         /* s2 */
        movsd   168(%r12,%r15,8), %xmm3         /* s3 */
        movsd   224(%r12,%r15,8), %xmm4         /* s4 */

        /* ---- b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 ---- */
        movapd  %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6                    /* 2*s1 */
        subsd   %xmm6, %xmm5                    /* s0-2*s1 */
        addsd   %xmm2, %xmm5                    /* +s2 */
        mulsd   %xmm5, %xmm5                    /* ^2 */
        mulsd   .LC_13_12(%rip), %xmm5

        movapd  %xmm0, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .LC_4(%rip), %xmm7
        subsd   %xmm7, %xmm6                    /* s0-4*s1 */
        movapd  %xmm2, %xmm7
        mulsd   .LC_3(%rip), %xmm7
        addsd   %xmm7, %xmm6                    /* +3*s2 */
        mulsd   %xmm6, %xmm6
        mulsd   .LC_0_25(%rip), %xmm6
        addsd   %xmm6, %xmm5                    /* xmm5 = b1 */

        /* ---- b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
        movapd  %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6

        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_0_25(%rip), %xmm7
        addsd   %xmm7, %xmm6                    /* xmm6 = b2 */

        /* ---- b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 ---- */
        movapd  %xmm2, %xmm7
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_13_12(%rip), %xmm7

        movapd  %xmm2, %xmm8
        mulsd   .LC_3(%rip), %xmm8
        movapd  %xmm3, %xmm9
        mulsd   .LC_4(%rip), %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_0_25(%rip), %xmm8
        addsd   %xmm8, %xmm7                    /* xmm7 = b3 */

        /* tau = |b1 - b3| */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .LC_ABS(%rip), %xmm8            /* tau */

        /* ck = 1 + tau/(bk+1e-36) */
        movsd   .LC_EPS(%rip), %xmm9

        movapd  %xmm5, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm5
        divsd   %xmm10, %xmm5
        addsd   .LC_1(%rip), %xmm5              /* c1 */

        movapd  %xmm6, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm6
        divsd   %xmm10, %xmm6
        addsd   .LC_1(%rip), %xmm6              /* c2 */

        movapd  %xmm7, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm7
        divsd   %xmm10, %xmm7
        addsd   .LC_1(%rip), %xmm7              /* c3 */

        /* ================= right face ================= */
        /* a1 = 0.1*c1, a2 = 0.6*c2, a3 = 0.3*c3 */
        movapd  %xmm5, %xmm8
        mulsd   .LC_0_1(%rip), %xmm8            /* a1 */
        movapd  %xmm6, %xmm9
        mulsd   .LC_0_6(%rip), %xmm9            /* a2 */
        movapd  %xmm7, %xmm10
        mulsd   .LC_0_3(%rip), %xmm10           /* a3 */

        movapd  %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        addsd   %xmm10, %xmm11                  /* sum */
        divsd   %xmm11, %xmm8                   /* w1 */
        divsd   %xmm11, %xmm9                   /* w2 */
        divsd   %xmm11, %xmm10                  /* w3 */

        /* p1 = (2*s0 - 7*s1 + 11*s2)/6 */
        movapd  %xmm0, %xmm11
        addsd   %xmm11, %xmm11                  /* 2*s0 */
        movapd  %xmm1, %xmm12
        mulsd   .LC_7(%rip), %xmm12
        subsd   %xmm12, %xmm11
        movapd  %xmm2, %xmm12
        mulsd   .LC_11(%rip), %xmm12
        addsd   %xmm12, %xmm11
        mulsd   .LC_1_6(%rip), %xmm11
        mulsd   %xmm8, %xmm11                   /* w1*p1 */

        /* p2 = (-s1 + 5*s2 + 2*s3)/6 */
        movapd  %xmm2, %xmm12
        mulsd   .LC_5(%rip), %xmm12
        subsd   %xmm1, %xmm12
        movapd  %xmm3, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   .LC_1_6(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        addsd   %xmm12, %xmm11

        /* p3 = (2*s2 + 5*s3 - s4)/6 */
        movapd  %xmm2, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .LC_5(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        mulsd   .LC_1_6(%rip), %xmm12
        mulsd   %xmm10, %xmm12
        addsd   %xmm12, %xmm11                  /* xmm11 = r (raw) */

        /* ================= left face ================= */
        /* a1 = 0.3*c1, a2 = 0.6*c2, a3 = 0.1*c3 */
        movapd  %xmm5, %xmm8
        mulsd   .LC_0_3(%rip), %xmm8
        movapd  %xmm6, %xmm9
        mulsd   .LC_0_6(%rip), %xmm9
        movapd  %xmm7, %xmm10
        mulsd   .LC_0_1(%rip), %xmm10

        movapd  %xmm8, %xmm12
        addsd   %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        divsd   %xmm12, %xmm8                   /* w1 */
        divsd   %xmm12, %xmm9                   /* w2 */
        divsd   %xmm12, %xmm10                  /* w3 */

        /* m1 = (-s0 + 5*s1 + 2*s2)/6 */
        movapd  %xmm1, %xmm12
        mulsd   .LC_5(%rip), %xmm12
        subsd   %xmm0, %xmm12
        movapd  %xmm2, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   .LC_1_6(%rip), %xmm12
        mulsd   %xmm8, %xmm12                   /* w1*m1 */

        /* m2 = (2*s1 + 5*s2 - s3)/6 */
        movapd  %xmm1, %xmm13
        addsd   %xmm13, %xmm13
        movapd  %xmm2, %xmm14
        mulsd   .LC_5(%rip), %xmm14
        addsd   %xmm14, %xmm13
        subsd   %xmm3, %xmm13
        mulsd   .LC_1_6(%rip), %xmm13
        mulsd   %xmm9, %xmm13
        addsd   %xmm13, %xmm12

        /* m3 = (11*s2 - 7*s3 + 2*s4)/6 */
        movapd  %xmm2, %xmm13
        mulsd   .LC_11(%rip), %xmm13
        movapd  %xmm3, %xmm14
        mulsd   .LC_7(%rip), %xmm14
        subsd   %xmm14, %xmm13
        movapd  %xmm4, %xmm14
        addsd   %xmm14, %xmm14
        addsd   %xmm14, %xmm13
        mulsd   .LC_1_6(%rip), %xmm13
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm12                  /* xmm12 = l (raw) */

        /* flatten: r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 */
        movsd   .LC_1(%rip), %xmm13
        subsd   %xmm15, %xmm13                  /* 1-f */
        movapd  %xmm2, %xmm14
        mulsd   %xmm13, %xmm14                  /* (1-f)*s2 */

        mulsd   %xmm15, %xmm11
        addsd   %xmm14, %xmm11                  /* r */
        mulsd   %xmm15, %xmm12
        addsd   %xmm14, %xmm12                  /* l */

        /* if (r - s2)*(s2 - l) <= 0 : r = l = s2 */
        movapd  %xmm11, %xmm13
        subsd   %xmm2, %xmm13                   /* r - s2 */
        movapd  %xmm2, %xmm14
        subsd   %xmm12, %xmm14                  /* s2 - l */
        mulsd   %xmm14, %xmm13

        xorpd   %xmm14, %xmm14
        comisd  %xmm13, %xmm14                  /* 0 vs prod */
        /* jump if 0 >= prod  i.e. prod <= 0 ; also unordered -> take it */
        jae     .Lclamp
        jp      .Lclamp
        jmp     .Lstore
.Lclamp:
        movapd  %xmm2, %xmm11
        movapd  %xmm2, %xmm12
.Lstore:
        movsd   %xmm11, (%r14,%r15,8)           /* qp */
        movsd   %xmm12, (%r13,%r15,8)           /* qm */

        inc     %r15
        cmp     $7, %r15
        jl      .Lvar_loop

        /* floors: density (v=0) >= smalldens, pressure (v=4) >= smallpres */
        movsd   0(%rsp), %xmm0
        movsd   (%r13), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r13)
        movsd   (%r14), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, (%r14)

        movsd   8(%rsp), %xmm0
        movsd   32(%r13), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r13)
        movsd   32(%r14), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%r14)

        inc     %rbx
        cmp     %r9, %rbx
        jl      .Lcell_loop

.Ldone:
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.LC_ABS:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LC_13_12:
        .double 1.0833333333333333333333333333333333
.LC_0_25:
        .double 0.25
.LC_1:
        .double 1.0
.LC_3:
        .double 3.0
.LC_4:
        .double 4.0
.LC_5:
        .double 5.0
.LC_7:
        .double 7.0
.LC_11:
        .double 11.0
.LC_1_6:
        .double 0.16666666666666666666666666666666667
.LC_0_1:
        .double 0.1
.LC_0_3:
        .double 0.3
.LC_0_6:
        .double 0.6
.LC_EPS:
        .double 1e-36

        .section .note.GNU-stack,"",@progbits

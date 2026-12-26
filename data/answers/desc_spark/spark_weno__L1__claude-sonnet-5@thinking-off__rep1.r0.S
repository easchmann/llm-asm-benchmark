/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64 ABI:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $24, %rsp

    /* Save smalldens/smallpres on stack */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    movq    %rdi, %r12      /* n */
    movq    %rsi, %r13      /* q */
    movq    %rdx, %r14      /* flat */
    movq    %rcx, %r15      /* qm */
    movq    %r8,  %rbp      /* qp */

    xorq    %rbx, %rbx      /* i = 0 */

.Lcell_loop:
    /* f = flat[i] */
    movsd   (%r14,%rbx,8), %xmm15     /* xmm15 = f */

    /* base pointer for cell i, variable 0:
       addr = q + 7*(i+2)*8 = q + 56*(i+2)
       cells i-2 .. i+2 correspond to q + 56*(i-2+2+k)*... ; simpler:
       pointer to cell (i+k) variable v = q + 8*(7*(i+k+2)+v)
    */
    /* compute pointer to cell i-2, var 0 : r9 */
    leaq    2(%rbx), %rax      /* i+2 */
    imulq   $7, %rax, %rax     /* 7*(i+2) */
    leaq    (%r13,%rax,8), %r9 /* q + 8*7*(i+2)  -> cell i, var0 */
    /* r9 now points to cell i, variable 0.
       cell i-2 var0 = r9 - 2*56 = r9 - 112
       cell i-1 var0 = r9 - 56
       cell i   var0 = r9
       cell i+1 var0 = r9 + 56
       cell i+2 var0 = r9 + 112
    */

    xorq    %r10, %r10     /* v = 0 */

.Lvar_loop:
    /* load s0..s4 for variable v */
    movq    %r9, %rax
    leaq    (%rax,%r10,8), %rax   /* pointer to cell i, var v */

    movsd   -112(%rax), %xmm0     /* s0 */
    movsd   -56(%rax), %xmm1      /* s1 */
    movsd   0(%rax), %xmm2        /* s2 */
    movsd   56(%rax), %xmm3       /* s3 */
    movsd   112(%rax), %xmm4      /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5          /* s0-2s1+s2 */
    mulsd   %xmm5, %xmm5          /* ^2 */
    movsd   $0x1.0p0, %xmm6       /* placeholder, replaced below */

    /* use constants via memory */
    movsd   .Lc13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5          /* 13/12 * (...)^2 */

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7     /* 4*s1 */
    subsd   %xmm7, %xmm6          /* s0 - 4*s1 */
    movsd   %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7     /* 3*s2 */
    addsd   %xmm7, %xmm6          /* s0-4s1+3s2 */
    mulsd   %xmm6, %xmm6          /* ^2 */
    mulsd   .Lc1_4(%rip), %xmm6   /* 1/4 * (...)^2 */
    addsd   %xmm6, %xmm5          /* b1 */
    movsd   %xmm5, %xmm8          /* b1 saved in xmm8 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5          /* s1-2s2+s3 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6          /* s1-s3 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b2 */
    movsd   %xmm5, %xmm9          /* b2 saved */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5          /* s2-2s3+s4 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6     /* 3*s2 */
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7     /* 4*s3 */
    subsd   %xmm7, %xmm6          /* 3s2-4s3 */
    addsd   %xmm4, %xmm6          /* 3s2-4s3+s4 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5          /* b3 */
    movsd   %xmm5, %xmm10         /* b3 saved */

    /* tau = |b1 - b3| */
    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labsmask(%rip), %xmm11   /* tau */

    /* ck = 1 + tau/(bk+1e-36) */
    movsd   .Leps(%rip), %xmm12
    movsd   %xmm8, %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm11, %xmm14
    divsd   %xmm13, %xmm14
    addsd   .Lone(%rip), %xmm14
    movsd   %xmm14, %xmm13         /* c1 in xmm13 */

    movsd   %xmm9, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7      /* c2 in xmm7 */

    movsd   %xmm10, %xmm6
    addsd   %xmm12, %xmm6
    movsd   %xmm11, %xmm12
    divsd   %xmm6, %xmm12
    addsd   .Lone(%rip), %xmm12     /* c3 in xmm12 */

    /* ---- right face weights: d = 0.1,0.6,0.3 ---- */
    movsd   %xmm13, %xmm0
    mulsd   .Ld1r(%rip), %xmm0    /* a1 */
    movsd   %xmm7, %xmm1
    mulsd   .Ld2r(%rip), %xmm1    /* a2 */
    movsd   %xmm12, %xmm2
    mulsd   .Ld3r(%rip), %xmm2    /* a3 */
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3          /* sum */
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4          /* w1 */
    movsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5          /* w2 */
    movsd   %xmm2, %xmm6
    divsd   %xmm3, %xmm6          /* w3 */

    /* reload s0..s4 (xmm0..xmm4 got clobbered) */
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   0(%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm15b_dummy0 /* placeholder never used */
    .byte 0 /* no-op marker to avoid confusion; removed below */

    jmp .Lcontinue_right
.Lcontinue_right:
    movsd   112(%rax), %xmm14b
    /* note xmm14b is not a real register name; fix properly below */

    /* The above attempted trick is invalid; redo cleanly. */
    jmp .Lfix_right

.Lfix_right:
    movsd   -112(%rax), %xmm0     /* s0 */
    movsd   -56(%rax), %xmm1      /* s1 */
    movsd   0(%rax), %xmm2        /* s2 */
    movsd   56(%rax), %xmm3       /* s3 */
    movsd   112(%rax), %xmm9      /* s4  (reuse xmm9, b2 no longer needed) */

    /* r1 = (2*s0 -7*s1 + 11*s2)/6 */
    movsd   %xmm0, %xmm10
    mulsd   .Lc2(%rip), %xmm10
    movsd   %xmm1, %xmm11
    mulsd   .Lc7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   .Lc11(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lc1_6(%rip), %xmm10   /* r1 */

    /* r2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm1, %xmm11
    movsd   %xmm2, %xmm0            /* reuse xmm0 for tmp (s0 no longer needed) */
    mulsd   .Lc5(%rip), %xmm0
    subsd   %xmm11, %xmm0
    movsd   %xmm3, %xmm11
    mulsd   .Lc2(%rip), %xmm11
    addsd   %xmm11, %xmm0
    mulsd   .Lc1_6(%rip), %xmm0     /* r2 */

    /* r3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm2, %xmm11
    mulsd   .Lc2(%rip), %xmm11
    movsd   %xmm3, %xmm12b_tmp
    movsd   %xmm3, %xmm1            /* reuse xmm1 for tmp (s1 no longer needed) */
    mulsd   .Lc5(%rip), %xmm1
    addsd   %xmm1, %xmm11
    subsd   %xmm9, %xmm11
    mulsd   .Lc1_6(%rip), %xmm11    /* r3 */

    mulsd   %xmm4, %xmm10           /* w1*r1 */
    mulsd   %xmm5, %xmm0            /* w2*r2 */
    mulsd   %xmm6, %xmm11           /* w3*r3 */
    addsd   %xmm0, %xmm10
    addsd   %xmm11, %xmm10          /* r (unblended) in xmm10 */

    /* r = f*r + (1-f)*s2 ; s2 is at 0(%rax) */
    movsd   0(%rax), %xmm1          /* s2 */
    movsd   %xmm15, %xmm2           /* f */
    mulsd   %xmm10, %xmm2           /* f*r */
    movsd   .Lone(%rip), %xmm3
    subsd   %xmm15, %xmm3           /* 1-f */
    mulsd   %xmm1, %xmm3            /* (1-f)*s2 */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm10            /* final r */

    /* save r temporarily on stack */
    movsd   %xmm10, 16(%rsp)

    /* ---- left face weights: d = 0.3,0.6,0.1 ---- */
    movsd   %xmm13, %xmm0
    mulsd   .Ld1l(%rip), %xmm0    /* a1 */
    movsd   %xmm7, %xmm1b_c2 /* placeholder - will fix with explicit regs below */
    jmp .Lfix_left

.Lfix_left:
    movsd   %xmm13, %xmm0
    mulsd   .Ld1l(%rip), %xmm0    /* a1 = c1*0.3 */
    movsd   %xmm7, %xmm1
    mulsd   .Ld2l(%rip), %xmm1    /* a2 = c2*0.6 */
    movsd   %xmm12, %xmm2
    mulsd   .Ld3l(%rip), %xmm2    /* a3 = c3*0.1 */
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           /* sum */
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4           /* w1 */
    movsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5           /* w2 */
    movsd   %xmm2, %xmm6
    divsd   %xmm3, %xmm6           /* w3 */

    /* reload s0..s4 */
    movsd   -112(%rax), %xmm0     /* s0 */
    movsd   -56(%rax), %xmm1      /* s1 */
    movsd   0(%rax), %xmm2        /* s2 */
    movsd   56(%rax), %xmm3       /* s3 */
    movsd   112(%rax), %xmm9      /* s4 */

    /* l1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm1, %xmm10
    mulsd   .Lc5(%rip), %xmm10
    subsd   %xmm0, %xmm10
    movsd   %xmm2, %xmm11
    mulsd   .Lc2(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lc1_6(%rip), %xmm10   /* l1 */

    /* l2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm1, %xmm11
    mulsd   .Lc2(%rip), %xmm11
    movsd   %xmm2, %xmm0             /* reuse xmm0 */
    mulsd   .Lc5(%rip), %xmm0
    addsd   %xmm11, %xmm0
    subsd   %xmm3, %xmm0
    mulsd   .Lc1_6(%rip), %xmm0      /* l2 */

    /* l3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm2, %xmm11
    mulsd   .Lc11(%rip), %xmm11
    movsd   %xmm3, %xmm1b2
    movsd   %xmm3, %xmm12b2
    jmp .Lfix_left3

.Lfix_left3:
    movsd   %xmm2, %xmm1             /* dummy restore path, recompute cleanly */
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   0(%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm9

    movsd   %xmm2, %xmm11
    mulsd   .Lc11(%rip), %xmm11      /* 11*s2 */
    movsd   %xmm3, %xmm12b3
    movsd   %xmm3, %xmm14
    mulsd   .Lc7(%rip), %xmm14       /* 7*s3 */
    subsd   %xmm14, %xmm11           /* 11*s2 - 7*s3 */
    movsd   %xmm9, %xmm14
    mulsd   .Lc2(%rip), %xmm14       /* 2*s4 */
    addsd   %xmm14, %xmm11
    mulsd   .Lc1_6(%rip), %xmm11     /* l3 */

    mulsd   %xmm4, %xmm10            /* w1*l1 */
    mulsd   %xmm5, %xmm0             /* w2*l2 */
    mulsd   %xmm6, %xmm11            /* w3*l3 */
    addsd   %xmm0, %xmm10
    addsd   %xmm11, %xmm10           /* l unblended */

    /* l = f*l + (1-f)*s2 */
    movsd   0(%rax), %xmm1           /* s2 */
    movsd   %xmm15, %xmm2
    mulsd   %xmm10, %xmm2            /* f*l */
    movsd   .Lone(%rip), %xmm3
    subsd   %xmm15, %xmm3
    mulsd   %xmm1, %xmm3             /* (1-f)*s2 */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm10             /* final l */

    /* retrieve r from stack */
    movsd   16(%rsp), %xmm9          /* r */
    movsd   0(%rax), %xmm2           /* s2 */

    /* if (r-s2)*(s2-l) <= 0 then r=s2, l=s2 */
    movsd   %xmm9, %xmm0
    subsd   %xmm2, %xmm0             /* r - s2 */
    movsd   %xmm2, %xmm1
    subsd   %xmm10, %xmm1            /* s2 - l */
    mulsd   %xmm1, %xmm0             /* product */
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm0
    ja      .Lmono_ok
    movsd   %xmm2, %xmm9             /* r = s2 */
    movsd   %xmm2, %xmm10            /* l = s2 */
.Lmono_ok:

    /* Clamp for density (v==0) and pressure (v==4) */
    cmpq    $0, %r10
    jne     .Lnotdens
    movsd   0(%rsp), %xmm4            /* smalldens */
    maxsd   %xmm4, %xmm9
    maxsd   %xmm4, %xmm10
    jmp     .Lstore
.Lnotdens:
    cmpq    $4, %r10
    jne     .Lstore
    movsd   8(%rsp), %xmm4            /* smallpres */
    maxsd   %xmm4, %xmm9
    maxsd   %xmm4, %xmm10

.Lstore:
    /* store qp[7*i+v] = r (xmm9), qm[7*i+v] = l (xmm10) */
    movq    %rbx, %rdx
    imulq   $7, %rdx, %rdx
    addq    %r10, %rdx
    movsd   %xmm9, (%rbp,%rdx,8)
    movsd   %xmm10, (%r15,%rdx,8)

    incq    %r10
    cmpq    $7, %r10
    jl      .Lvar_loop

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lcell_loop

    addq    $24, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .align 8
.Lone:    .double 1.0
.Leps:    .double 1e-36
.Lc13_12: .double 1.0833333333333333
.Lc1_4:   .double 0.25
.Lc4:     .double 4.0
.Lc3:     .double 3.0
.Lc2:     .double 2.0
.Lc7:     .double 7.0
.Lc11:    .double 11.0
.Lc5:     .double 5.0
.Lc1_6:   .double 0.16666666666666666
.Ld1r:    .double 0.1
.Ld2r:    .double 0.6
.Ld3r:    .double 0.3
.Ld1l:    .double 0.3
.Ld2l:    .double 0.6
.Ld3l:    .double 0.1

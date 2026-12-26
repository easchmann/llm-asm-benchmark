/*  spark_weno.S
 *
 *  void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp);
 *
 *  WENO-Z reconstruction of the 7 primitive variables of a cell-centred
 *  Euler state.  GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 *  Arguments:
 *      %rdi = n,  %rsi = q,  %rdx = flat,  %rcx = qm,  %r8  = qp,
 *      %xmm0 = smalldens, %xmm1 = smallpres.
 *
 *  q holds n+4 cells (indices -2 .. n+1), 7 doubles per cell.
 *  Byte address of (cell c, var v) = q + 56*c + 112 + 8*v.
 *
 *  Register usage:
 *      %rbp  q base, %rbx flat base, %r12 qm base, %r13 qp base,
 *      %r14 k = 7*i+v (double index), %r15 i,  %rcx cell counter,
 *      %rax variable number 0..6.
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .p2align 4
spark_weno:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        testq   %rdi, %rdi
        jle     .Lleave

        movsd   %xmm0, 0(%rsp)          /* smalldens          */
        movsd   %xmm1, 8(%rsp)          /* smallpres          */
        movq    %rdi, 16(%rsp)          /* n                  */

        movq    %rsi, %rbp              /* q                  */
        movq    %rdx, %rbx              /* flat               */
        movq    %rcx, %r12              /* qm                 */
        movq    %r8,  %r13              /* qp                 */

        xorl    %eax, %eax              /* v = 0 .. 6         */
.Lvloop:
        movq    %rax, %r14              /* k = 7*i + v        */
        xorl    %r15d, %r15d            /* i = 0              */
        movq    16(%rsp), %rcx          /* cell counter       */

        .p2align 4
.Lcell:
        /* a = q[i-2], b = q[i-1], c = q[i], d = q[i+1], e = q[i+2] */
        movsd   (%rbp,%r14,8),    %xmm0
        movsd   56(%rbp,%r14,8),  %xmm1
        movsd   112(%rbp,%r14,8), %xmm2
        movsd   168(%rbp,%r14,8), %xmm3
        movsd   224(%rbp,%r14,8), %xmm4

        /* ---- beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 ---- */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5            /* 2b              */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6            /* a-2b            */
        addsd   %xmm2, %xmm6            /* a-2b+c          */
        mulsd   %xmm6, %xmm6            /* x^2             */

        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm5            /* 4b              */
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7            /* a-4b            */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5            /* 3c              */
        addsd   %xmm5, %xmm7            /* a-4b+3c         */
        mulsd   %xmm7, %xmm7            /* y^2             */

        mulsd   .L13o12(%rip), %xmm6
        mulsd   .L1o4(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, %xmm12           /* beta1           */

        /* ---- beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 ---- */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5            /* 2c              */
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6            /* b-2c            */
        addsd   %xmm3, %xmm6            /* b-2c+d          */
        mulsd   %xmm6, %xmm6

        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5            /* b-d             */
        mulsd   %xmm5, %xmm5

        mulsd   .L13o12(%rip), %xmm6
        mulsd   .L1o4(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, %xmm13           /* beta2           */

        /* ---- beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 ---- */
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5            /* 2d              */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6            /* c-2d            */
        addsd   %xmm4, %xmm6            /* c-2d+e          */
        mulsd   %xmm6, %xmm6

        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        addsd   %xmm2, %xmm5            /* 3c              */
        movsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm7            /* 4d              */
        subsd   %xmm7, %xmm5            /* 3c-4d           */
        addsd   %xmm4, %xmm5            /* 3c-4d+e         */
        mulsd   %xmm5, %xmm5

        mulsd   .L13o12(%rip), %xmm6
        mulsd   .L1o4(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, %xmm14           /* beta3           */

        /* ---- tau5 = |beta1 - beta3| ---- */
        movsd   %xmm12, %xmm15
        subsd   %xmm14, %xmm15
        movsd   .Labsm(%rip), %xmm5
        andpd   %xmm5, %xmm15           /* tau5            */

        /* ---- right-face candidates ---- */
        /* P1 = (1/3)a - (7/6)b + (11/6)c */
        movsd   %xmm0, %xmm5
        mulsd   .L1o3(%rip), %xmm5
        movsd   %xmm1, %xmm6
        mulsd   .L7o6(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm6
        mulsd   .L11o6(%rip), %xmm6
        addsd   %xmm6, %xmm5            /* P1              */

        /* P2 = -(1/6)b + (5/6)c + (1/3)d */
        movsd   %xmm2, %xmm6
        mulsd   .L5o6(%rip), %xmm6
        movsd   %xmm1, %xmm7
        mulsd   .L1o6(%rip), %xmm7
        subsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   .L1o3(%rip), %xmm7
        addsd   %xmm7, %xmm6            /* P2              */

        /* P3 = (1/3)c + (5/6)d - (1/6)e */
        movsd   %xmm2, %xmm7
        mulsd   .L1o3(%rip), %xmm7
        movsd   %xmm3, %xmm8
        mulsd   .L5o6(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm4, %xmm8
        mulsd   .L1o6(%rip), %xmm8
        subsd   %xmm8, %xmm7            /* P3              */

        /* ---- left-face candidates ---- */
        /* M1 = -(1/6)a + (5/6)b + (1/3)c */
        movsd   %xmm1, %xmm8
        mulsd   .L5o6(%rip), %xmm8
        movsd   %xmm0, %xmm9
        mulsd   .L1o6(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   .L1o3(%rip), %xmm9
        addsd   %xmm9, %xmm8            /* M1              */

        /* M2 = (1/3)b + (5/6)c - (1/6)d */
        movsd   %xmm1, %xmm9
        mulsd   .L1o3(%rip), %xmm9
        movsd   %xmm2, %xmm10
        mulsd   .L5o6(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   .L1o6(%rip), %xmm10
        subsd   %xmm10, %xmm9           /* M2              */

        /* M3 = (11/6)c - (7/6)d + (1/3)e */
        movsd   %xmm2, %xmm10
        mulsd   .L11o6(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .L7o6(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        mulsd   .L1o3(%rip), %xmm11
        addsd   %xmm11, %xmm10          /* M3              */

        /* ---- t_k = 1 + tau5/(beta_k + eps) ---- */
        movsd   %xmm12, %xmm0
        addsd   .Leps(%rip), %xmm0
        movsd   %xmm15, %xmm3
        divsd   %xmm0, %xmm3
        addsd   .Lone(%rip), %xmm3      /* t1              */

        movsd   %xmm13, %xmm0
        addsd   .Leps(%rip), %xmm0
        movsd   %xmm15, %xmm4
        divsd   %xmm0, %xmm4
        addsd   .Lone(%rip), %xmm4      /* t2              */

        movsd   %xmm14, %xmm0
        addsd   .Leps(%rip), %xmm0
        movsd   %xmm15, %xmm11
        divsd   %xmm0, %xmm11
        addsd   .Lone(%rip), %xmm11     /* t3              */

        /* ---- u+ = f * sum_k omega+_k P_k + (1-f) * c ---- */
        movsd   %xmm3, %xmm0
        mulsd   .Lg01(%rip), %xmm0      /* 0.1 * t1        */
        movsd   %xmm4, %xmm1
        mulsd   .Lg06(%rip), %xmm1      /* 0.6 * t2        */
        movsd   %xmm11, %xmm12
        mulsd   .Lg03(%rip), %xmm12     /* 0.3 * t3        */

        movsd   %xmm0, %xmm13
        addsd   %xmm1, %xmm13
        addsd   %xmm12, %xmm13          /* alpha+_1..3 sum */

        divsd   %xmm13, %xmm0           /* omega+_1        */
        divsd   %xmm13, %xmm1           /* omega+_2        */
        divsd   %xmm13, %xmm12          /* omega+_3        */

        mulsd   %xmm5, %xmm0
        mulsd   %xmm6, %xmm1
        mulsd   %xmm7, %xmm12
        addsd   %xmm1, %xmm0
        addsd   %xmm12, %xmm0           /* sum_k w+_k P_k  */

        movsd   (%rbx,%r15,8), %xmm14   /* f = flat[i]     */
        movsd   .Lone(%rip), %xmm1
        subsd   %xmm14, %xmm1           /* 1 - f           */
        mulsd   %xmm2, %xmm1            /* (1-f)*c         */
        mulsd   %xmm14, %xmm0           /* f*sum           */
        addsd   %xmm1, %xmm0            /* u+              */
        movsd   %xmm0, %xmm15           /* save u+         */

        /* ---- u- = f * sum_k omega-_k M_k + (1-f) * c ---- */
        movsd   %xmm3, %xmm0
        mulsd   .Lg03(%rip), %xmm0      /* 0.3 * t1        */
        movsd   %xmm4, %xmm1
        mulsd   .Lg06(%rip), %xmm1      /* 0.6 * t2        */
        movsd   %xmm11, %xmm12
        mulsd   .Lg01(%rip), %xmm12     /* 0.1 * t3        */

        movsd   %xmm0, %xmm13
        addsd   %xmm1, %xmm13
        addsd   %xmm12, %xmm13          /* alpha-_1..3 sum */

        divsd   %xmm13, %xmm0
        divsd   %xmm13, %xmm1
        divsd   %xmm13, %xmm12

        mulsd   %xmm8, %xmm0
        mulsd   %xmm9, %xmm1
        mulsd   %xmm10, %xmm12
        addsd   %xmm1, %xmm0
        addsd   %xmm12, %xmm0           /* sum_k w-_k M_k  */

        movsd   .Lone(%rip), %xmm1
        subsd   %xmm14, %xmm1           /* 1 - f           */
        mulsd   %xmm2, %xmm1            /* (1-f)*c         */
        mulsd   %xmm14, %xmm0           /* f*sum           */
        addsd   %xmm1, %xmm0            /* u-              */

        /* ---- if (u+ - c)*(c - u-) <= 0 then u+ = u- = c ---- */
        movsd   %xmm15, %xmm1
        subsd   %xmm2, %xmm1            /* u+ - c          */
        movsd   %xmm2, %xmm3
        subsd   %xmm0, %xmm3            /* c - u-          */
        mulsd   %xmm3, %xmm1            /* product         */
        pxor    %xmm4, %xmm4            /* 0.0             */
        comisd  %xmm1, %xmm4            /* 0 ? product     */
        jc      .Lkeep                  /* product > 0     */
        movsd   %xmm2, %xmm15
        movsd   %xmm2, %xmm0
.Lkeep:
        /* ---- rho <- max(smalldens,rho), p <- max(smallpres,p) ---- */
        testl   %eax, %eax
        jz      .Lc0
        cmpl    $4, %eax
        jne     .Lstore
        maxsd   8(%rsp), %xmm15
        maxsd   8(%rsp), %xmm0
        jmp     .Lstore
.Lc0:
        maxsd   0(%rsp), %xmm15
        maxsd   0(%rsp), %xmm0
.Lstore:
        movsd   %xmm15, (%r13,%r14,8)   /* qp[7*i+v] = u+  */
        movsd   %xmm0,  (%r12,%r14,8)   /* qm[7*i+v] = u-  */

        /* ---- next cell ---- */
        addq    $7, %r14
        incq    %r15
        decq    %rcx
        jnz     .Lcell

        /* ---- next variable ---- */
        incq    %rax
        cmpl    $7, %eax
        jne     .Lvloop

.Lleave:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spark_weno, .-spark_weno


        .section .rodata
        .p2align 4
.L13o12:        .double 1.0833333333333333333333333333333333333333
.L1o4:          .double 0.25
.L1o3:          .double 0.3333333333333333333333333333333333333333
.L1o6:          .double 0.1666666666666666666666666666666666666667
.L5o6:          .double 0.8333333333333333333333333333333333333333
.L7o6:          .double 1.1666666666666666666666666666666666666667
.L11o6:         .double 1.8333333333333333333333333333333333333333
.Leps:          .double 1.0e-36
.Lone:          .double 1.0
.Lg01:          .double 0.1
.Lg03:          .double 0.3
.Lg06:          .double 0.6
.Labsm:         .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits

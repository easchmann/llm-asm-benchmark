        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        endbr64

        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          /* n */
        movsd   %xmm0, %xmm15       /* alpha */
        movsd   %xmm1, %xmm14       /* beta */
        movq    %rdx, %rax          /* A */
        movq    %rcx, %r13          /* u1 */
        movq    %r8,  %r14          /* v1 */
        movq    %r9,  %r15          /* u2 */

        movq    16(%rbp), %r8       /* v2 */
        movq    24(%rbp), %r9       /* w */
        movq    32(%rbp), %r10      /* x */
        movq    40(%rbp), %r11      /* y */
        movq    48(%rbp), %rdx      /* z */

        /* Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
        xorq    %rcx, %rcx          /* i */
.L1i:
        cmpq    %r12, %rcx
        jge     .L2start
        movsd   (%r13,%rcx,8), %xmm2  /* u1[i] */
        movsd   (%r15,%rcx,8), %xmm3  /* u2[i] */
        movq    %rcx, %rsi
        imulq   %r12, %rsi
        leaq    (%rax,%rsi,8), %rdi   /* row ptr */
        xorq    %rsi, %rsi            /* j */
.L1j:
        cmpq    %r12, %rsi
        jge     .L1next
        movsd   (%r14,%rsi,8), %xmm4  /* v1[j] */
        movsd   (%r8,%rsi,8), %xmm5   /* v2[j] */
        mulsd   %xmm2, %xmm4
        mulsd   %xmm3, %xmm5
        addsd   %xmm4, %xmm5
        addsd   %xmm5, (%rdi,%rsi,8)
        incq    %rsi
        jmp     .L1j
.L1next:
        incq    %rcx
        jmp     .L1i

.L2start:
        /* Step 2: x[j] += z[j] + beta * sum_i A[i][j] * y[i] */
        movq    %rdx, %rcx          /* z */
        xorq    %rsi, %rsi
.L2pref:
        cmpq    %r12, %rsi
        jge     .L2acc
        movsd   (%rcx,%rsi,8), %xmm2
        addsd   %xmm2, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L2pref

.L2acc:
        xorq    %r8, %r8            /* i (A row) */
.L2i:
        cmpq    %r12, %r8
        jge     .L3start
        movsd   (%r11,%r8,8), %xmm2 /* y[i] */
        mulsd   %xmm14, %xmm2       /* beta*y[i] */
        movq    %r8, %rsi
        imulq   %r12, %rsi
        leaq    (%rax,%rsi,8), %rdi /* A row ptr */
        xorq    %rsi, %rsi          /* j */
.L2j:
        cmpq    %r12, %rsi
        jge     .L2next
        movsd   %xmm2, %xmm3
        mulsd   (%rdi,%rsi,8), %xmm3
        addsd   %xmm3, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L2j
.L2next:
        incq    %r8
        jmp     .L2i

.L3start:
        /* Step 3: w[i] += alpha * sum_j A[i][j] * x[j] */
        movq    %r9, %rdx           /* w */
        xorq    %r8, %r8            /* i */
.L3i:
        cmpq    %r12, %r8
        jge     .Ldone
        movq    %r8, %rsi
        imulq   %r12, %rsi
        leaq    (%rax,%rsi,8), %rdi /* row ptr */
        xorpd   %xmm2, %xmm2
        xorq    %rsi, %rsi
.L3j:
        cmpq    %r12, %rsi
        jge     .L3fin
        movsd   (%rdi,%rsi,8), %xmm3
        mulsd   (%r10,%rsi,8), %xmm3
        addsd   %xmm3, %xmm2
        incq    %rsi
        jmp     .L3j
.L3fin:
        mulsd   %xmm15, %xmm2
        addsd   %xmm2, (%rdx,%r8,8)
        incq    %r8
        jmp     .L3i

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

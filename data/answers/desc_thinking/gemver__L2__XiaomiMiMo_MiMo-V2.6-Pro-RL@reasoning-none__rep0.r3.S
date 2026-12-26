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

        /* ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===== */
        xorq    %rcx, %rcx
.L1i:
        cmpq    %rdi, %rcx
        jge     .L2p
        movsd   (%r13,%rcx,8), %xmm2
        movsd   (%r15,%rcx,8), %xmm3
        movq    %rcx, %rdx
        imulq   %rdi, %rdx
        leaq    (%rax,%rdx,8), %rdx
        xorq    %rsi, %rsi
.L1j:
        cmpq    %rdi, %rsi
        jge     .L1n
        movsd   (%r14,%rsi,8), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%r8,%rsi,8), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm4, %xmm5
        movsd   (%rdx,%rsi,8), %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, (%rdx,%rsi,8)
        incq    %rsi
        jmp     .L1j
.L1n:

        incq    %rcx
        jmp     .L1i

.L2p:
        /* ===== Step 2a: x[j] += z[j] ===== */
        movq    48(%rbp), %r12
        xorq    %rsi, %rsi
.L2pl:
        cmpq    %rdi, %rsi
        jge     .L2a
        movsd   (%r12,%rsi,8), %xmm2
        movsd   (%r10,%rsi,8), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L2pl

.L2a:
        /* ===== Step 2b: x[j] += beta * sum_i A[i][j] * y[i] ===== */
        xorq    %rcx, %rcx
.L2i:
        cmpq    %rdi, %rcx
        jge     .L3init
        movsd   (%r11,%rcx,8), %xmm2
        mulsd   %xmm14, %xmm2
        movq    %rcx, %rdx
        imulq   %rdi, %rdx
        leaq    (%rax,%rdx,8), %rdx
        xorq    %rsi, %rsi
.L2j:
        cmpq    %rdi, %rsi
        jge     .L2n
        movsd   (%rdx,%rsi,8), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   (%r10,%rsi,8), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%r10,%rsi,8)
        incq    %rsi
        jmp     .L2j
.L2n:
        incq    %rcx
        jmp     .L2i

.L3init:
        /* ===== Step 3: w[i] += alpha * sum_j A[i][j] * x[j] ===== */
        xorq    %rcx, %rcx
.L3i:
        cmpq    %rdi, %rcx
        jge     .Ldone
        movq    %rcx, %rdx
        imulq   %rdi, %rdx
        leaq    (%rax,%rdx,8), %rdx
        xorpd   %xmm0, %xmm0
        xorq    %rsi, %rsi
.L3j:
        cmpq    %rdi, %rsi
        jge     .L3fin
        movsd   (%rdx,%rsi,8), %xmm1
        mulsd   (%r10,%rsi,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rsi
        jmp     .L3j
.L3fin:
        mulsd   %xmm15, %xmm0
        movsd   (%r9,%rcx,8), %xmm1
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%r9,%rcx,8)
        incq    %rcx
        jmp     .L3i

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .section .note.GNU-stack,"",@progbits

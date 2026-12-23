        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        endbr64

        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* scalar arguments to caller-saved regs that we won't keep in callers-in-RIP delta after grouping */
        movq    %rdx, %rax          /* A */
        movq    %rcx, %r13          /* u1 */
        movq    %r8,  %r14          /* v1 */
        movq    %r9,  %r15          /* u2 */

        /* stack args */
        movq    16(%rbp), %rcx      /* v2 */
        movq    24(%rbp), %r8       /* w */
        movq    32(%rbp), %rbx      /* x */
        movq    40(%rbp), %r11      /* y */
        movq    48(%rbp), %r12      /* z */

        /* n = %rdi ; alpha = %xmm0 ; beta = %xmm1 */
        /* Build scalar multipliers for A update: u1[i]*v1[j] + u2[i]*v2[j] */
        /* Pack (u1[i], u2[i]) and (v2[j], v1[j]) into xmm regs. */
        /* Actually we keep separate scalars for simplicity. */

        /* ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===== */
        /* registers: %rdi=n, %rax=A, %rcx=v2, %r8=w, %rbx=x, %r11=y, %r12=z
           %r13=u1, %r14=v1, %r15=u2
           %r10, %rsi, %rdx scratch */

        /* We will also use %xmm15=alpha, %xmm14=beta */
        movsd   %xmm0, %xmm15
        movsd   %xmm1, %xmm14

        /* Pre-compute j-independent things not possible; proceed. */
        movq    %rdi, %rsi
        imulq   %rdi, %rsi
        /* %rsi = n*n ; unused further */

        xorq    %r10, %r10          /* i */
.L1i:
        cmpq    %rdi, %r10
        jge     .L1done
        movsd   (%r13,%r10,8), %xmm2
        movsd   (%r15,%r10,8), %xmm3
        movq    %r10, %rdx
        imulq   %rdi, %rdx
        leaq    (%rax,%rdx,8), %rdx
        xorq    %rsi, %rsi          /* j */
.L1j:
        cmpq    %rdi, %rsi
        jge     .L1next
        /* xmm5 = v1[j]*u1[i] + v2[j]*u2[i] */
        movsd   (%r14,%rsi,8), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%rcx,%rsi,8), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm4, %xmm5
        movsd   (%rdx,%rsi,8), %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, (%rdx,%rsi,8)
        incq    %rsi
        jmp     .L1j
.L1next:
        incq    %r10
        jmp     .L1i
.L1done:

        /* ===== Step 2a: x[j] += z[j] ===== */
        xorq    %rsi, %rsi
.L2pl:
        cmpq    %rdi, %rsi
        jge     .L2a
        movsd   (%r12,%rsi,8), %xmm2
        movsd   (%rbx,%rsi,8), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, (%rbx,%rsi,8)
        incq    %rsi
        jmp     .L2pl

.L2a:
        /* ===== Step 2b: x[j] += beta * sum_i A[i][j] * y[i] ===== */
        xorq    %r10, %r10
.L2i:
        cmpq    %rdi, %r10
        jge     .L2done
        movsd   (%r11,%r10,8), %xmm2
        mulsd   %xmm14, %xmm2       /* xmm2 = beta*y[i] */
        movq    %r10, %rdx
        imulq   %rdi, %rdx
        leaq    (%rax,%rdx,8), %rdx
        xorq    %rsi, %rsi
.L2j:
        cmpq    %rdi, %rsi
        jge     .L2next
        movsd   (%rdx,%rsi,8), %xmm3
        mulsd   %xmm2, %xmm3
        movsd   (%rbx,%rsi,8), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%rbx,%rsi,8)
        incq    %rsi
        jmp     .L2j
.L2next:
        incq    %r10
        jmp     .L2i
.L2done:

        /* ===== Step 3: w[i] += alpha * sum_j A[i][j] * x[j] ===== */
        xorq    %r10, %r10
.L3i:
        cmpq    %rdi, %r10
        jge     .L3done
        movq    %r10, %rdx
        imulq   %rdi, %rdx
        leaq    (%rax,%rdx,8), %rdx
        xorpd   %xmm0, %xmm0
        xorq    %rsi, %rsi
.L3j:
        cmpq    %rdi, %rsi
        jge     .L3fin
        movsd   (%rdx,%rsi,8), %xmm1
        mulsd   (%rbx,%rsi,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rsi
        jmp     .L3j
.L3fin:
        mulsd   %xmm15, %xmm0
        movsd   (%r8,%r10,8), %xmm1
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%r8,%r10,8)
        incq    %r10
        jmp     .L3i

.L3done:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .section .note.GNU-stack,"",@progbits

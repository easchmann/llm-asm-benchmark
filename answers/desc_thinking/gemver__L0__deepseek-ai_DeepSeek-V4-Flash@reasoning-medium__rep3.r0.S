/* gemver implementation in x86-64 assembly, AT&T syntax */
.text
.globl gemver
gemver:
    /* Callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to preserved / temporary registers */
    movq %rdi, %r12          /* n   */
    movq %rsi, %r13          /* A   */
    movq %rdx, %r14          /* u1  */
    movq %rcx, %r15          /* v1  */
    movq %r8, %rbx           /* u2  */
    movq %r9, %rbp           /* v2  */
    movsd %xmm0, %xmm12      /* alpha */
    movsd %xmm1, %xmm15      /* beta  */

    /* Load stack arguments: w, x, y, z (after 6 pushes) */
    movq 56(%rsp), %r9       /* w */
    movq 64(%rsp), %r8       /* x */
    movq 72(%rsp), %r10      /* y */
    movq 80(%rsp), %r11      /* z */

    /* ============ First loop: A = A + u1[i]*v1[j] + u2[i]*v2[j] ============ */
    xorl %edi, %edi                 /* i = 0 */
    movq %r13, %rax                 /* row_ptr = A */
.L1_i:
    cmpq %r12, %rdi
    jge .L1_end_i

    /* Load u1[i], u2[i] */
    movsd (%r14, %rdi, 8), %xmm8    /* u1[i] */
    movsd (%rbx, %rdi, 8), %xmm9    /* u2[i] */

    xorl %esi, %esi                 /* j = 0 */
.L1_j:
    cmpq %r12, %rsi
    jge .L1_end_j

    /* Compute u1[i]*v1[j] + u2[i]*v2[j] */
    movsd (%r15, %rsi, 8), %xmm4    /* v1[j] */
    movsd (%rbp, %rsi, 8), %xmm5    /* v2[j] */
    movsd %xmm8, %xmm2
    mulsd %xmm4, %xmm2              /* u1[i]*v1[j] */
    movsd %xmm9, %xmm3
    mulsd %xmm5, %xmm3              /* u2[i]*v2[j] */
    addsd %xmm3, %xmm2              /* sum of products */

    movsd (%rax, %rsi, 8), %xmm3    /* A[i*n+j] */
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rax, %rsi, 8)    /* A[i*n+j] = ... */

    incq %rsi
    jmp .L1_j
.L1_end_j:
    /* Advance row_ptr by n */
    leaq (%rax, %r12, 8), %rax
    incq %rdi
    jmp .L1_i
.L1_end_i:

    /* ============ Second loop: x[i] += beta * A[j*n+i] * y[j] ============ */
    xorl %edi, %edi                 /* i = 0 */
.L2_i:
    cmpq %r12, %rdi
    jge .L2_end_i

    movsd (%r8, %rdi, 8), %xmm0     /* sum = x[i] */
    leaq (%r13, %rdi, 8), %rsi      /* ptr = A + i (points to A[0*n+i]) */
    xorl %ecx, %ecx                 /* j = 0 */
.L2_j:
    cmpq %r12, %rcx
    jge .L2_end_j

    movsd (%rsi), %xmm1             /* A[j*n+i] */
    movsd (%r10, %rcx, 8), %xmm2    /* y[j] */
    mulsd %xmm2, %xmm1              /* A * y[j] */
    mulsd %xmm15, %xmm1             /* beta * A * y[j] */
    addsd %xmm1, %xmm0              /* sum += ... */

    leaq (%rsi, %r12, 8), %rsi      /* ptr += n */
    incq %rcx
    jmp .L2_j
.L2_end_j:
    movsd %xmm0, (%r8, %rdi, 8)     /* x[i] = sum */
    incq %rdi
    jmp .L2_i
.L2_end_i:

    /* ============ Third loop: x[i] += z[i] ============ */
    xorl %edi, %edi
.L3:
    cmpq %r12, %rdi
    jge .L3_end
    movsd (%r8, %rdi, 8), %xmm0
    addsd (%r11, %rdi, 8), %xmm0    /* + z[i] */
    movsd %xmm0, (%r8, %rdi, 8)
    incq %rdi
    jmp .L3
.L3_end:

    /* ============ Fourth loop: w[i] += alpha * A[i*n+j] * x[j] ============ */
    xorl %edi, %edi
    movq %r13, %rax                 /* row_ptr = A */
.L4_i:
    cmpq %r12, %rdi
    jge .L4_end_i

    movsd (%r9, %rdi, 8), %xmm0     /* sum = w[i] */
    xorl %esi, %esi                 /* j = 0 */
.L4_j:
    cmpq %r12, %rsi
    jge .L4_end_j

    movsd (%rax, %rsi, 8), %xmm1    /* A[i*n+j] */
    movsd (%r8, %rsi, 8), %xmm2     /* x[j] */
    mulsd %xmm2, %xmm1              /* A * x[j] */
    mulsd %xmm12, %xmm1             /* alpha * A * x[j] */
    addsd %xmm1, %xmm0

    incq %rsi
    jmp .L4_j
.L4_end_j:
    movsd %xmm0, (%r9, %rdi, 8)     /* w[i] = sum */
    leaq (%rax, %r12, 8), %rax      /* row_ptr += n */
    incq %rdi
    jmp .L4_i
.L4_end_i:

    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

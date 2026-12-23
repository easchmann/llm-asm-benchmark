/* spark_flattening(long n, const double *q, double *flat)
 * x86-64, GNU as, AT&T syntax, System V ABI. Uses scalar SSE2 only.
 *
 * Cell c lives at q + 56*(c+3); pressure is at +32 bytes, x-velocity at +8,
 * gamma at +40. Within the inner loop r10 points at cell j, so cell j+k is at
 * displacement 56*k from r10.
 */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12                 /* r12 = n     */
    movq %rsi, %r13                 /* r13 = q     */
    movq %rdx, %r14                 /* r14 = flat  */

    /* xmm8 = 0.85 - 0.75 (divisor for the beta branch) */
    movsd c85(%rip), %xmm8
    subsd c75(%rip), %xmm8

    xorl %ebx, %ebx                 /* rbx = i = 0 */

.Louter:
    cmpq %r12, %rbx
    jge .Ldone

    movsd one(%rip), %xmm15         /* running minimum = 1.0 */
    leaq -1(%rbx), %r15             /* r15 = j = i-1 */
    movl $3, %ecx                   /* three values of j */

.Linner:
    /* r10 = address of cell j */
    leaq 3(%r15), %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %r10

    /* if !(u(j+1) < u(j-1)) then val_j = 1, nothing to do */
    movsd 64(%r10), %xmm6           /* u(j+1) */
    ucomisd -48(%r10), %xmm6        /* compare with u(j-1) */
    jae .Lnext

    /* d = |p(j+1) - p(j-1)| */
    movsd 88(%r10), %xmm0           /* p(j+1) */
    subsd -24(%r10), %xmm0          /* a = p(j+1) - p(j-1) */
    movsd -24(%r10), %xmm1
    subsd 88(%r10), %xmm1           /* -a */
    maxsd %xmm1, %xmm0              /* xmm0 = d = |a| */

    /* e = max(|p(j+2) - p(j-2)|, 1e-99) */
    movsd 144(%r10), %xmm2          /* p(j+2) */
    subsd -80(%r10), %xmm2          /* b = p(j+2) - p(j-2) */
    movsd -80(%r10), %xmm1
    subsd 144(%r10), %xmm1          /* -b */
    maxsd %xmm1, %xmm2              /* |b| */
    maxsd tiny(%rip), %xmm2         /* xmm2 = e */

    /* beta = d / e */
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3              /* xmm3 = beta */

    /* z = d / (gamma_j * p_j) */
    movsd 32(%r10), %xmm4           /* p(j) */
    mulsd 40(%r10), %xmm4           /* * gamma_j */
    movapd %xmm0, %xmm5
    divsd %xmm4, %xmm5              /* xmm5 = z */

    /* A = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1) */
    movsd c85(%rip), %xmm7
    subsd %xmm3, %xmm7
    divsd %xmm8, %xmm7
    minsd one(%rip), %xmm7
    maxsd zero(%rip), %xmm7

    /* B = min((0.75 - z) / (0.75 - 0.25), 1); 0.75 - 0.25 = 0.5, so multiply by 2 */
    movsd c75(%rip), %xmm9
    subsd %xmm5, %xmm9
    addsd %xmm9, %xmm9
    minsd one(%rip), %xmm9

    /* val_j = max(A, B) */
    maxsd %xmm9, %xmm7

    /* running minimum over the three values */
    minsd %xmm7, %xmm15

.Lnext:
    incq %r15
    decl %ecx
    jnz .Linner

    movsd %xmm15, (%r14,%rbx,8)     /* flat[i] = min */
    incq %rbx
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 3
c85:   .double 0.85
c75:   .double 0.75
one:   .double 1.0
zero:  .double 0.0
tiny:  .double 1e-99

    .section .note.GNU-stack,"",@progbits

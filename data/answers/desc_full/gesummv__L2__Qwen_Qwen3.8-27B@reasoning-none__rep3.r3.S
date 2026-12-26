    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11

    /* Save alpha and beta */
    movsd  %xmm0, -8(%rbp)      /* alpha */
    movsd  %xmm1, -16(%rbp)     /* beta */

    /* Arguments (System V):
       rdi: n
       xmm0: alpha
       xmm1: beta
       rdx: A
       rcx: B
       r8:  tmp
       r9:  x
       [rsp+8]: y (8th argument, passed on stack)
       
       After the pushes above, we need to be careful. Let's recompute.
       
       Actually, the standard prologue for the 8th argument:
       At function entry, RSP points to the return address.
       The 8th argument is at [RSP + 8].
       
       Let's save y before doing other pushes to make it easier, or just compute from the original RSP.
       But we've already modified RSP.
       
       Let's use a safer approach: save the original RSP value.
    */

    /* Let's restart the prologue to get the stack argument correctly. */
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    mov    %rbp, %rsp
    pop    %rbp

    /* New prologue */
    push   %rbp
    mov    %rsp, %rbp
    /* y is at [rsp+8] at entry. After push rbp, it's at [rsp+16] which is [rbp+16] */
    mov    16(%rbp), %r11       /* r11 = y pointer */

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    sub    $16, %rsp

    /* Save alpha and beta in local memory for easy access */
    movsd  %xmm0, -24(%rbp)     /* alpha at rbp-24 */
    movsd  %xmm1, -32(%rbp)     /* beta at rbp-32 */

    mov    %rdi, %rax           /* rax = n */
    cmp    $0, %rax
    je     .Lend

    mov    %rdx, %r12           /* r12 = A */
    mov    %rcx, %r13           /* r13 = B */
    mov    %r8,  %r14           /* r14 = tmp */
    mov    %r9,  %rbx           /* rbx = x */
    mov    %r11, %r15           /* r15 = y */

    xor    %rdi, %rdi           /* rdi = i = 0 */

.Louter:
    /* Compute row pointer offsets: i * n */
    mov    %rdi, %rcx
    imul   %rax, %rcx, %rcx     /* rcx = i * n (64-bit) */

    lea    (%r12,%rcx,8), %r8   /* r8 = A + i*n */
    lea    (%r13,%rcx,8), %r9   /* r9 = B + i*n */

    pxor   %xmm0, %xmm0         /* acc_a = 0 */
    pxor   %xmm1, %xmm1         /* acc_b = 0 */

    xor    %rdx, %rdx           /* rdx = j = 0 */

.Linner:
    movsd  (%rbx,%rdx,8), %xmm2 /* x[j] */
    movsd  (%r8,%rdx,8),  %xmm3 /* A[i*n+j] */
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm0         /* acc_a += A[i][j]*x[j] */

    movsd  (%r9,%rdx,8),  %xmm3 /* B[i*n+j] */
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1         /* acc_b += B[i][j]*x[j] */

    inc    %rdx
    cmp    %rax, %rdx
    jl     .Linner

    /* tmp[i] = acc_a */
    movsd  %xmm0, (%r14,%rdi,8)

    /* y[i] = alpha * acc_a + beta * acc_b */
    movsd  -24(%rbp), %xmm2     /* alpha */
    mulsd  %xmm0, %xmm2         /* alpha * acc_a */
    movsd  -32(%rbp), %xmm3     /* beta */
    mulsd  %xmm1, %xmm3         /* beta * acc_b */
    addsd  %xmm3, %xmm2         /* sum */
    movsd  %xmm2, (%r15,%rdi,8) /* y[i] = sum */

    inc    %rdi
    cmp    %rax, %rdi
    jl     .Louter

.Lend:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv

	.text
	.globl atax
	.p2align 4

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       %rdi = m
       %rsi = n
       %rdx = A
       %rcx = x
       %r8  = y
       %r9  = tmp
    */
    movq    %rdi, %r12      /* r12 = m */
    movq    %rsi, %r13      /* r13 = n */
    movq    %rdx, %r14      /* r14 = A */
    movq    %rcx, %r15      /* r15 = x */
    movq    %r8, %rbx       /* rbx = y */
    movq    %r9, %r12       /* Oops, r12 is m. Use a different reg for tmp */

    /* Let me redo:
       r12 = m
       r13 = n
       r14 = A
       r15 = x
       rbx = y
       We need tmp pointer. Use r12? No, that's m.
       Let's use:
         r12 = m
         r13 = n
         r14 = A
         r15 = x
         rbx = y
         r12 is taken. We need another reg for tmp.
         Available callee-saved: r12-r15, rbx, rbp.
         We're using r12-r15, rbx. rbp is on stack.
         We can use rsi for tmp since we saved n to r13.
    */
    movq    %r9, %rsi       /* rsi = tmp pointer */

    /* Initialize y[j] = 0.0 for j = 0..n-1 */
    xorq    %rcx, %rcx      /* j = 0 */
    xorpd   %xmm0, %xmm0    /* xmm0 = 0.0 */

.Ly_init:
    cmpq    %r13, %rcx
    jge     .Ly_init_done
    movsd   %xmm0, (%rbx,%rcx,8)
    addq    $1, %rcx
    jmp     .Ly_init

.Ly_init_done:

    /* Main loop: for i = 0; i < m; i++ */
    xorq    %rdi, %rdi      /* i = 0 */
    cmpq    $0, %r12
    jle     .Ldone

.Li_loop:
    /* Compute base of row i: A + i*n */
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rax    /* rax = &A[i*n] */

    /* Compute tmp[i] = dot product of row i with x */
    xorpd   %xmm0, %xmm0           /* accumulator = 0.0 */
    xorq    %rcx, %rcx             /* j = 0 */

.Ldot_prod:
    cmpq    %r13, %rcx
    jge     .Ldot_done
    movsd   (%rax,%rcx,8), %xmm1   /* A[i][j] */
    mulsd   (%r15,%rcx,8), %xmm1   /* A[i][j] * x[j] */
    addsd   %xmm1, %xmm0           /* accumulate */
    addq    $1, %rcx
    jmp     .Ldot_prod

.Ldot_done:
    /* Store tmp[i] */
    movsd   %xmm0, (%rsi,%rdi,8)

    /* Now update y[j] += A[i][j] * tmp[i] for j = 0..n-1 */
    movsd   %xmm0, %xmm2           /* xmm2 = tmp[i] */
    xorq    %rcx, %rcx             /* j = 0 */

.Lupdate_y:
    cmpq    %r13, %rcx
    jge     .Lupdate_done
    movsd   (%rax,%rcx,8), %xmm1   /* A[i][j] */
    mulsd   %xmm2, %xmm1           /* A[i][j] * tmp[i] */
    movsd   (%rbx,%rcx,8), %xmm3   /* y[j] */
    addsd   %xmm3, %xmm1           /* y[j] + A[i][j]*tmp[i] */
    movsd   %xmm1, (%rbx,%rcx,8)   /* store back to y[j] */
    addq    $1, %rcx
    jmp     .Lupdate_y

.Lupdate_done:
    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

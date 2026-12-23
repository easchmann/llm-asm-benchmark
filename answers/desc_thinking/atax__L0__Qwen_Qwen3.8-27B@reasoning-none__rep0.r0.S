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
    pushq   %r12  /* extra push to align stack to 16 bytes */
    subq    $128, %rsp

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

    /* Save y pointer and tmp pointer in registers */
    movq    %r8, %rbx       /* rbx = y */
    /* tmp pointer: we'll use it as needed */
    movq    %r9, %r12       /* wait, r12 was m. Let me re-plan. */

    /* Let me redo register allocation:
       r12 = m
       r13 = n
       r14 = A
       r15 = x
       rbx = y
       r12... I need another register for tmp.
       I have rbp, rbx, r12, r13, r14, r15, rsi, rdi available.
       Let me use:
         r12 = m
         r13 = n
         r14 = A
         r15 = x
         rbx = y
         rsi = tmp (reusing rsi since we saved n)
         rdi = i loop counter
         rcx = j loop counter
         rax = A row pointer
         r8 = tmp[i] running sum for dot product (but this is a double, need xmm)
       
       Actually, let me be more careful.
    */

    /* Re-plan:
       r12 = m
       r13 = n
       r14 = A
       r15 = x
       rbx = y
       rsi = tmp pointer (reused)
       rdi = i
       rcx = j
       rax = base of current row of A (A + i*n)
       
       For the dot product tmp[i] = sum(A[i][j] * x[j]):
         Use xmm registers to accumulate.
       
       For updating y[j] += A[i][j] * tmp[i]:
         Load A[i][j], multiply by tmp[i] (scalar), add to y[j].
    */

    /* Initialize y[j] = 0.0 for j = 0..n-1 */
    movq    %r9, %rsi       /* rsi = tmp */
    xorq    %rcx, %rcx
    jmp     .Lcheck_y_init

.Ly_init_loop:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rcx,8)
    addq    $1, %rcx

.Lcheck_y_init:
    cmpq    %r13, %rcx
    jl      .Ly_init_loop

    /* Main loop: for i = 0; i < m; i++ */
    xorq    %rdi, %rdi
    cmpq    $0, %r12
    jle     .Ldone

.Li_loop:
    /* Compute row pointer: A + i*n */
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %rax    /* rax = A + i*n (base of row i) */

    /* Compute tmp[i] = dot product of row i with x */
    xorpd   %xmm0, %xmm0           /* accumulator = 0.0 */
    xorq    %rcx, %rcx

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
    xorq    %rcx, %rcx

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
    addq    $128, %rsp
    popq    %r12
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

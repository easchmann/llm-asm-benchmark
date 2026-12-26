    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   - tsteps: number of iterations
   - n: matrix dimension
   - A, B: pointers to n x n matrices stored row-major
*/

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* alignment */

    /* Save arguments */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* Precompute stride bytes: n * 8 */
    movq    %r13, %rax
    shlq    $3, %rax            /* rax = n*8 */
    movq    %rax, %r11          /* r11 = stride */

    /* Outer loop over tsteps */
.Ltsteps_loop:
    /* First phase: compute B from A */
    movq    $1, %rbx            /* row index */
    
.Lrow_loop_B:
    cmpq    %r13, %rbx
    jge     .A_from_B_phase
    
    /* Compute pointers for this row */
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r14, %rax          /* rax = &A[i][0] */
    
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %r15, %rcx          /* rcx = &B[i][0] */
    
    /* Process columns 1 to n-2 */
    movq    $1, %rdx            /* column index */
    
.Lcol_loop_B:
    cmpq    %r13, %rdx
    jge     .next_row_B
    
    /* Scalar code for each column */
    movq    %rdx, %r9
    shlq    $3, %r9
    
    vmovsd  (%rax,%r9), %xmm0
    vaddsd  -8(%rax,%r9), %xmm0, %xmm0
    vaddsd  8(%rax,%r9), %xmm0, %xmm0
    vaddsd  (%rax,%r9), %xmm0, %xmm0
    addq    %r11, %rax
    vaddsd  (%rax,%r9), %xmm0, %xmm0
    subq    %r11, %rax
    subq    %r11, %rax
    vaddsd  (%rax,%r9), %xmm0, %xmm0
    addq    %r11, %rax
    vmulsd  .Ldouble_0p2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9)
    
    incq    %rdx
    jmp     .Lcol_loop_B
    
.next_row_B:
    incq    %rbx
    jmp     .Lrow_loop_B
    
.A_from_B_phase:
    /* Second phase: compute A from B */
    movq    $1, %rbx            /* row index */
    
.Lrow_loop_A:
    cmpq    %r13, %rbx
    jge     .end_tstep
    
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r14, %rax          /* rax = &A[i][0] */
    
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %r15, %rcx          /* rcx = &B[i][0] */
    
    movq    $1, %rdx            /* column index */
    
.Lcol_loop_A:
    cmpq    %r13, %rdx
    jge     .next_row_A
    
    movq    %rdx, %r9
    shlq    $3, %r9
    
    vmovsd  (%rcx,%r9), %xmm0
    vaddsd  -8(%rcx,%r9), %xmm0, %xmm0
    vaddsd  8(%rcx,%r9), %xmm0, %xmm0
    vaddsd  (%rcx,%r9), %xmm0, %xmm0
    addq    %r11, %rcx
    vaddsd  (%rcx,%r9), %xmm0, %xmm0
    subq    %r11, %rcx
    subq    %r11, %rcx
    vaddsd  (%rcx,%r9), %xmm0, %xmm0
    addq    %r11, %rcx
    vmulsd  .Ldouble_0p2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r9)
    
    incq    %rdx
    jmp     .Lcol_loop_A
    
.next_row_A:
    incq    %rbx
    jmp     .Lrow_loop_A
    
.end_tstep:
    decq    %r12
    jnz     .Ltsteps_loop
    
.done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Ldouble_0p2:
    .double 0.2

    .size jacobi2d, .-jacobi2d

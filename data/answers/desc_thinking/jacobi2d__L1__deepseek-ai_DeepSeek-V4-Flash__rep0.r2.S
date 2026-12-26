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

    /* Handle small n with scalar code */
    cmpq    $4, %r13
    jl      .scalar_case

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
    
    /* Vectorized: process 4 columns at once if possible */
    movq    %r13, %r8
    subq    $1, %r8             /* last valid interior column = n-2 */
    subq    %rdx, %r8
    cmpq    $3, %r8
    jl      .scalar_B_col
    
    movq    %rdx, %r9
    shlq    $3, %r9             /* r9 = col*8 */
    
    /* Load A[i][j..j+3] */
    vmovupd (%rax,%r9), %ymm0     /* A[i][j..j+3] */
    vmovupd -8(%rax,%r9), %ymm1   /* A[i][j-1..j+2] */
    vmovupd 8(%rax,%r9), %ymm2    /* A[i][j+1..j+4] */
    vmovupd (%rax,%r9), %ymm3     /* placeholder for A[i+1] */
    addq    %r11, %rax
    vmovupd (%rax,%r9), %ymm3     /* A[i+1][j..j+3] */
    subq    %r11, %rax
    subq    %r11, %rax
    vmovupd (%rax,%r9), %ymm4     /* A[i-1][j..j+3] */
    addq    %r11, %rax            /* restore rax */
    
    /* Sum them */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    
    /* Multiply by 0.2 */
    vmulpd  .Ldouble_0p2(%rip), %ymm0, %ymm0
    
    /* Store to B[i][j..j+3] */
    vmovupd %ymm0, (%rcx,%r9)
    
    addq    $4, %rdx
    jmp     .Lcol_loop_B
    
.scalar_B_col:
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
    
    movq    %r13, %r8
    subq    $1, %r8
    subq    %rdx, %r8
    cmpq    $3, %r8
    jl      .scalar_A_col
    
    movq    %rdx, %r9
    shlq    $3, %r9
    
    vmovupd (%rcx,%r9), %ymm0      /* B[i][j..j+3] */
    vmovupd -8(%rcx,%r9), %ymm1    /* B[i][j-1..j+2] */
    vmovupd 8(%rcx,%r9), %ymm2     /* B[i][j+1..j+4] */
    vmovupd (%rcx,%r9), %ymm3
    addq    %r11, %rcx
    vmovupd (%rcx,%r9), %ymm3      /* B[i+1][j..j+3] */
    subq    %r11, %rcx
    subq    %r11, %rcx
    vmovupd (%rcx,%r9), %ymm4      /* B[i-1][j..j+3] */
    addq    %r11, %rcx             /* restore rcx */
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Ldouble_0p2(%rip), %ymm0, %ymm0
    
    vmovupd %ymm0, (%rax,%r9)
    
    addq    $4, %rdx
    jmp     .Lcol_loop_A
    
.scalar_A_col:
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
    jmp     .done

.scalar_case:
    /* Scalar code for n < 4 */
    movq    %r12, %rsi          /* tsteps */
    
.Lscalar_tsteps:
    /* B phase */
    movq    $1, %rbx
.Lscalar_row_B:
    cmpq    %r13, %rbx
    jge     .Lscalar_A_phase
    
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %r15, %rcx
    
    movq    $1, %rdx
.Lscalar_col_B:
    cmpq    %r13, %rdx
    jge     .Lscalar_next_row_B
    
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
    jmp     .Lscalar_col_B
    
.Lscalar_next_row_B:
    incq    %rbx
    jmp     .Lscalar_row_B
    
.Lscalar_A_phase:
    movq    $1, %rbx
.Lscalar_row_A:
    cmpq    %r13, %rbx
    jge     .Lscalar_next_tstep
    
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %r15, %rcx
    
    movq    $1, %rdx
.Lscalar_col_A:
    cmpq    %r13, %rdx
    jge     .Lscalar_next_row_A
    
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
    jmp     .Lscalar_col_A
    
.Lscalar_next_row_A:
    incq    %rbx
    jmp     .Lscalar_row_A
    
.Lscalar_next_tstep:
    decq    %rsi
    jnz     .Lscalar_tsteps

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

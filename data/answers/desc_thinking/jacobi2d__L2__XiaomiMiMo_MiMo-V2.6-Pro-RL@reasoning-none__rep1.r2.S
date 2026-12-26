    .text
    .globl jacobi2d
    .type jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Row-major n×n matrices. Boundary (edges) never written.
 * For each timestep:
 *   1) B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j])
 *      for 1≤i,j≤n-2
 *   2) A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i-1][j]+B[i+1][j])
 *      for 1≤i,j≤n-2
 */

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx            /* tstep counter            */
    push    %r12            /* i (row index)            */
    push    %r13            /* j (column index)         */
    push    %r14            /* byte stride = n*8        */
    push    %r15            /* source row base pointer   */
    push    %rdi            /* [rbp-48] tsteps          */
    push    %rsi            /* [rbp-56] n               */
    push    %rdx            /* [rbp-64] A               */
    push    %rcx            /* [rbp-72] B               */

    /* byte stride */
    mov     %rsi, %r14
    shl     $3, %r14            /* r14 = n*8              */

    /* 0.2 constant */
    movabs  $0x3FC999999999999A, %rax
    movq    %rax, %xmm15

    xor     %rbx, %rbx          /* tstep = 0              */

.Ltstep_loop:
    cmp     -48(%rbp), %rbx
    jge     .Lexit

    /* ============ PASS 1 : B ← stencil(A) ============ */
    mov     $1, %r12
.Lp1_i:
    mov     -56(%rbp), %rax
    dec     %rax                /* n-1                    */
    cmp     %rax, %r12
    jge     .Lp2_start

    /* r15 = &A[i][0]  (source row) */
    mov     %r12, %r15
    imul    %r14, %r15
    add     -64(%rbp), %r15

    /* r8 = &B[i][0]  (destination row) */
    mov     %r12, %r8
    imul    %r14, %r8
    add     -72(%rbp), %r8

    mov     $1, %r13
.Lp1_j:
    mov     -56(%rbp), %rax
    sub     $2, %rax            /* n-2                    */
    cmp     %rax, %r13
    jg      .Lp1_i_next

    /* r9 = &A[i][j] */
    lea     (%r15, %r13, 8), %r9

    /* 5-point stencil over A */
    movsd   (%r9), %xmm2            /* A[i][j]          */
    addsd   -8(%r9), %xmm2          /* + A[i][j-1]      */
    addsd   8(%r9), %xmm2           /* + A[i][j+1]      */
    mov     %r9, %r10
    sub     %r14, %r10              /* &A[i-1][j]       */
    addsd   (%r10), %xmm2           /* + A[i-1][j]      */
    lea     (%r9, %r14), %r10       /* &A[i+1][j]       */
    addsd   (%r10), %xmm2           /* + A[i+1][j]      */
    mulsd   %xmm15, %xmm2

    /* store B[i][j] */
    movsd   %xmm2, (%r8, %r13, 8)

    inc     %r13
    jmp     .Lp1_j

.Lp1_i_next:
    inc     %r12
    jmp     .Lp1_i

    /* ============ PASS 2 : A ← stencil(B) ============ */
.Lp2_start:
    mov     $1, %r12
.Lp2_i:
    mov     -56(%rbp), %rax
    dec     %rax                /* n-1                    */
    cmp     %rax, %r12
    jge     .Ltstep_next

    /* r15 = &B[i][0]  (source row) */
    mov     %r12, %r15
    imul    %r14, %r15
    add     -72(%rbp), %r15

    /* r8 = &A[i][0]  (destination row) */
    mov     %r12, %r8
    imul    %r14, %r8
    add     -64(%rbp), %r8

    mov     $1, %r13
.Lp2_j:
    mov     -56(%rbp), %rax
    sub     $2, %rax            /* n-2                    */
    cmp     %rax, %r13
    jg      .Lp2_i_next

    /* r9 = &B[i][j] */
    lea     (%r15, %r13, 8), %r9

    /* 5-point stencil over B */
    movsd   (%r9), %xmm2            /* B[i][j]          */
    addsd   -8(%r9), %xmm2          /* + B[i][j-1]      */
    addsd   8(%r9), %xmm2           /* + B[i][j+1]      */
    mov     %r9, %r10
    sub     %r14, %r10              /* &B[i-1][j]       */
    addsd   (%r10), %xmm2           /* + B[i-1][j]      */
    lea     (%r9, %r14), %r10       /* &B[i+1][j]       */
    addsd   (%r10), %xmm2           /* + B[i+1][j]      */
    mulsd   %xmm15, %xmm2

    /* store A[i][j] */
    movsd   %xmm2, (%r8, %r13, 8)

    inc     %r13
    jmp     .Lp2_j

.Lp2_i_next:
    inc     %r12
    jmp     .Lp2_i

.Ltstep_next:
    inc     %rbx
    jmp     .Ltstep_loop

.Lexit:
    add     $32, %rsp           /* remove 4 saved args    */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

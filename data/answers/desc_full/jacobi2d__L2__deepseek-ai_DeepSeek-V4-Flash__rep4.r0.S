    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save parameters */
    mov     %rdi, %r12          /* tsteps */
    mov     %rsi, %r13          /* n */
    mov     %rdx, %r14          /* A */
    mov     %rcx, %r15          /* B */

    /* stencil width = 5, use double precision */
    mov     $0.2, %xmm15        /* constant 0.2 */

    /* Interior loop bounds: i from 1 to n-2, j from 1 to n-2 */
    mov     %r13, %rax
    sub     $2, %rax            /* n-2 */
    mov     %rax, %r10          /* inner limit = n-2 */

    /* Outer loop over tsteps */
    mov     %r12, %rcx
    test    %rcx, %rcx
    jle     .Lend

.Ltstep_loop:
    /* Compute from A to B */
    xor     %r8, %r8            /* i counter from 0 (index i = i+1) */
    mov     $1, %r8             /* i = 1 */
.Li_loop_A_to_B:
    cmp     %r10, %r8           /* i <= n-2? */
    jg      .Ldone_A_to_B

    /* Compute row offsets */
    mov     %r8, %rax
    imul    %r13, %rax          /* i*n */
    add     %r14, %rax          /* &A[i][0] */
    mov     %r8, %rbx
    imul    %r13, %rbx
    add     %r15, %rbx          /* &B[i][0] */

    /* j = 1 */
    mov     $1, %r9
.Lj_loop_A_to_B:
    cmp     %r10, %r9
    jg      .Lnext_i_A_to_B

    /* Compute A indices */
    mov     %r9, %rdx
    sub     $1, %rdx            /* j-1 */
    mov     %r9, %rsi
    add     $1, %rsi            /* j+1 */

    mov     %r8, %rdi
    sub     $1, %rdi            /* i-1 */
    mov     %r8, %rax
    add     $1, %rax            /* i+1 */

    /* Load offsets */
    mov     %r8, %rcx
    imul    %r13, %rcx          /* i*n */
    add     %r9, %rcx           /* i*n + j */
    mov     %rcx, %r11          /* save index for A[i][j] */

    /* A[i][j] */
    movsd   (%r14,%rcx,8), %xmm0
    /* A[i][j-1] */
    dec     %rcx
    movsd   (%r14,%rcx,8), %xmm1
    /* A[i][j+1] */
    add     $2, %rcx
    movsd   (%r14,%rcx,8), %xmm2
    /* A[i+1][j] */
    mov     %r8, %rax
    inc     %rax
    imul    %r13, %rax
    add     %r9, %rax
    movsd   (%r14,%rax,8), %xmm3
    /* A[i-1][j] */
    mov     %r8, %rax
    dec     %rax
    imul    %r13, %rax
    add     %r9, %rax
    movsd   (%r14,%rax,8), %xmm4

    /* Compute B[i][j] = 0.2*(sum) */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    /* Store to B */
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    movsd   %xmm0, (%r15,%rax,8)

    inc     %r9
    jmp     .Lj_loop_A_to_B

.Lnext_i_A_to_B:
    inc     %r8
    jmp     .Li_loop_A_to_B

.Ldone_A_to_B:

    /* Compute from B to A */
    xor     %r8, %r8
    mov     $1, %r8             /* i = 1 */
.Li_loop_B_to_A:
    cmp     %r10, %r8
    jg      .Ldone_B_to_A

    /* j = 1 */
    mov     $1, %r9
.Lj_loop_B_to_A:
    cmp     %r10, %r9
    jg      .Lnext_i_B_to_A

    /* Compute indices */
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax           /* i*n + j */

    /* B[i][j] */
    movsd   (%r15,%rax,8), %xmm0
    /* B[i][j-1] */
    dec     %rax
    movsd   (%r15,%rax,8), %xmm1
    /* B[i][j+1] */
    add     $2, %rax
    movsd   (%r15,%rax,8), %xmm2
    /* B[i+1][j] */
    mov     %r8, %rcx
    inc     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    movsd   (%r15,%rcx,8), %xmm3
    /* B[i-1][j] */
    mov     %r8, %rcx
    dec     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    movsd   (%r15,%rcx,8), %xmm4

    /* Compute A[i][j] = 0.2*(sum) */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    /* Store to A */
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    movsd   %xmm0, (%r14,%rax,8)

    inc     %r9
    jmp     .Lj_loop_B_to_A

.Lnext_i_B_to_A:
    inc     %r8
    jmp     .Li_loop_B_to_A

.Ldone_B_to_A:

    dec     %r12
    test    %r12, %r12
    jg      .Ltstep_loop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d

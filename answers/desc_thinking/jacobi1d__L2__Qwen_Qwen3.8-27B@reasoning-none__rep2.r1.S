    .text
    .globl jacobi1d
    .type   jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 *
 * Each outer step:
 *   1) B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3
 *   2) A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3
 */

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save arguments in callee-saved registers */
    mov     %rdi, %r12      /* r12 = tsteps */
    mov     %rsi, %r13      /* r13 = n */
    mov     %rdx, %r14      /* r14 = A */
    mov     %rcx, %r15      /* r15 = B */

    /* Check if n >= 3 and tsteps >= 1 */
    cmp     $3, %r13
    jle     .Ldone
    cmp     $0, %r12
    jle     .Ldone

    /* Number of interior points: n - 2 */
    mov     %r13, %rbx
    sub     $2, %rbx        /* rbx = n - 2 = number of interior points */

    /* Load 1/3.0 constant into xmm3 once */
    movapd  .Lone_third, %xmm3

.Louter:
    /* ============ Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ============ */
    /* i ranges from 1 to n-2, which is %rbx iterations */
    /* We use r8 as pointer into A, r9 as pointer into B */
    /* At i=1: A points to A[1], B points to B[1] */
    /* A[i-1] is at A[0] = r8 - 8, A[i+1] is at A[2] = r8 + 8 */
    mov     %r14, %r8
    add     $8, %r8         /* r8 = &A[1] */
    mov     %r15, %r9
    add     $8, %r9         /* r9 = &B[1] */
    mov     %rbx, %r11      /* r11 = counter */

.Lloop1:
    movsd   -8(%r8), %xmm0     /* A[i-1] */
    movsd   (%r8),   %xmm1     /* A[i] */
    movsd   8(%r8),  %xmm2     /* A[i+1] */

    addsd   %xmm1, %xmm0       /* xmm0 = A[i-1] + A[i] */
    addsd   %xmm2, %xmm0       /* xmm0 = A[i-1] + A[i] + A[i+1] */
    mulsd   %xmm3, %xmm0       /* xmm0 = (A[i-1]+A[i]+A[i+1]) / 3 */

    movsd   %xmm0, (%r9)       /* B[i] = ... */

    add     $8, %r8
    add     $8, %r9
    dec     %r11
    jnz     .Lloop1

    /* ============ Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ============ */
    /* Now read from B, write to A */
    mov     %r15, %r8
    add     $8, %r8         /* r8 = &B[1] */
    mov     %r14, %r9
    add     $8, %r9         /* r9 = &A[1] */
    mov     %rbx, %r11      /* r11 = counter */

.Lloop2:
    movsd   -8(%r8), %xmm0     /* B[i-1] */
    movsd   (%r8),   %xmm1     /* B[i] */
    movsd   8(%r8),  %xmm2     /* B[i+1] */

    addsd   %xmm1, %xmm0       /* xmm0 = B[i-1] + B[i] */
    addsd   %xmm2, %xmm0       /* xmm0 = B[i-1] + B[i] + B[i+1] */
    mulsd   %xmm3, %xmm0       /* xmm0 = (B[i-1]+B[i]+B[i+1]) / 3 */

    movsd   %xmm0, (%r9)       /* A[i] = ... */

    add     $8, %r8
    add     $8, %r9
    dec     %r11
    jnz     .Lloop2

    /* Decrement tsteps and loop if more steps */
    dec     %r12
    jg      .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
.Lone_third:
    .quad   0x3F55555555555555   /* 1/3.0 in IEEE 754 double precision */

    .section .note.GNU-stack, "", @progbits

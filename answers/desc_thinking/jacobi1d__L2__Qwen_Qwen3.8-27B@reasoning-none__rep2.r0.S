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
     *
     * We use two loops per step: one A->B, one B->A.
     * To avoid reading/writing overlapping regions in the same pass,
     * we simply do element-by-element (scalar) with SSE2 for the arithmetic.
     * Since we read A[i-1], A[i], A[i+1] and write B[i], and then
     * read B[i-1], B[i], B[i+1] and write A[i], and A and B do not
     * overlap, there is no data hazard between the two passes.
     *
     * Within each pass, we read index i-1, i, i+1 and write index i.
     * The read of A[i] and write of B[i] don't conflict.
     * The read of A[i+1] is fine since we haven't written to A yet (pass 1).
     * In pass 2, we read B and write A. B was fully computed in pass 1,
     * and we haven't modified B in pass 2, so no conflict.
     */

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save arguments */
    mov     %rdi, %r12      /* r12 = tsteps */
    mov     %rsi, %r13      /* r13 = n */
    mov     %rdx, %r14      /* r14 = A */
    mov     %rcx, %r15      /* r15 = B */

    /* r13 = n, so interior points are 1 to n-2, count = n-2 */
    /* If n < 3, return immediately (but spec says n >= 3) */
    cmp     $3, %r13
    jle     .Ldone

    /* number of interior points */
    mov     %r13, %rax
    sub     $2, %rax        /* %rax = n - 2 */
    mov     %rax, %rbx      /* %rbx = num interior points */

    /* check tsteps */
    cmp     $0, %r12
    jle     .Ldone

.Louter:
    /* ============ Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ============ */
    /* We iterate i from 1 to n-2 (i.e., index 1 to n-2 inclusive) */
    /* i goes from 1 to n-2, which is %rbx values */

    mov     %rbx, %r11      /* %r11 = remaining interior points */
    mov     $1, %r10        /* %r10 = current index i, start at 1 */

    /* Pre-compute base pointers:
     *   A_ptr = A + i*8
     *   B_ptr = B + i*8
     * For i=1: A+8, B+8
     */
    mov     %r14, %r8       /* r8 = A base offset pointer: A + 1*8 = A+8 */
    mov     %r15, %r9       /* r9 = B base offset pointer: B + 1*8 = B+8 */
    add     $8, %r8
    add     $8, %r9

.Lloop1:
    /* Load A[i-1], A[i], A[i+1] */
    /* A[i-1] is at r8 - 8, A[i] at r8, A[i+1] at r8 + 8 */
    movsd   -8(%r8), %xmm0     /* A[i-1] */
    movsd   (%r8),   %xmm1     /* A[i] */
    movsd   8(%r8),  %xmm2     /* A[i+1] */

    /* sum = A[i-1] + A[i] + A[i+1] */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0

    /* divide by 3: multiply by (1/3) */
    /* Use a constant for 1/3 in extended precision for accuracy */
    /* Actually, let's use a movsd of 1/3.0. We'll load it each time or keep in a register. */
    /* Better: multiply by 1/3.0. The double 1/3 is 0x3F55555555555555 */
    /* We can just do dividesd, but that's slower. Multiply is fine for Jacobi. */
    /* Let's use a constant in a register. */
    /* Actually, let's just multiply by 1.0/3.0 using a literal. */
    /* For simplicity and correctness, use: */
    /* We need a 1/3.0 constant. Let's store it on stack or use a memory operand. */
    /* Simplest: use the movapd of a constant. But we don't have one set up. */
    /* Let's just do: */
    /* xmm3 = 1.0/3.0 */
    /* We'll load it once outside the loop. */

    /* Actually, let me restructure: load 1/3.0 into xmm3 once before the loop. */
    /* But I already started the loop. Let me use a different approach. */
    /* I'll just use the constant in the instruction via a .quad in the code. */
    /* That's messy. Let me use a different strategy: keep 1/3 in a register. */

    /* Hmm, I already used xmm0, xmm1, xmm2. Let me use xmm3 for 1/3. */
    /* But I haven't set it up. Let me set it up before the outer loop. */

    /* Let me restart the structure slightly. I'll set up xmm3 = 1/3.0 before .Louter. */
    /* For now, let me just inline a movsd of the constant. */
    /* The IEEE 754 double for 1/3 is: 0x3F55555555555555 */
    /* I'll do: */
    movapd  .Lone_third, %xmm3
    mulsd   %xmm3, %xmm0

    movsd   %xmm0, (%r9)    /* B[i] = sum/3 */

    /* advance pointers and index */
    add     $8, %r8
    add     $8, %r9
    dec     %r11
    jne     .Lloop1

    /* ============ Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ============ */
    mov     %rbx, %r11      /* %r11 = remaining interior points */
    mov     %r15, %r8       /* r8 = B + 1*8 = B+8 (we're reading B) */
    mov     %r14, %r9       /* r9 = A + 1*8 = A+8 (we're writing A) */
    add     $8, %r8
    add     $8, %r9

.Lloop2:
    /* Load B[i-1], B[i], B[i+1] */
    movsd   -8(%r8), %xmm0     /* B[i-1] */
    movsd   (%r8),   %xmm1     /* B[i] */
    movsd   8(%r8),  %xmm2     /* B[i+1] */

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0       /* multiply by 1/3 */

    movsd   %xmm0, (%r9)    /* A[i] = sum/3 */

    add     $8, %r8
    add     $8, %r9
    dec     %r11
    jne     .Lloop2

    /* End of one outer step */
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
    .quad   0x3F55555555555555   /* 1/3.0 in double precision */

    .section .note.GNU-stack, "", @progbits

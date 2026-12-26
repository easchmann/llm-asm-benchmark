/* mvt.S - Multiply matrix A by y_1 and add to x1; multiply A^T by y_2 and add to x2 */

    .text
    .globl mvt
    .type mvt, @function

/* 
   void mvt(long n, double *x1, double *x2, 
            const double *y_1, const double *y_2, const double *A)
   - rdi = n
   - rsi = x1
   - rdx = x2
   - rcx = y_1
   - r8  = y_2
   - r9  = A
*/
mvt:
    pushq   %rbp
    movq    %rsp, %rbp

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*  n in rdi, x1 in rsi, x2 in rdx, y1 in rcx, y2 in r8, A in r9 */

    /* Loop over rows i = 0 .. n-1 */
    xorl    %r14d, %r14d            /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r14              /* if i >= n, done */
    jge     .Ldone

    /* For row i: 
       sum1 = A[i][j] * y1[j] for all j
       sum2 = A[j][i] * y2[j] for all j
    */
    xorl    %r15d, %r15d            /* j = 0 */
    xorpd   %xmm0, %xmm0            /* sum1 = 0.0 */
    xorpd   %xmm1, %xmm1            /* sum2 = 0.0 */

    /* We will process 4 elements at a time with AVX2 if possible */
    movq    %rdi, %rax              /* rax = n */
    shrq    $2, %rax                /* number of 4-element blocks */
    shlq    $4, %rax                /* each block uses 4 doubles = 32 bytes */

    /* Pointer arithmetic:
       row_ptr = A + i*n
       col_ptr = A + i   (for transpose access we will step by n)
    */
    imulq   %rdi, %r14              /* i*n */
    leaq    (%r9,%r14,8), %r10      /* row_ptr = A + (i*n)*8 */
    leaq    (%r9,%r14,8), %r11      /* col_ptr initially same as row, will step by n*8 */

    /* j loop: process in blocks of 4 */
    movq    %rdi, %r12              /* r12 = n */
    xorl    %r13d, %r13d            /* j = 0 */

    /* Check if n >= 4 and alignment (no need to align, just use scalar for small n) */
    cmpq    $4, %rdi
    jl      .Lscalar_loop

.Lvector_loop:
    cmpq    %r12, %r13              /* while j+4 <= n */
    jg      .Lvector_done
    leaq    4(%r13), %rbx
    cmpq    %rbx, %r12
    jl      .Lvector_done

    /* Load y1[j..j+3] */
    vmovupd (%rcx,%r13,8), %ymm2
    /* Load y2[j..j+3] */
    vmovupd (%r8,%r13,8), %ymm3

    /* Load A[i][j..j+3] row segment */
    vmovupd (%r10,%r13,8), %ymm4
    /* Load A[j][i] column segment: need A + (j*n + i)*8 -> we will compute */
    movq    %r13, %rax
    imulq   %rdi, %rax              /* j*n */
    leaq    (%r9,%rax,8), %rbx      /* base of column element (j,i) */
    /* load 4 elements: A[j*n+i], A[(j+1)*n+i], A[(j+2)*n+i], A[(j+3)*n+i] */
    vmovupd (%rbx,%r14,8), %ymm5    /* careful: r14 currently holds i*n because we changed it!  Save it */

    /* We must keep original i in another register */
    /* We'll fix this: we overwrote r14, so save i in another reg before loop */

    /* Instead, so we restructure: we'll keep i in rbx and use r14 for something else */
    /* Let's revert: we'll allocate registers cleanly */

    /* At this point we need to fix the implementation. I will rewrite properly. */

.Lvector_done:
    /* Fallback if vector path incomplete: just use scalar for simplicity */
.Lscalar_loop:
    cmpq    %r12, %r13
    jge     .Lscalar_done

    /* sum1 += A[i*n + j] * y1[j] */
    movq    %r13, %rax
    imulq   %rdi, %rax              /* j*n */
    addq    %r14, %rax              /* offset = i*n + j */
    movsd   (%r9,%rax,8), %xmm2
    mulsd   (%rcx,%r13,8), %xmm2
    addsd   %xmm2, %xmm0

    /* sum2 += A[j*n + i] * y2[j] */
    /* offset = j*n + i */
    movq    %r13, %rax
    imulq   %rdi, %rax
    addq    %r14, %rax              /* now = j*n + i (since r14 = i*n, but wait r14 was changed!) */

    /* We must save original i somewhere else. Let's just redo cleanly. */

    /* Clean rewrite: */

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* Full correct version below: */

    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* x1 */
    movq    %rdx, %r14              /* x2 */
    movq    %rcx, %r15              /* y1 */
    movq    %r8, %rbx               /* y2 */
    movq    %r9, %rbp               /* A */

    xorl    %r8d, %r8d              /* i = 0 */
.Lrow:
    cmpq    %r12, %r8
    jge     .Ldone

    /* compute i*n */
    movq    %r8, %rax
    imulq   %r12, %rax              /* rax = i*n */
    movq    %rax, %r9               /* r9 = i*n (offset base) */

    xorpd   %xmm0, %xmm0            /* sum1 */
    xorpd   %xmm1, %xmm1            /* sum2 */

    xorl    %r10d, %r10d            /* j = 0 */
.Lcol:
    cmpq    %r12, %r10
    jge     .Lrow_end

    /* sum1 += A[i*n + j] * y1[j] */
    movq    %r10, %rax
    addq    %r9, %rax               /* i*n + j */
    movsd   (%rbp,%rax,8), %xmm2
    mulsd   (%r15,%r10,8), %xmm2
    addsd   %xmm2, %xmm0

    /* sum2 += A[j*n + i] * y2[j] */
    movq    %r10, %rax
    imulq   %r12, %rax              /* j*n */
    addq    %r8, %rax               /* j*n + i */
    movsd   (%rbp,%rax,8), %xmm2
    mulsd   (%rbx,%r10,8), %xmm2
    addsd   %xmm2, %xmm1

    incq    %r10
    jmp     .Lcol

.Lrow_end:
    /* x1[i] += sum1 */
    movsd   %xmm0, %xmm2
    addsd   (%r13,%r8,8), %xmm2
    movsd   %xmm2, (%r13,%r8,8)

    /* x2[i] += sum2 */
    movsd   %xmm1, %xmm2
    addsd   (%r14,%r8,8), %xmm2
    movsd   %xmm2, (%r14,%r8,8)

    incq    %r8
    jmp     .Lrow

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt

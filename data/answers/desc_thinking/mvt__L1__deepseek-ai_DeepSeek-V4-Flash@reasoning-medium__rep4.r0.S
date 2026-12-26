/* mvt.s - implementation of mvt function */
.globl mvt
.type mvt, @function

mvt:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * rdi = n
     * rsi = x1
     * rdx = x2
     * rcx = y_1
     * r8  = y_2
     * r9  = A
     */
    movq    %rdi, %r10          /* r10 = n */
    movq    %rsi, %r12          /* r12 = x1 */
    movq    %rdx, %r13          /* r13 = x2 */
    movq    %rcx, %r14          /* r14 = y_1 */
    movq    %r8,  %r15          /* r15 = y_2 */
    movq    %r9,  %rbx          /* rbx = A (base) */

    /* Step = n * 8 (bytes per row) */
    movq    %r10, %rax
    shlq    $3, %rax            /* rax = n*8 */
    movq    %rax, %r11          /* r11 = step*/

    /* ============ x1[i] += sum_j A[i*n+j] * y_1[j] ============ */
    xorl    %r8d, %r8d          /* i = 0 */
    movq    %rbx, %r9           /* row_ptr = A */

.Lx1_outer:
    cmpq    %r10, %r8           /* if i >= n, done */
    jge     .Lx1_done

    /* vector accumulator = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* inner loop over j, in blocks of 4 */
    xorl    %ecx, %ecx          /* j = 0 */

.Lx1_inner:
    leaq    4(%rcx), %rax
    cmpq    %r10, %rax          /* if j+4 > n, tail */
    jg      .Lx1_inner_tail

    /* load 4 y_1[j] and 4 A[row_ptr+j] */
    vmovupd (%r14,%rcx,8), %ymm1   /* y_1[j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm2    /* A[i*n+j..+3] */

    vmulpd  %ymm1, %ymm2, %ymm1    /* y_1 * A */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate */

    addq    $4, %rcx
    jmp     .Lx1_inner

.Lx1_inner_tail:
    /* reduce vector accumulator to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0    /* xmm0 = low+high pair sums */
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    /* total scalar in xmm0 */

.Lx1_tail_loop:
    cmpq    %r10, %rcx           /* while j < n */
    jge     .Lx1_tail_done

    /* scalar product */
    vmovsd  (%r9,%rcx,8), %xmm1   /* A[i*n+j] */
    vmovsd  (%r14,%rcx,8), %xmm2  /* y_1[j] */
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lx1_tail_loop

.Lx1_tail_done:
    /* add to x1[i] */
    vmovsd  (%r12,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r8,8)

    /* next row */
    incq    %r8
    addq    %r11, %r9            /* row_ptr += n*8 */
    jmp     .Lx1_outer

.Lx1_done:

    /* ============ x2[i] += sum_j A[j*n+i] * y_2[j] ============ */
    /* Use row-wise approach: for each row j, broadcast y_2[j] */
    xorl    %r8d, %r8d          /* j = 0 */
    movq    %rbx, %r9           /* row_ptr = A */

.Lx2_outer:
    cmpq    %r10, %r8           /* j >= n? */
    jge     .Lx2_done

    /* scalar coeff = y_2[j] */
    vmovsd  (%r15,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   /* broadcast to all lanes */

    /* inner loop over columns i, in blocks of 4 */
    xorl    %ecx, %ecx          /* i = 0 */

.Lx2_inner:
    leaq    4(%rcx), %rax
    cmpq    %r10, %rax          /* i+4 > n? */
    jg      .Lx2_inner_tail

    vmovupd (%r9,%rcx,8), %ymm1   /* A[j*n+i..i+3] */
    vmovupd (%r13,%rcx,8), %ymm2  /* x2[i..i+3] */

    vmulpd  %ymm0, %ymm1, %ymm1   /* coeff * A */
    vaddpd  %ymm1, %ymm2, %ymm2   /* x2 += coeff*A */
    vmovupd %ymm2, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .Lx2_inner

.Lx2_inner_tail:
.Lx2_tail_loop:
    cmpq    %r10, %rcx          /* i < n? */
    jge     .Lx2_tail_done

    vmovsd  (%r9,%rcx,8), %xmm1   /* A[j*n+i] */
    vmovsd  (%r13,%rcx,8), %xmm2  /* x2[i] */
    vmulsd  %xmm0, %xmm1, %xmm1   /* coeff * A */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)

    incq    %rcx
    jmp     .Lx2_tail_loop

.Lx2_tail_done:
    incq    %r8
    addq    %r11, %r9           /* row_ptr += n*8 */
    jmp     .Lx2_outer

.Lx2_done:

    /* Cleanup and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt

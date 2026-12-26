/* long cholesky(long n, double *A)
 *
 * for (j = 0; j < n; j++) {
 *     d = A[j*n+j] - sum_{k<j} A[j*n+k]^2
 *     if (!(d > 0)) return j+1;
 *     d = sqrt(d);
 *     A[j*n+j] = d;
 *     for (i = j+1; i < n; i++) {
 *         s = A[i*n+j] - sum_{k<j} A[i*n+k]*A[j*n+k]
 *         A[i*n+j] = s / d;
 *     }
 * }
 * return 0;
 *
 * Registers:
 *   rdi = n (saved to r12)
 *   rsi = A (saved to r13)
 *   r14 = j
 *   r15 = i
 *   rbx = row base offset (bytes) for current row being processed
 *   rcx = k loop counter
 */

.globl cholesky
.text
cholesky:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx

    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* A */

    xorq %r14, %r14        /* j = 0 */

j_loop:
    cmpq %r12, %r14
    jge done_zero

    /* row j base offset in elements: j*n */
    movq %r14, %rax
    imulq %r12, %rax       /* rax = j*n */
    leaq (%r13,%rax,8), %rbx  /* rbx = &A[j*n]  (pointer to row j start) */

    /* d = A[j*n+j] */
    movq %r14, %rdx
    leaq (%rbx,%rdx,8), %rdx  /* &A[j*n+j] */
    movsd (%rdx), %xmm0       /* xmm0 = d */

    /* sum_{k<j} A[j*n+k]^2 */
    xorq %rcx, %rcx
k_loop1:
    cmpq %r14, %rcx
    jge k_loop1_done
    movsd (%rbx,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    incq %rcx
    jmp k_loop1
k_loop1_done:

    /* if (!(d > 0.0)) return j+1 */
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe fail_return

    sqrtsd %xmm0, %xmm0     /* d = sqrt(d) */
    movsd %xmm0, (%rdx)     /* A[j*n+j] = d */

    /* i loop: i = j+1 .. n-1 */
    leaq 1(%r14), %r15

i_loop:
    cmpq %r12, %r15
    jge i_loop_done

    /* row i base: i*n */
    movq %r15, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %r8   /* r8 = &A[i*n] */

    /* s = A[i*n+j] */
    movsd (%r8,%r14,8), %xmm3

    xorq %rcx, %rcx
k_loop2:
    cmpq %r14, %rcx
    jge k_loop2_done
    movsd (%r8,%rcx,8), %xmm1    /* A[i*n+k] */
    movsd (%rbx,%rcx,8), %xmm4   /* A[j*n+k] */
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm3
    incq %rcx
    jmp k_loop2
k_loop2_done:

    divsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%r14,8)

    incq %r15
    jmp i_loop

i_loop_done:
    incq %r14
    jmp j_loop

done_zero:
    xorq %rax, %rax
    jmp epilogue

fail_return:
    leaq 1(%r14), %rax

epilogue:
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

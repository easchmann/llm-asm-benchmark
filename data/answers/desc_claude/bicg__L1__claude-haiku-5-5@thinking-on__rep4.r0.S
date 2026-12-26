/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Arguments (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *   7th argument r at 8(%rsp) on entry.
 */

    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10            # r = 7th argument (8 + 6*8)

    /* s[0..m-1] = 0 */
    xorpd %xmm0, %xmm0
    xorq  %r11, %r11               # j = 0
.Lzero2:
    leaq  2(%r11), %rax
    cmpq  %rdi, %rax
    jg    .Lzero1
    movupd %xmm0, (%rcx,%r11,8)
    movq  %rax, %r11
    jmp   .Lzero2
.Lzero1:
    cmpq  %rdi, %r11
    jge   .Lzero_done
    movsd %xmm0, (%rcx,%r11,8)
    incq  %r11
    jmp   .Lzero1
.Lzero_done:

    movq  %rdi, %r15
    shlq  $3, %r15                 # r15 = row stride in bytes (m*8)
    xorq  %r12, %r12               # i = 0
    movq  %rdx, %r13               # r13 = pointer to row i of A

.Lrow:
    cmpq  %rsi, %r12
    jge   .Ldone

    movsd (%r10,%r12,8), %xmm7     # xmm7 = r[i]
    unpcklpd %xmm7, %xmm7          # broadcast r[i] to both lanes
    xorpd %xmm2, %xmm2             # 2-lane accumulator for q[i]
    xorq  %r11, %r11               # j = 0

    /* main loop: two columns per iteration */
.Lcol2:
    leaq  2(%r11), %rax
    cmpq  %rdi, %rax
    jg    .Lcol1
    movupd (%r13,%r11,8), %xmm0    # A[i][j..j+1]
    movupd (%r9,%r11,8), %xmm1     # p[j..j+1]
    movapd %xmm0, %xmm3
    mulpd %xmm1, %xmm0             # A * p
    addpd %xmm0, %xmm2             # accumulate q[i]
    movupd (%rcx,%r11,8), %xmm4    # s[j..j+1]
    mulpd %xmm7, %xmm3             # r[i] * A
    addpd %xmm3, %xmm4
    movupd %xmm4, (%rcx,%r11,8)
    movq  %rax, %r11
    jmp   .Lcol2

    /* scalar tail */
.Lcol1:
    cmpq  %rdi, %r11
    jge   .Lcol_done
    movsd (%r13,%r11,8), %xmm0
    movsd (%r9,%r11,8), %xmm1
    movapd %xmm0, %xmm3
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    movsd (%rcx,%r11,8), %xmm4
    mulsd %xmm7, %xmm3
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%r11,8)
    incq  %r11
    jmp   .Lcol1
.Lcol_done:

    /* q[i] = lane0 + lane1 */
    movapd %xmm2, %xmm0
    unpckhpd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r8,%r12,8)

    addq  %r15, %r13               # next row of A
    incq  %r12
    jmp   .Lrow

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits

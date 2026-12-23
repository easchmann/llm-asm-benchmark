/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg r on stack.
 * Uses SSE2 (packed double) for the s-update, scalar code for the q dot
 * products so the summation order matches the reference loop exactly.
 */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    movq    8(%rsp), %r10           # r (7th argument, caller-saved reg)

    pushq   %r12                    # callee-saved registers we use
    pushq   %r13

    # ---- zero s[0 .. m-1] ----
    xorpd   %xmm0, %xmm0
    movq    %rdi, %r11
    andq    $-2, %r11               # m rounded down to even
    xorl    %eax, %eax
zero_vec:
    cmpq    %r11, %rax
    jae     zero_tail
    movupd  %xmm0, (%rcx,%rax,8)
    addq    $2, %rax
    jmp     zero_vec
zero_tail:
    cmpq    %rdi, %rax
    jae     zero_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     zero_tail
zero_done:

    # ---- for each row i ----
    xorq    %r12, %r12              # i = 0
row_loop:
    cmpq    %rsi, %r12
    jae     all_done

    movq    %r12, %rax
    imulq   %rdi, %rax              # i * m
    leaq    (%rdx,%rax,8), %r13     # r13 = &A[i][0]

    # q[i] = sum_j A[i][j] * p[j]   (sequential, scalar)
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
dot_loop:
    cmpq    %rdi, %rax
    jae     dot_done
    movsd   (%r13,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     dot_loop
dot_done:
    movsd   %xmm0, (%r8,%r12,8)

    # s[j] += r[i] * A[i][j]  for all j (vectorized over j)
    movsd   (%r10,%r12,8), %xmm2
    unpcklpd %xmm2, %xmm2           # xmm2 = {r[i], r[i]}

    movq    %rdi, %r11
    andq    $-2, %r11
    xorl    %eax, %eax
axpy_vec:
    cmpq    %r11, %rax
    jae     axpy_tail
    movupd  (%r13,%rax,8), %xmm1    # A[i][j..j+1]
    mulpd   %xmm2, %xmm1            # r[i] * A[i][j..j+1]
    movupd  (%rcx,%rax,8), %xmm3    # s[j..j+1]
    addpd   %xmm1, %xmm3
    movupd  %xmm3, (%rcx,%rax,8)
    addq    $2, %rax
    jmp     axpy_vec
axpy_tail:
    cmpq    %rdi, %rax
    jae     row_next
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   (%rcx,%rax,8), %xmm1
    movsd   %xmm1, (%rcx,%rax,8)
    incq    %rax
    jmp     axpy_tail

row_next:
    incq    %r12
    jmp     row_loop

all_done:
    popq    %r13
    popq    %r12
    ret

    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits

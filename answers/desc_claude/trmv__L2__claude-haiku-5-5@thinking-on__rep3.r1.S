/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y = L * x for an n x n lower-triangular matrix L stored row-major.
 * Only elements with j <= i are read. Uses SSE2 (2-wide packed doubles) for
 * the inner dot products, with a scalar tail for odd-length rows.
 *
 * Register use (System V AMD64):
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *   r8  = i (current row)
 *   r9  = row stride in bytes (n * 8)
 *   r10 = pointer to start of row i of L
 *   r11 = vector loop limit (count rounded down to even)
 *   r12 = count = i + 1 (callee-saved; preserved via push/pop)
 *   rax = j (column index)
 */

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        pushq   %r12                    # r12 is callee-saved: preserve it

        testq   %rdi, %rdi
        jle     .Ldone                  # n <= 0: nothing to do

        movq    %rdi, %r9
        shlq    $3, %r9                 # r9 = n * sizeof(double)
        xorl    %r8d, %r8d              # i = 0
        movq    %rsi, %r10              # r10 = &L[0][0]

.Louter:
        leaq    1(%r8), %r12            # count = i + 1
        movq    %r12, %r11
        andq    $-2, %r11               # vector limit = count & ~1
        xorpd   %xmm0, %xmm0            # two-lane accumulator
        xorl    %eax, %eax              # j = 0

.Lvec:
        cmpq    %r11, %rax
        jae     .Lvecdone
        movupd  (%r10,%rax,8), %xmm1    # L[i][j], L[i][j+1]
        movupd  (%rdx,%rax,8), %xmm2    # x[j], x[j+1]
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0
        addq    $2, %rax
        jmp     .Lvec

.Lvecdone:
        # Horizontal add: xmm0[0] = xmm0[0] + xmm0[1]
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm0

.Ltail:
        cmpq    %r12, %rax
        jae     .Lstore
        movsd   (%r10,%rax,8), %xmm1    # L[i][j]
        mulsd   (%rdx,%rax,8), %xmm1    # * x[j]
        addsd   %xmm1, %xmm0
        incq    %rax
        jmp     .Ltail

.Lstore:
        movsd   %xmm0, (%rcx,%r8,8)     # y[i] = sum
        addq    %r9, %r10               # advance to next row of L
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Louter

.Ldone:
        popq    %r12                    # restore callee-saved r12
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits

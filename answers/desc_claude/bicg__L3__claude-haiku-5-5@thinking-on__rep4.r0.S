# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r (on entry)
#
# For each row i:
#   s[j] += r[i] * A[i][j]   for all j
#   q[i]  = sum_j A[i][j] * p[j]
#
# Uses SSE2 packed double arithmetic (2 lanes) with a scalar tail for odd m.

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        movq    8(%rsp), %r10           # r = 7th argument
        pushq   %r12
        leaq    -1(%rdi), %r12          # r12 = m - 1 (packed loop limit)

        # s[0..m-1] = 0
        xorl    %eax, %eax
        xorpd   %xmm0, %xmm0
.Lzero:
        cmpq    %rdi, %rax
        jge     .Lzero_done
        movsd   %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero
.Lzero_done:

        # Outer loop over rows i = 0 .. n-1
        xorl    %r11d, %r11d            # i = 0
.Louter:
        cmpq    %rsi, %r11
        jge     .Ldone

        movsd   (%r10,%r11,8), %xmm8    # r[i]
        unpcklpd %xmm8, %xmm8           # broadcast r[i] to both lanes
        xorpd   %xmm9, %xmm9            # vector accumulator for q[i]
        xorl    %eax, %eax              # j = 0

        # Packed loop: while j < m-1 (i.e. j and j+1 both valid)
.Lpacked:
        cmpq    %r12, %rax
        jge     .Ltail

        movupd  (%rdx,%rax,8), %xmm1    # A[i][j..j+1]
        movupd  (%rcx,%rax,8), %xmm2    # s[j..j+1]
        movapd  %xmm1, %xmm3
        mulpd   %xmm8, %xmm3            # r[i] * A[i][j..j+1]
        addpd   %xmm3, %xmm2
        movupd  %xmm2, (%rcx,%rax,8)    # s[j..j+1] += ...

        movupd  (%r9,%rax,8), %xmm4     # p[j..j+1]
        mulpd   %xmm1, %xmm4            # A[i][j..j+1] * p[j..j+1]
        addpd   %xmm4, %xmm9

        addq    $2, %rax
        jmp     .Lpacked

        # Scalar tail: at most one element remains
.Ltail:
        cmpq    %rdi, %rax
        jge     .Lrowdone

        movsd   (%rdx,%rax,8), %xmm1    # A[i][j]
        movsd   (%rcx,%rax,8), %xmm2    # s[j]
        movapd  %xmm1, %xmm3
        mulsd   %xmm8, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%rcx,%rax,8)

        movsd   (%r9,%rax,8), %xmm4     # p[j]
        mulsd   %xmm1, %xmm4
        addsd   %xmm4, %xmm9            # lane 0 accumulates the tail

.Lrowdone:
        # Horizontal sum of xmm9 -> xmm0 low lane
        movapd  %xmm9, %xmm0
        unpckhpd %xmm0, %xmm0           # low lane = high lane
        addsd   %xmm9, %xmm0            # low lane = lane0 + lane1
        movsd   %xmm0, (%r8,%r11,8)     # q[i] = result

        # Advance A to the next row: A += m doubles
        leaq    (%rdx,%rdi,8), %rdx
        incq    %r11
        jmp     .Louter

.Ldone:
        popq    %r12
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits

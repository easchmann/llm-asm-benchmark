        .text
        .globl  cholesky
        .type   cholesky, @function

# long cholesky(long n, double *A)
#
# Registers:
#   rdi = n
#   rsi = A
#   r8  = i
#   r9  = j
#   r10 = row stride in bytes (8*n)
#   r11 = address of row i
#   rdx = address of row j
#   rcx = dot-product index k

cholesky:
        movq    %rsi, %r11              # row 0
        leaq    0(,%rdi,8), %r10
        xorl    %r8d, %r8d              # i = 0

.Lrow:
        movq    %rsi, %rdx              # row j, initially row 0
        xorl    %r9d, %r9d              # j = 0

.Lelement:
        # sum = A[i*n+j]; this entry is still an input entry.
        movsd   (%r11,%r9,8), %xmm0

        # sum -= L[i,k] * L[j,k], for k = 0 .. j-1.
        xorl    %ecx, %ecx
        testq   %r9, %r9
        je      .Ldot_done

.Ldot:
        movsd   (%r11,%rcx,8), %xmm1
        mulsd   (%rdx,%rcx,8), %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
        cmpq    %r9, %rcx
        jb      .Ldot

.Ldot_done:
        cmpq    %r9, %r8
        je      .Ldiagonal

        # Off-diagonal element: L[i,j] = sum / L[j,j].
        divsd   (%rdx,%r9,8), %xmm0
        movsd   %xmm0, (%r11,%r9,8)

        addq    %r10, %rdx              # advance to row j+1
        incq    %r9
        jmp     .Lelement

.Ldiagonal:
        # The next leading principal block is positive definite only
        # when this pivot is strictly positive.  The unordered case is
        # also rejected by jbe.
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lnot_positive_definite

        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%r11,%r9,8)     # L[i,i]

        incq    %r8
        addq    %r10, %r11              # advance to row i+1
        cmpq    %rdi, %r8
        jb      .Lrow

        xorl    %eax, %eax              # success
        ret

.Lnot_positive_definite:
        leaq    1(%r8), %rax            # failing zero-based index + 1
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits

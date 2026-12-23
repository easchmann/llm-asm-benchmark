# cholesky.S
# long cholesky(long n, double *A)  -- in-place, row-major, lower triangle.
# Returns 0 on success, or i+1 if the leading (i+1)x(i+1) block is not positive definite.
#
# Register use:
#   rdi = n, rsi = A, r12 = row stride in bytes (n*8)
#   rcx = i (current row), r10 = j (current column), r11 = k (dot-product index)
#   r13 = &A[i][0], r14 = &A[j][0]
#   xmm0 = s, xmm1 = dot-product accumulator, xmm2 = temporary
#
# r12, r13, r14 are callee-saved under the System V ABI, so they are
# pushed on entry and popped on every return path.

        .text
        .globl  cholesky
        .type   cholesky, @function

cholesky:
        push    %r12
        push    %r13
        push    %r14

        mov     %rdi, %r12
        shl     $3, %r12                # r12 = n * 8 (row stride)
        xor     %ecx, %ecx              # i = 0

.Lrow:
        cmp     %rdi, %rcx              # if i >= n: done
        jge     .Ldone

        mov     %rcx, %rax
        imul    %r12, %rax
        add     %rsi, %rax
        mov     %rax, %r13              # r13 = &A[i][0]

        xor     %r10d, %r10d            # j = 0

.Lcol:
        # r14 = &A[j][0]
        mov     %r10, %rax
        imul    %r12, %rax
        add     %rsi, %rax
        mov     %rax, %r14

        # xmm1 = sum_{k<j} A[i][k] * A[j][k]
        xorpd   %xmm1, %xmm1
        xor     %r11d, %r11d            # k = 0
.Lk:
        cmp     %r10, %r11
        jge     .Lkdone
        movsd   (%r13,%r11,8), %xmm2
        mulsd   (%r14,%r11,8), %xmm2
        addsd   %xmm2, %xmm1
        inc     %r11
        jmp     .Lk
.Lkdone:
        # s = A[i][j] - dot
        movsd   (%r13,%r10,8), %xmm0
        subsd   %xmm1, %xmm0

        cmp     %rcx, %r10              # j == i ?
        je      .Ldiag

        # Off-diagonal: L[i][j] = s / L[j][j]
        divsd   (%r14,%r10,8), %xmm0
        movsd   %xmm0, (%r13,%r10,8)
        inc     %r10
        jmp     .Lcol

.Ldiag:
        # Diagonal: require s > 0, then L[i][i] = sqrt(s)
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0            # ja taken iff s > 0 (false for NaN)
        ja      .Lok
        lea     1(%rcx), %rax           # fail: return i + 1
        jmp     .Lret

.Lok:
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%r13,%r10,8)   # r10 == i here
        inc     %rcx
        jmp     .Lrow

.Ldone:
        xor     %eax, %eax              # return 0

.Lret:
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits

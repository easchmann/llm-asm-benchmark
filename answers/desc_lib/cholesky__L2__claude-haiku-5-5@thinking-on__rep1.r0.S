# cholesky(long n, double *A)
# In-place Cholesky factorization A = L L^T (row-major, lower triangle).
# Returns 0 on success, or k+1 where k is the first failing leading minor.

        .text
        .globl  cholesky
        .type   cholesky, @function

cholesky:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r8                # r8  = n
        movq    %rsi, %r9                # r9  = A base
        xorl    %r10d, %r10d             # r10 = j

.Lj_loop:
        cmpq    %r8, %r10
        jge     .Ldone

        # r11 = &A[j][0]
        movq    %r10, %rax
        imulq   %r8, %rax
        leaq    (%r9,%rax,8), %r11

        # xmm0 = A[j][j] - sum_{k<j} A[j][k]^2
        movsd   (%r11,%r10,8), %xmm0
        xorl    %ecx, %ecx               # k = 0
.Lsq_loop:
        cmpq    %r10, %rcx
        jge     .Lsq_done
        movsd   (%r11,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Lsq_loop
.Lsq_done:
        # Fail if !(s > 0); ucomisd sets CF/ZF on unordered too, so jbe catches NaN.
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jbe     .Lfail

        sqrtsd  %xmm0, %xmm0             # d = sqrt(s)
        movsd   %xmm0, (%r11,%r10,8)    # A[j][j] = d
        movapd  %xmm0, %xmm3             # xmm3 = d (preserved across inner loops)

        # for i = j+1 .. n-1
        leaq    1(%r10), %r12
.Li_loop:
        cmpq    %r8, %r12
        jge     .Lj_next

        # r13 = &A[i][0]
        movq    %r12, %rax
        imulq   %r8, %rax
        leaq    (%r9,%rax,8), %r13

        movsd   (%r13,%r10,8), %xmm0     # xmm0 = A[i][j]
        xorl    %ecx, %ecx               # k = 0
.Lk_loop:
        cmpq    %r10, %rcx
        jge     .Lk_done
        movsd   (%r13,%rcx,8), %xmm1     # A[i][k]
        mulsd   (%r11,%rcx,8), %xmm1     # * A[j][k]
        subsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Lk_loop
.Lk_done:
        divsd   %xmm3, %xmm0             # L_ij = t / L_jj
        movsd   %xmm0, (%r13,%r10,8)
        incq    %r12
        jmp     .Li_loop

.Lj_next:
        incq    %r10
        jmp     .Lj_loop

.Ldone:
        xorl    %eax, %eax
        jmp     .Lret

.Lfail:
        leaq    1(%r10), %rax            # return j+1

.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits

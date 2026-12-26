        .section .rodata
        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .text
        .p2align 4
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # r12 = n
        movq    %rsi, %r13              # r13 = A
        movq    %rdx, %r14              # r14 = ipiv
        xorl    %r15d, %r15d            # info = 0
        xorl    %ebx, %ebx              # k = 0

        testq   %r12, %r12
        jle     .Lreturn

.Lcolumn_loop:
        # Select the pivot.  Strictly greater comparisons preserve the
        # smallest row index when several magnitudes are equal.
        movq    %rbx, %rbp              # p = k
        movq    %rbx, %rax
        imulq   %r12, %rax
        addq    %rbx, %rax
        movsd   (%r13,%rax,8), %xmm0    # A[k][k]
        andpd   .Labs_mask(%rip), %xmm0 # current largest magnitude

        leaq    1(%rbx), %rcx           # i = k + 1
.Lpivot_test:
        cmpq    %r12, %rcx
        jge     .Lpivot_done

        movq    %rcx, %rax
        imulq   %r12, %rax
        addq    %rbx, %rax
        movsd   (%r13,%rax,8), %xmm1    # A[i][k]
        andpd   .Labs_mask(%rip), %xmm1

        ucomisd %xmm0, %xmm1
        jbe     .Lpivot_next            # also handles unordered comparisons
        movapd  %xmm1, %xmm0
        movq    %rcx, %rbp              # p = i
.Lpivot_next:
        incq    %rcx
        jmp     .Lpivot_test

.Lpivot_done:
        movq    %rbp, (%r14,%rbx,8)     # ipiv[k] = p

        # Load A[p][k] and test whether it is nonzero.  Shifting the raw
        # representation left by one treats both +0 and -0 as zero.
        movq    %rbp, %rax
        imulq   %r12, %rax
        addq    %rbx, %rax
        movsd   (%r13,%rax,8), %xmm2
        movq    %xmm2, %rax
        addq    %rax, %rax
        jz      .Lsingular_pivot

        # Swap complete rows k and p, if necessary.
        cmpq    %rbx, %rbp
        je      .Lafter_swap

        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %rsi     # row k
        movq    %rbp, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %rdi     # row p

        xorl    %ecx, %ecx              # j = 0
.Lswap_loop:
        cmpq    %r12, %rcx
        jge     .Lafter_swap
        movsd   (%rsi,%rcx,8), %xmm0
        movsd   (%rdi,%rcx,8), %xmm1
        movsd   %xmm1, (%rsi,%rcx,8)
        movsd   %xmm0, (%rdi,%rcx,8)
        incq    %rcx
        jmp     .Lswap_loop

.Lafter_swap:
        # Divide entries below the pivot by A[k][k].
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %r8      # row k
        movsd   (%r8,%rbx,8), %xmm2     # pivot

        leaq    1(%rbx), %rcx           # i = k + 1
.Ldivide_loop:
        cmpq    %r12, %rcx
        jge     .Lupdate

        movq    %rcx, %rax
        imulq   %r12, %rax
        addq    %rbx, %rax
        leaq    (%r13,%rax,8), %rdx
        movsd   (%rdx), %xmm0
        divsd   %xmm2, %xmm0
        movsd   %xmm0, (%rdx)

        incq    %rcx
        jmp     .Ldivide_loop

.Lsingular_pivot:
        testq   %r15, %r15
        jne     .Lupdate
        leaq    1(%rbx), %r15           # info = k + 1

.Lupdate:
        # Trailing submatrix update.  The multiplicand A[i][k] remains
        # unchanged throughout the inner loop and is loaded once per row.
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %r8      # row k

        leaq    1(%rbx), %r9            # i = k + 1
.Lupdate_i_loop:
        cmpq    %r12, %r9
        jge     .Lcolumn_done

        movq    %r9, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %r10     # row i
        movsd   (%r10,%rbx,8), %xmm3    # A[i][k]

        leaq    1(%rbx), %r11           # j = k + 1
.Lupdate_j_loop:
        cmpq    %r12, %r11
        jge     .Lupdate_next_i

        movsd   (%r10,%r11,8), %xmm0    # A[i][j]
        movsd   (%r8,%r11,8), %xmm1     # A[k][j]
        mulsd   %xmm3, %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm0, (%r10,%r11,8)

        incq    %r11
        jmp     .Lupdate_j_loop

.Lupdate_next_i:
        incq    %r9
        jmp     .Lupdate_i_loop

.Lcolumn_done:
        incq    %rbx
        cmpq    %r12, %rbx
        jl      .Lcolumn_loop

.Lreturn:
        movq    %r15, %rax
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits

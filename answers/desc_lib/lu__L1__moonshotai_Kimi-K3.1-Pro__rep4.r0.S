    .text
    .globl lu
    .type lu, @function

lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = A
    movq    %rdx, %r14              # r14 = ipiv
    xorl    %r15d, %r15d            # r15 = k = 0
    xorl    %ebp, %ebp              # rbp = info = 0

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7             # low double: absolute-value mask

.Lcolumn_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    # Find the pivot in column k.
    # xmm0 = largest absolute value found so far, rbx = its row.
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    movsd   (%r13,%rax,8), %xmm0     # A[k][k]
    andpd   %xmm7, %xmm0

    movq    %r15, %rbx              # p = k
    leaq    1(%r15), %rcx           # i = k + 1

.Lpivot_loop:
    cmpq    %r12, %rcx
    jge     .Lpivot_done

    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    movsd   (%r13,%rax,8), %xmm1     # A[i][k]
    andpd   %xmm7, %xmm1

    # Update only on a strict improvement, preserving the smallest
    # row index when several rows have the same absolute value.
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_next
    movsd   %xmm1, %xmm0
    movq    %rcx, %rbx

.Lpivot_next:
    incq    %rcx
    jmp     .Lpivot_loop

.Lpivot_done:
    movq    %rbx, (%r14,%r15,8)      # ipiv[k] = p

    # Load A[p][k] before any possible row swap.
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    movsd   (%r13,%rax,8), %xmm2

    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lpivot_nonzero          # NaN compares unequal to zero
    jne     .Lpivot_nonzero

    # Zero pivot: record the first singular column, but still perform
    # the trailing update specified by the algorithm.
    testq   %rbp, %rbp
    jne     .Lupdate_setup
    leaq    1(%r15), %rbp
    jmp     .Lupdate_setup

.Lpivot_nonzero:
    cmpq    %r15, %rbx
    je      .Lswap_done

    # Swap rows k and p, including all n columns.
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi      # rsi = row k

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi      # rdi = row p

    xorl    %ecx, %ecx               # j = 0
.Lswap_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lswap_loop

.Lswap_done:
    # Form row k's address and load its (nonzero) diagonal pivot.
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi
    movsd   (%rsi,%r15,8), %xmm2

    leaq    1(%r15), %rbx            # i = k + 1

.Ldivide_loop:
    cmpq    %r12, %rbx
    jge     .Lupdate_setup

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi      # row i
    movsd   (%rdi,%r15,8), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdi,%r15,8)

    incq    %rbx
    jmp     .Ldivide_loop

.Lupdate_setup:
    # rsi = row k, used by every trailing-row update.
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi

    leaq    1(%r15), %rbx            # i = k + 1

.Lupdate_row_loop:
    cmpq    %r12, %rbx
    jge     .Lnext_column

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi      # rdi = row i

    movsd   (%rdi,%r15,8), %xmm3     # xmm3 = A[i][k]
    leaq    1(%r15), %rcx            # j = k + 1

.Lupdate_column_loop:
    cmpq    %r12, %rcx
    jge     .Lnext_row

    movsd   (%rdi,%rcx,8), %xmm0
    movapd  %xmm3, %xmm1
    mulsd   (%rsi,%rcx,8), %xmm1     # A[i][k] * A[k][j]
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)

    incq    %rcx
    jmp     .Lupdate_column_loop

.Lnext_row:
    incq    %rbx
    jmp     .Lupdate_row_loop

.Lnext_column:
    incq    %r15
    jmp     .Lcolumn_loop

.Ldone:
    movq    %rbp, %rax

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits

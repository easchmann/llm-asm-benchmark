# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
.globl lu
.text
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # rdi = n, rsi = A, rdx = ipiv
    movq %rdi, %rbx        # rbx = n
    movq %rsi, %r12        # r12 = A
    movq %rdx, %r13        # r13 = ipiv

    xorq %r15, %r15        # r15 = result (0 default)
    movq $-1, %rbp          # rbp = flag: -1 means no zero pivot found yet

    xorq %r14, %r14        # r14 = k
.k_loop:
    cmpq %rbx, %r14
    jge .done

    # find pivot: row with max |A[i*n+k]| for i in [k, n-1]
    movq %r14, %rcx        # rcx = i = k
    movq %r14, %r8         # r8 = best_row = k
    # load A[k*n+k] -> xmm0 best value (abs)
    movq %r14, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    movsd (%r12,%rax,8), %xmm0
    andpd .absmask(%rip), %xmm0   # best = abs

.pivot_search:
    incq %rcx
    cmpq %rbx, %rcx
    jge .pivot_found

    movq %rcx, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    movsd (%r12,%rax,8), %xmm1
    andpd .absmask(%rip), %xmm1

    ucomisd %xmm0, %xmm1
    jbe .pivot_search
    movsd %xmm1, %xmm0
    movq %rcx, %r8
    jmp .pivot_search

.pivot_found:
    # store ipiv[k] = r8
    movq %r8, (%r13,%r14,8)

    # swap row k and row r8 (full rows, n elements each)
    cmpq %r14, %r8
    je .no_swap

    movq %r14, %rax
    imulq %rbx, %rax        # rax = k*n
    movq %r8, %rcx
    imulq %rbx, %rcx        # rcx = r8*n

    leaq (%r12,%rax,8), %r9   # r9 = &A[k*n]
    leaq (%r12,%rcx,8), %r10  # r10 = &A[r8*n]

    xorq %rdx, %rdx
.swap_loop:
    cmpq %rbx, %rdx
    jge .no_swap
    movsd (%r9,%rdx,8), %xmm2
    movsd (%r10,%rdx,8), %xmm3
    movsd %xmm3, (%r9,%rdx,8)
    movsd %xmm2, (%r10,%rdx,8)
    incq %rdx
    jmp .swap_loop

.no_swap:
    # check pivot value A[k*n+k]
    movq %r14, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    movsd (%r12,%rax,8), %xmm0   # xmm0 = pivot value
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm0
    jne .nonzero_pivot
    # it's zero: record failure if first time, move to next k without elimination
    cmpq $-1, %rbp
    jne .after_elim
    leaq 1(%r14), %rbp           # rbp = k+1 (will store into r15 later)
    jmp .after_elim

.nonzero_pivot:
    # eliminate rows k+1..n-1
    movq %r14, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    leaq (%r12,%rax,8), %r9      # r9 = &A[k*n+k]  (pivot row, col k)
    # pivot value already in xmm0

    movq %r14, %rdi
    incq %rdi                    # rdi = i, start at k+1
.row_loop:
    cmpq %rbx, %rdi
    jge .after_elim

    movq %rdi, %rax
    imulq %rbx, %rax
    addq %r14, %rax
    leaq (%r12,%rax,8), %r10     # r10 = &A[i*n+k]

    movsd (%r10), %xmm1          # xmm1 = A[i][k]
    divsd %xmm0, %xmm1           # factor = A[i][k] / pivot
    movsd %xmm1, (%r10)          # store factor into A[i][k]

    # inner loop: j = k+1 .. n-1 : A[i][j] -= factor * A[k][j]
    movq %r14, %rsi
    incq %rsi                    # rsi = j, start at k+1
.col_loop:
    cmpq %rbx, %rsi
    jge .row_done

    movq %rdi, %rax
    imulq %rbx, %rax
    addq %rsi, %rax
    leaq (%r12,%rax,8), %r8      # &A[i*n+j]

    movq %r14, %rax
    imulq %rbx, %rax
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rcx     # &A[k*n+j]

    movsd (%r8), %xmm2           # A[i][j]
    movsd (%rcx), %xmm3          # A[k][j]
    mulsd %xmm1, %xmm3           # factor * A[k][j]
    subsd %xmm3, %xmm2
    movsd %xmm2, (%r8)

    incq %rsi
    jmp .col_loop

.row_done:
    incq %rdi
    jmp .row_loop

.after_elim:
    incq %r14
    jmp .k_loop

.done:
    cmpq $-1, %rbp
    je .return_zero
    movq %rbp, %r15
    jmp .finish
.return_zero:
    xorq %r15, %r15
.finish:
    movq %r15, %rax

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type lu, @function

lu:
    # Arguments: rdi = n, rsi = A, rdx = ipiv
    # Returns: info in rax

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $56, %rsp

    xorl %r12d, %r12d       # info = 0 (r12)
    testq %rdi, %rdi
    jle .Lreturn

    movq %rdi, %r14         # maintain n in r14 (callee-save)
    movq %rsi, %r13         # maintain A in r13 (callee-save)
    movq %rdx, %r15         # maintain ipiv in r15 (callee-save)

    xorl %ebx, %ebx         # k = 0 (r12 is info, rbx is k)

.Lk_loop:
    # Find pivot: p = max |A[i][k]| for i >= k
    movq %rbx, %rcx         # p = k
    movq %rbx, %rax         # i = k
    mulq %r14               # rax = k * n
    addq %rbx, %rax         # rax = k*n + k
    leaq (%r13,%rax,8), %r8 # &A[k][k]
    movsd (%r8), %xmm0      # max_val = |A[k][k]|
    andpd .Labs_mask(%rip), %xmm0
    movq %rbx, %r9          # pivot_row = k

    leaq 1(%rbx), %rcx      # i = k+1
    cmpq %r14, %rcx
    jge .Lpivot_done

    movq %rcx, %rdx         # i
.Lfind_pivot_loop:
    movq %rdx, %rax
    mulq %r14               # rax = i*n
    addq %rbx, %rax         # rax = i*n + k
    leaq (%r13,%rax,8), %r8 # &A[i][k]
    movsd (%r8), %xmm1
    andpd .Labs_mask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lpivot_not_better
    movsd %xmm1, %xmm0      # update max
    movq %rdx, %rcx         # p = i
.Lpivot_not_better:
    incq %rdx
    cmpq %r14, %rdx
    jl .Lfind_pivot_loop

.Lpivot_done:
    # ipiv[k] = p
    movq %rcx, (%r15,%rbx,8)

    # Check if A[p][k] != 0
    movq %rcx, %rax
    mulq %r14
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne .Ldo_pivot

    # A[p][k] == 0, set info if info == 0
    testq %r12, %r12
    jne .Lafter_pivot_check
    leaq 1(%rbx), %r12      # info = k+1
    jmp .Lafter_pivot_check

.Ldo_pivot:
    # Swap rows k and p
    cmpq %rbx, %rcx
    je .Lno_swap

    # swap rows k and p across all n columns
    xorl %edx, %edx         # j = 0
.Lswap_loop:
    # A[k][j] = A[k*n + j]
    movq %rbx, %rax
    mulq %r14
    addq %rdx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm0

    # A[p][j] = A[p*n + j]
    movq %rcx, %rax
    mulq %r14
    addq %rdx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm1

    movsd %xmm1, (%r8)
    movsd %xmm0, (%r9)
    incq %rdx
    cmpq %r14, %rdx
    jl .Lswap_loop

.Lno_swap:
    # Scale column k below pivot: A[i][k] /= A[k][k]
    movq %rbx, %rax
    mulq %r14
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm3      # pivot value

    leaq 1(%rbx), %rcx      # i = k+1
    cmpq %r14, %rcx
    jge .Lafter_scale

.Lscale_loop:
    # A[i][k] = A[i*n + k]
    movq %rcx, %rax
    mulq %r14
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm0
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r9)
    incq %rcx
    cmpq %r14, %rcx
    jl .Lscale_loop

.Lafter_scale:

.Lafter_pivot_check:
    # Update trailing submatrix:
    # for i = k+1 to n-1:
    #   for j = k+1 to n-1:
    #     A[i][j] -= A[i][k] * A[k][j]

    leaq 1(%rbx), %rcx      # i = k+1
    cmpq %r14, %rcx
    jge .Lk_next

    # Precompute A[i][k] for current i
.Lupdate_i_loop:
    # Compute A[i][k] = A[i*n + k]
    movq %rcx, %rax
    mulq %r14
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm4      # A[i][k]

    # A[k][j] = A[k*n + j]
    movq %rbx, %rax
    mulq %r14
    addq %rbx, %rax
    addq %rbx, %rax         # A[k*n + k + j], but we need J from k+1
    # Actually adjust: for j loop, compute base

    leaq 1(%rbx), %rdx      # j = k+1
.Lupdate_j_loop:
    # A[i][j] -= A[i][k] * A[k][j]
    # Compute A[k][j] = A[k*n + j]
    movq %rbx, %rax
    mulq %r14
    addq %rdx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm5

    # Compute A[i][j] = A[i*n + j]
    movq %rcx, %rax
    mulq %r14
    addq %rdx, %rax
    leaq (%r13,%rax,8), %r10

    movsd (%r10), %xmm0
    mulsd %xmm4, %xmm5
    subsd %xmm5, %xmm0
    movsd %xmm0, (%r10)

    incq %rdx
    cmpq %r14, %rdx
    jl .Lupdate_j_loop

    incq %rcx
    cmpq %r14, %rcx
    jl .Lupdate_i_loop

.Lk_next:
    incq %rbx
    cmpq %r14, %rbx
    jl .Lk_loop

.Lreturn:
    movq %r12, %rax         # return info
    addq $56, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .size lu, .-lu

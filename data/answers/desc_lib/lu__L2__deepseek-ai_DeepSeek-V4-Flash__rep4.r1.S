# lu.S
# long lu(long n, double *A, long *ipiv)
# System V AMD64 calling convention
# Registers:
#   rdi = n, rsi = A, rdx = ipiv
#   r12 = n, r13 = A, r14 = ipiv
#   r15 = k (loop index)
#   rbx = return value (first zero pivot + 1, or 0)

    .text
    .globl lu
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # ipiv

    xorl    %r15d, %r15d        # k = 0
    xorl    %ebx, %ebx          # first_zero = 0

.Louter:
    cmpq    %r12, %r15          # if k >= n, done
    jge     .Ldone

    # ---- Find pivot: max |A[i*n + k]| for i >= k ----
    movq    %r15, %rbp          # best_idx = k
    movq    %r15, %rax
    imulq   %r12, %rax          # k*n
    addq    %r15, %rax          # k*n + k
    leaq    (%r13,%rax,8), %rcx # &A[k][k]
    movsd   (%rcx), %xmm0       # pivot_val = A[k][k]
    andpd   .Labs_mask(%rip), %xmm0  # |pivot_val|
    movq    %r15, %r8           # i = k+1
    incq    %r8
    cmpq    %r12, %r8
    jge     .Lpivot_found

.Lpivot_loop:
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm1
    andpd   .Labs_mask(%rip), %xmm1
    comisd  %xmm0, %xmm1
    jbe     .Lpivot_next
    movapd  %xmm1, %xmm0
    movq    %r8, %rbp
.Lpivot_next:
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lpivot_loop

.Lpivot_found:
    # Store ipiv[k] = best_idx
    movq    %rbp, (%r14,%r15,8)

    # Check if pivot is zero
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0      # pivot value
    xorpd   %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je      .Lzero_pivot

    # If best_idx != k, swap rows k and best_idx
    cmpq    %r15, %rbp
    je      .Lno_swap

    # swap row k and row best_idx
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi   # row k start
    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi   # row best_idx start
    movq    %r12, %rcx            # column count
.Lswap_loop:
    movsd   (%rdi), %xmm2
    movsd   (%rsi), %xmm3
    movsd   %xmm3, (%rdi)
    movsd   %xmm2, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lswap_loop

.Lno_swap:
    # Now compute L and U for column k
    # Get pivot value (after possible swap)
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rcx  # &A[k][k]
    movsd   (%rcx), %xmm0        # pivot

    # For i = k+1 .. n-1
    movq    %r15, %rbp           # i = k+1
    incq    %rbp
    cmpq    %r12, %rbp
    jge     .Lcontinue_outer

.Lrow_loop:
    # pointer to A[i][k]
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm1        # A[i][k]
    divsd   %xmm0, %xmm1         # factor = A[i][k] / pivot
    movsd   %xmm1, (%rdx)        # store L

    # Update row i: for j = k+1 .. n-1
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdi   # row i start (at j=k)
    addq    $8, %rdi              # start at j=k+1

    # row k start (at j=k+1)
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rsi
    addq    $8, %rsi

    # Number of elements to update = n - k - 1
    movq    %r12, %rcx
    subq    %r15, %rcx
    decq    %rcx
    cmpq    $0, %rcx
    jle     .Lnext_row

.Lupdate_loop:
    movsd   (%rdi), %xmm2
    movsd   (%rsi), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lupdate_loop

.Lnext_row:
    incq    %rbp
    cmpq    %r12, %rbp
    jl      .Lrow_loop

    jmp     .Lcontinue_outer

.Lzero_pivot:
    # Record first zero pivot if not already set
    cmpq    $0, %rbx
    jne     .Lcontinue_outer
    leaq    1(%r15), %rbx       # k+1

.Lcontinue_outer:
    incq    %r15
    jmp     .Louter

.Ldone:
    movq    %rbx, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

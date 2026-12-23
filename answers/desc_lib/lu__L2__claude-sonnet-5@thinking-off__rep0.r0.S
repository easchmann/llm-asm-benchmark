# long lu(long n, double *A, long *ipiv)
#
# Partial-pivoting LU decomposition, row-major n x n matrix A.
# ipiv[k] = row index to swap with row k at step k.
# Returns 1-based index (k+1) of first zero pivot, or 0 if none.
#
# Calling convention (System V AMD64):
#   rdi = n
#   rsi = A
#   rdx = ipiv
#
# Register usage:
#   r8  = n (saved)
#   r9  = A (saved)
#   r10 = ipiv (saved)
#   r11 = k (current step)
#   r12 = result (first zero pivot index+1, or 0)
#   r13 = n*8 (row stride in bytes)
#
.globl lu
.text
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r8          # n
    mov %rsi, %r9          # A
    mov %rdx, %r10         # ipiv
    lea 0(,%r8,8), %r13    # r13 = n*8 (row stride bytes)
    xor %r12, %r12         # result = 0

    xor %r11, %r11         # k = 0
.Lk_loop:
    cmp %r8, %r11
    jge .Ldone             # k >= n -> done

    # find pivot row: i from k to n-1, maximize |A[i*n+k]|
    # rowptr for row k: r9 + k*r13... but r13 is n*8, row i start = r9 + i*r13
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax           # rax = &A[k*n] = base of row k
    mov %r11, %rcx
    shl $3, %rcx             # rcx = k*8 offset within row
    add %rcx, %rax           # rax = &A[k*n+k]

    # best = |A[k*n+k]|, bestrow = k
    movsd (%rax), %xmm0
    movapd %xmm0, %xmm1
    # abs: use bitwise and with mask (clear sign bit)
    movq %xmm0, %rbx
    btr $63, %rbx
    movq %rbx, %xmm1       # xmm1 = |A[k,k]|

    mov %r11, %r14          # bestrow = k
    mov %r11, %r15          # i = k
    mov %rax, %rbp          # rbp = pointer to A[i*n+k], starts at row k

.Lfind_loop:
    inc %r15
    cmp %r8, %r15
    jge .Lfind_done
    add %r13, %rbp          # advance to next row's column k element
    movsd (%rbp), %xmm2
    movq %xmm2, %rbx
    btr $63, %rbx
    movq %rbx, %xmm2        # xmm2 = |A[i,k]|
    ucomisd %xmm1, %xmm2
    jbe .Lfind_loop
    # new max
    movapd %xmm2, %xmm1
    mov %r15, %r14           # bestrow = i
    jmp .Lfind_loop

.Lfind_done:
    # store ipiv[k] = bestrow
    mov %r14, (%r10, %r11, 8)

    # swap row k and row bestrow (full rows, n elements), if different
    cmp %r11, %r14
    je .Lcheck_pivot

    # rowk ptr = r9 + k*r13 ; rowp ptr = r9 + bestrow*r13
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax            # rax = row k base
    mov %r14, %rcx
    imul %r13, %rcx
    add %r9, %rcx            # rcx = row bestrow base

    xor %rbx, %rbx           # column index j = 0
.Lswap_loop:
    cmp %r8, %rbx
    jge .Lswap_done
    movsd (%rax, %rbx, 8), %xmm0
    movsd (%rcx, %rbx, 8), %xmm1
    movsd %xmm1, (%rax, %rbx, 8)
    movsd %xmm0, (%rcx, %rbx, 8)
    inc %rbx
    jmp .Lswap_loop
.Lswap_done:

.Lcheck_pivot:
    # pivot element now at A[k*n + k] (row k, since we swapped)
    mov %r11, %rax
    imul %r13, %rax
    add %r9, %rax
    mov %r11, %rcx
    shl $3, %rcx
    add %rcx, %rax           # rax = &A[k*n+k]
    movsd (%rax), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne .Ldo_elim
    # pivot is zero: record first failure, skip elimination for this k
    cmp $0, %r12
    jne .Lnext_k
    lea 1(%r11), %r12
    jmp .Lnext_k

.Ldo_elim:
    # pivotval = A[k,k]
    movsd (%rax), %xmm7      # xmm7 = pivot value, keep across loop

    # for i = k+1 .. n-1:
    #   rowi = &A[i*n]
    #   factor = A[i,k] / pivot
    #   A[i,k] = factor
    #   for j = k+1..n-1: A[i,j] -= factor * A[k,j]
    mov %r11, %r15
    inc %r15                  # i = k+1

    mov %r11, %rbx
    imul %r13, %rbx
    add %r9, %rbx              # rbx = row k base (pointer), constant through loop

.Lrow_loop:
    cmp %r8, %r15
    jge .Lnext_k

    mov %r15, %rax
    imul %r13, %rax
    add %r9, %rax              # rax = row i base

    movsd (%rax, %r11, 8), %xmm0   # A[i,k]
    divsd %xmm7, %xmm0             # factor
    movsd %xmm0, (%rax, %r11, 8)   # store factor into A[i,k]

    # broadcast factor into xmm2 (packed) for AVX, use scalar fallback with AVX2
    vbroadcastsd %xmm0, %ymm2

    # j from k+1 to n-1, vectorized with AVX2 (4 doubles at a time)
    mov %r11, %rcx
    inc %rcx                   # j = k+1

    mov %r8, %rdx
    sub %rcx, %rdx              # remaining = n - j
    cmp $4, %rdx
    jl .Lrow_scalar

.Lrow_vec:
    mov %r8, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .Lrow_scalar

    vmovupd (%rbx, %rcx, 8), %ymm3     # A[k, j..j+3]
    vmovupd (%rax, %rcx, 8), %ymm4     # A[i, j..j+3]
    vmulpd %ymm2, %ymm3, %ymm5
    vsubpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax, %rcx, 8)
    add $4, %rcx
    jmp .Lrow_vec

.Lrow_scalar:
    cmp %r8, %rcx
    jge .Lrow_next
    movsd (%rbx, %rcx, 8), %xmm3
    mulsd %xmm0, %xmm3
    movsd (%rax, %rcx, 8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lrow_scalar

.Lrow_next:
    inc %r15
    jmp .Lrow_loop

.Lnext_k:
    inc %r11
    jmp .Lk_loop

.Ldone:
    mov %r12, %rax
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

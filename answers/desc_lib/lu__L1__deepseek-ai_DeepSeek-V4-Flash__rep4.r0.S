.text
.globl lu

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv

lu:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r15         # n
    movq %rsi, %r12         # A
    movq %rdx, %r13         # ipiv

    xorl %r14d, %r14d       # info = 0

    # Loop over columns k = 0 to n-1
    xorl %ebx, %ebx         # k = 0
.Lk_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # Find pivot: p = k, max = |A[k][k]|
    movq %rbx, %r9          # p = k
    movq %rbx, %rax
    imulq %r15, %rax        # k*n
    leaq (%r12,%rax,8), %rcx  # &A[k][k]
    movsd (%rcx), %xmm0
    andpd .Labs_mask(%rip), %xmm0   # |A[k][k]|
    movq %rbx, %r8          # i = k

    # Search for largest |A[i][k]| for i >= k
    leaq (%r12,%rax,8), %rdx  # &A[k][k] (start of column k)
    movq %rbx, %rdi         # i = k
    incq %rdi               # i = k+1
.Lfind_pivot:
    cmpq %r15, %rdi
    jge .Lpivot_found
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    leaq (%r12,%rax,8), %rax
    movsd (%rax), %xmm1
    andpd .Labs_mask(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lno_update
    movdqa %xmm1, %xmm0
    movq %rdi, %r9          # p = i
.Lno_update:
    incq %rdi
    jmp .Lfind_pivot
.Lpivot_found:

    # ipiv[k] = p
    movq %r9, (%r13,%rbx,8)

    # Check if A[p][k] != 0
    movq %r9, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    leaq (%r12,%rax,8), %rax
    movsd (%rax), %xmm2
    pxor %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp .Lcheck_info          # if NaN (unlikely) treat as zero
    jne .Lnonzero_pivot

.Lzero_pivot:
    # A[p][k] == 0
    cmpq $0, %r14
    jne .Lskip_update
    movq %rbx, %rax
    incq %rax
    movq %rax, %r14          # info = k+1
.Lskip_update:
    jmp .Ldo_updates

.Lcheck_info:
    # NaN case: treat as zero
    cmpq $0, %r14
    jne .Ldo_updates_no_pivot
    movq %rbx, %rax
    incq %rax
    movq %rax, %r14
    jmp .Ldo_updates_no_pivot

.Lnonzero_pivot:
    # Swap rows k and p if p != k
    cmpq %rbx, %r9
    je .Lno_swap

    # Swap row k and row p (all n columns)
    movq %rbx, %rax
    imulq %r15, %rax        # k*n
    movq %r9, %rcx
    imulq %r15, %rcx        # p*n
    leaq (%r12,%rax,8), %rsi  # &A[k][0]
    leaq (%r12,%rcx,8), %rdi  # &A[p][0]
    xorl %ecx, %ecx         # j = 0
.Lswap_loop:
    cmpq %r15, %rcx
    jge .Lswap_done
    movsd (%rsi,%rcx,8), %xmm0
    movsd (%rdi,%rcx,8), %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .Lswap_loop
.Lswap_done:

.Lno_swap:
    # Compute multipliers: for i = k+1 .. n-1: A[i][k] /= A[k][k]
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %rcx  # &A[k][0]
    movsd (%rcx,%rbx,8), %xmm0  # A[k][k]
    movq %rbx, %rdi
    incq %rdi               # i = k+1
.Lscale_loop:
    cmpq %r15, %rdi
    jge .Lscale_done
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    leaq (%r12,%rax,8), %rax
    movsd (%rax), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rax)
    incq %rdi
    jmp .Lscale_loop
.Lscale_done:

.Ldo_updates:
    # Update submatrix: for i = k+1..n-1, j = k+1..n-1:
    #   A[i][j] -= A[i][k] * A[k][j]
    movq %rbx, %rax
    incq %rax
    movq %rax, %rdi         # i = k+1
.Lupdate_i:
    cmpq %r15, %rdi
    jge .Lupdate_done
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    leaq (%r12,%rax,8), %rsi  # &A[i][k]
    movsd (%rsi), %xmm1       # A[i][k]
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %rcx  # &A[k][0]
    movq %rbx, %rax
    incq %rax
    movq %rax, %rdx           # j = k+1
.Lupdate_j:
    cmpq %r15, %rdx
    jge .Lnext_i
    movq %rdx, %rax
    movq %rax, %r8
    imulq %r15, %r8           # i*n + j
    addq %rdx, %r8
    leaq (%r12,%r8,8), %r9
    movsd (%r9), %xmm0        # A[i][j]
    movsd (%rcx,%rdx,8), %xmm2  # A[k][j]
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r9)
    incq %rdx
    jmp .Lupdate_j
.Lnext_i:
    incq %rdi
    jmp .Lupdate_i
.Lupdate_done:

.Ldo_updates_no_pivot:
    # No pivot was performed, so no scaling and no updates, but still need to update submatrix?
    # The spec says: for each row i from k+1..n-1, for each col j from k+1..n-1: A[i][j] -= A[i][k] * A[k][j]
    # But since A[p][k]==0, and row p == k after swap? Actually failed pivot means we didn't swap.
    # The spec says: else if info=0 set info. Continue with updates regardless.
    # So do the same updates without scaling and without pivot swap.

    # Update submatrix (same code)
    movq %rbx, %rax
    incq %rax
    movq %rax, %rdi         # i = k+1
.Lupdate_i2:
    cmpq %r15, %rdi
    jge .Lupdate_done2
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rbx, %rax
    leaq (%r12,%rax,8), %rsi  # &A[i][k]
    movsd (%rsi), %xmm1       # A[i][k]
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %rcx  # &A[k][0]
    movq %rbx, %rax
    incq %rax
    movq %rax, %rdx           # j = k+1
.Lupdate_j2:
    cmpq %r15, %rdx
    jge .Lnext_i2
    movq %rdx, %rax
    movq %rax, %r8
    imulq %r15, %r8
    addq %rdx, %r8
    leaq (%r12,%r8,8), %r9
    movsd (%r9), %xmm0
    movsd (%rcx,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r9)
    incq %rdx
    jmp .Lupdate_j2
.Lnext_i2:
    incq %rdi
    jmp .Lupdate_i2
.Lupdate_done2:

    incq %rbx                # k++
    jmp .Lk_loop

.Ldone:
    movq %r14, %rax          # return info
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

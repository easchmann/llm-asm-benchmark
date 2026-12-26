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
    subq $8, %rsp

    movq %rdi, %r15         # n
    movq %rsi, %r12         # A
    movq %rdx, %r13         # ipiv

    xorl %r14d, %r14d       # info = 0

    xorl %ebx, %ebx         # k = 0
.Lk_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # Find pivot: p = k, max = |A[k][k]|
    movq %rbx, %r9          # p = k
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r12,%rax,8), %rcx  # &A[k][k]
    movsd (%rcx), %xmm0
    andpd .Labs_mask(%rip), %xmm0   # |A[k][k]|

    # Compare with A[i][k] for i = k+1 to n-1
    leaq 1(%rbx), %rdi      # i = k+1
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
    movsd %xmm1, %xmm0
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
    jp .Lzero_pivot          # if NaN, treat as zero
    jne .Lnonzero_pivot

.Lzero_pivot:
    # A[p][k] == 0
    cmpq $0, %r14
    jne .Lzero_continue
    leaq 1(%rbx), %rax
    movq %rax, %r14          # info = k+1

.Lzero_continue:
    # Skip swap and scaling, but still update submatrix with zero multipliers
    # All A[i][k] for i>k are zero, so update is just no-op, but we skip
    # the update entirely since multiplying by zero gives no change
    jmp .Lnext_k

.Lnonzero_pivot:
    # Swap rows k and p if p != k
    cmpq %rbx, %r9
    je .Lno_swap

    # Swap row k and row p (all n columns)
    movq %rbx, %rax
    imulq %r15, %rax
    movq %r9, %rcx
    imulq %r15, %rcx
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
    leaq 1(%rbx), %rdi      # i = k+1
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

    # Update submatrix: for i = k+1..n-1, j = k+1..n-1:
    #   A[i][j] -= A[i][k] * A[k][j]
    leaq 1(%rbx), %rdi      # i = k+1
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
    leaq 1(%rbx), %rdx       # j = k+1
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

.Lnext_k:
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

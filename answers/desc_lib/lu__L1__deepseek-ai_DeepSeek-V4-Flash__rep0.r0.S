    .text
    .globl lu
lu:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes after pushes

    # Arguments:
    # rdi = n
    # rsi = A
    # rdx = ipiv
    movq %rdi, %r12        # n
    movq %rsi, %r13        # A
    movq %rdx, %r14        # ipiv

    xorl %r15d, %r15d      # info = 0

    # rbx = k (loop index)
    xorl %ebx, %ebx

.Lk_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # Find pivot: p = smallest i >= k with max |A[i][k]|
    movq %rbx, %rbp        # p = k
    movq %rbx, %rcx        # i = k
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8   # pointer to A[k][k]
    movsd (%r8), %xmm0
    andpd .Labsmask(%rip), %xmm0   # abs value
    movsd %xmm0, %xmm5            # max_val

    leaq 1(%rbx), %rcx            # i = k+1
.Lpivot_find:
    cmpq %r12, %rcx
    jge .Lpivot_done

    movq %rcx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %rax
    movsd (%rax), %xmm1
    andpd .Labsmask(%rip), %xmm1
    ucomisd %xmm1, %xmm5
    jae .Lskip_update
    movq %rcx, %rbp
    movsd %xmm1, %xmm5
.Lskip_update:
    incq %rcx
    jmp .Lpivot_find

.Lpivot_done:
    # ipiv[k] = p
    movq %rbp, (%r14,%rbx,8)

    # Check if A[p][k] != 0
    movq %rbp, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm6     # pivot value

    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    jne .Lnon_zero

    # A[p][k] == 0
    cmpq $0, %r15
    jne .Lskip_info
    leaq 1(%rbx), %r15            # info = k+1
.Lskip_info:
    jmp .Lupdate_proceed

.Lnon_zero:
    # Swap rows k and p
    cmpq %rbx, %rbp
    je .Lno_swap
    # for j = 0 to n-1: swap A[k][j] and A[p][j]
    xorl %ecx, %ecx
.Lswap_loop:
    cmpq %r12, %rcx
    jge .Lno_swap

    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r13,%rax,8), %r8
    movsd (%r8), %xmm0
    movq %rbp, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm1
    movsd %xmm1, (%r8)
    movsd %xmm0, (%r9)
    incq %rcx
    jmp .Lswap_loop

.Lno_swap:
    # Divide column k rows k+1..n-1 by pivot
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r8       # &A[k][k]
    movsd (%r8), %xmm0
    # for i = k+1 to n-1
    leaq 1(%rbx), %rcx
.Ldiv_loop:
    cmpq %r12, %rcx
    jge .Lupdate_proceed
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    incq %rcx
    jmp .Ldiv_loop

.Lupdate_proceed:
    # Update submatrix: for i=k+1..n-1, for j=k+1..n-1:
    # A[i][j] -= A[i][k] * A[k][j]
    leaq 1(%rbx), %r8            # i_start
    movq %r8, %rcx               # i
.Li_loop:
    cmpq %r12, %rcx
    jge .Lnext_k

    # Load A[i][k]
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm2           # A[i][k]

    # for j = k+1 to n-1
    leaq 1(%rbx), %r8
    movq %r8, %rdx               # j
.Lj_loop:
    cmpq %r12, %rdx
    jge .Lnext_i

    # A[i][j] -= A[i][k] * A[k][j]
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    leaq (%r13,%rax,8), %r9
    movsd (%r9), %xmm3

    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    leaq (%r13,%rax,8), %r10
    movsd (%r10), %xmm4

    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    movsd %xmm3, (%r9)

    incq %rdx
    jmp .Lj_loop

.Lnext_i:
    incq %rcx
    jmp .Li_loop

.Lnext_k:
    incq %rbx
    jmp .Lk_loop

.Ldone:
    movq %r15, %rax
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF

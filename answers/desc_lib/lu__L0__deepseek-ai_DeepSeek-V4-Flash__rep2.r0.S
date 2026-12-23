    .text
    .globl lu
lu:
    # prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # args: rdi=n, rsi=A, rdx=ipiv
    movq    %rdi, -40(%rbp)     # n
    movq    %rsi, -32(%rbp)     # A
    movq    %rdx, -24(%rbp)     # ipiv

    xorl    %r15d, %r15d        # info = 0

    # k loop: rbx = k
    xorl    %ebx, %ebx          # k = 0
.Lk_loop:
    cmpq    -40(%rbp), %rbx
    jge     .Ldone

    # find pivot p
    movq    %rbx, %r12          # p = k
    movq    %rbx, %r13          # i = k+1
    incq    %r13

    # compute base offset for column k: A[i*n+k]
    movq    -40(%rbp), %rax     # n
    imulq   %rbx, %rax          # k*n
    leaq    (%rax,%rbx), %rcx   # k*n+k (index of pivot element A[k*n+k])

    movq    -32(%rbp), %rdx     # A
    movsd   (%rdx,%rcx,8), %xmm0 # A[k*n+k]
    andpd   .Labs_mask(%rip), %xmm0  # |A[p*n+k]|

.Li_loop:
    cmpq    -40(%rbp), %r13
    jge     .Lpivot_found

    # compute i*n+k
    movq    -40(%rbp), %rax
    imulq   %r13, %rax          # i*n
    addq    %rbx, %rax          # i*n+k
    movq    -32(%rbp), %rdx
    movsd   (%rdx,%rax,8), %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    ucomisd %xmm0, %xmm1
    jbe     .Lskip_update
    movq    %r13, %r12          # p = i
    movsd   %xmm1, %xmm0        # update max abs value
.Lskip_update:
    incq    %r13
    jmp     .Li_loop

.Lpivot_found:
    # ipiv[k] = p
    movq    -24(%rbp), %rdx
    movq    %r12, (%rdx,%rbx,8)

    # check if A[p*n+k] != 0
    movq    -40(%rbp), %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    movq    -32(%rbp), %rdx
    movsd   (%rdx,%rax,8), %xmm2  # A[p*n+k]
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je      .Lzero_pivot

    # if p != k, swap rows
    cmpq    %rbx, %r12
    je      .Lno_swap

    # swap rows k and p: for j=0..n-1
    xorl    %r14d, %r14d        # j = 0
    movq    -40(%rbp), %rax
    imulq   %rbx, %rax          # k*n
    leaq    (%rax,%r14), %r8    # k*n+j
    movq    -40(%rbp), %rax
    imulq   %r12, %rax          # p*n
    leaq    (%rax,%r14), %r9    # p*n+j

.Lswap_loop:
    cmpq    -40(%rbp), %r14
    jge     .Lno_swap

    movq    -32(%rbp), %rdx
    movsd   (%rdx,%r8,8), %xmm4   # A[k*n+j]
    movsd   (%rdx,%r9,8), %xmm5   # A[p*n+j]
    movsd   %xmm5, (%rdx,%r8,8)   # A[k*n+j] = A[p*n+j]
    movsd   %xmm4, (%rdx,%r9,8)   # A[p*n+j] = t
    incq    %r14
    movq    -40(%rbp), %rax
    imulq   %rbx, %rax
    addq    %r14, %rax
    movq    %rax, %r8
    movq    -40(%rbp), %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    movq    %rax, %r9
    jmp     .Lswap_loop

.Lno_swap:
    # divide column k below diagonal: for i=k+1..n-1: A[i*n+k] /= A[k*n+k]
    movq    %rbx, %r13
    incq    %r13
    movq    -40(%rbp), %rax
    imulq   %rbx, %rax
    addq    %rbx, %rax
    movq    -32(%rbp), %rdx
    movsd   (%rdx,%rax,8), %xmm6   # A[k*n+k]

    movq    -40(%rbp), %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    leaq    (%rax), %rcx          # index for i*n+k

.Ldiv_loop:
    cmpq    -40(%rbp), %r13
    jge     .Lupdate_start

    movq    -32(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)

    incq    %r13
    movq    -40(%rbp), %rax
    imulq   %r13, %rax
    addq    %rbx, %rax
    movq    %rax, %rcx
    jmp     .Ldiv_loop

    jmp     .Lupdate_start

.Lzero_pivot:
    # set info if not already set
    testq   %r15, %r15
    jne     .Lupdate_start
    leaq    1(%rbx), %r15        # info = k+1

.Lupdate_start:
    # update trailing submatrix: for i=k+1..n-1, for j=k+1..n-1
    movq    %rbx, %r13
    incq    %r13                 # i = k+1

.Li_update_loop:
    cmpq    -40(%rbp), %r13
    jge     .Lnext_k

    # compute base index i*n
    movq    -40(%rbp), %rax
    imulq   %r13, %rax           # i*n
    addq    %rbx, %rax           # i*n+k (for A[i*n+k])
    leaq    (%rax), %r8          # r8 = i*n+k

    movq    -32(%rbp), %rdx
    movsd   (%rdx,%r8,8), %xmm8  # A[i*n+k]

    # j = k+1
    movq    %rbx, %r14
    incq    %r14                 # j = k+1

    # compute base index k*n
    movq    -40(%rbp), %rax
    imulq   %rbx, %rax           # k*n
    addq    %r14, %rax           # k*n+j
    leaq    (%rax), %rcx         # rcx = k*n+j

    # compute i*n base
    movq    -40(%rbp), %rax
    imulq   %r13, %rax           # i*n
    addq    %r14, %rax           # i*n+j
    leaq    (%rax), %r9          # r9 = i*n+j

.Lj_update_loop:
    cmpq    -40(%rbp), %r14
    jge     .Lnext_i

    movq    -32(%rbp), %rdx
    movsd   (%rdx,%r9,8), %xmm9   # A[i*n+j]
    movsd   (%rdx,%rcx,8), %xmm10  # A[k*n+j]
    mulsd   %xmm8, %xmm10         # A[i*n+k] * A[k*n+j]
    subsd   %xmm10, %xmm9         # A[i*n+j] -= ... 
    movsd   %xmm9, (%rdx,%r9,8)

    incq    %r14
    movq    -40(%rbp), %rax
    imulq   %rbx, %rax
    addq    %r14, %rax
    movq    %rax, %rcx
    movq    -40(%rbp), %rax
    imulq   %r13, %rax
    addq    %r14, %rax
    movq    %rax, %r9
    jmp     .Lj_update_loop

.Lnext_i:
    incq    %r13
    jmp     .Li_update_loop

.Lnext_k:
    incq    %rbx
    jmp     .Lk_loop

.Ldone:
    movq    %r15, %rax          # return info
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Labs_mask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF

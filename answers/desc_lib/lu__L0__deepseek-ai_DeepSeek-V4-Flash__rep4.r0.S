    .text
    .globl lu
lu:
    # rdi = n
    # rsi = double* A
    # rdx = long* ipiv

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rbx = n
    movq    %rdi, %rbx
    # r12 = A
    movq    %rsi, %r12
    # r13 = ipiv
    movq    %rdx, %r13

    # info = 0 (return value)
    xorl    %eax, %eax

    # register for k (rbp)
    xorl    %ebp, %ebp

.Lk_loop:
    cmpq    %rbx, %rbp
    jge     .L_done

    # k in %rbp,  n in %rbx, A in %r12
    
    # p = k
    movq    %rbp, %r14

    # i = k+1
    leaq    1(%rbp), %r15

    # needle: max abs value
    # Initially 0, but we can just start loop with i=k
    # We do first search for p
    # We'll store max = fabs(A[k*n + k]) to compare with others
    movq    %rbp, %rax
    imulq   %rbx, %rax          # rax = k*n
    leaq    (%r12,%rax,8), %rcx # &A[k*n + k]
    movsd   (%rcx), %xmm0
    # xmm0 = A[p*n+k] (p=k)
    # save as max absolute so far
    movapd  %xmm0, %xmm1        # keep max abs in xmm1
    andpd   .L_absmask(%rip), %xmm1
    # p is k, start index search

    movq    %rbp, %r14          # p = k
    movq    %rbp, %r15          # i = k+1

.L_p_search:
    cmpq    %rbx, %r15
    jge     .L_search_done

    # compute A[i*n + k]
    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %rcx
    movsd   (%rcx), %xmm2
    movapd  %xmm2, %xmm3
    andpd   .L_absmask(%rip), %xmm3

    # compare abs
    comisd  %xmm1, %xmm3
    jbe     .L_next_i

    # new max
    movapd  %xmm3, %xmm1
    movq    %r15, %r14          # p = i

.L_next_i:
    incq    %r15
    jmp     .L_p_search

.L_search_done:
    # ipiv[k] = p
    movq    %r14, (%r13,%rbp,8)

    # Check A[p*n + k] != 0.0
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .L_zero_pivot

    # Pivot not zero
    cmpq    %rbp, %r14
    je      .L_no_swap

    # swap rows k and p
    xorl    %r15d, %r15d        # j = 0
.L_swap_loop:
    cmpq    %rbx, %r15
    jge     .L_no_swap

    # t = A[k*n + j]
    movq    %rbp, %rax
    imulq   %rbx, %rax
    addq    %r15, %rax
    leaq    (%r12,%rax,8), %rcx
    movsd   (%rcx), %xmm0

    # A[k*n+j] = A[p*n+j]
    movq    %r14, %rax
    imulq   %rbx, %rax
    addq    %r15, %rax
    leaq    (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm1
    movsd   %xmm1, (%rcx)

    # A[p*n+j] = t
    movsd   %xmm0, (%rdx)

    incq    %r15
    jmp     .L_swap_loop

.L_no_swap:
    # divide column k for i = k+1..n-1
    movq    %rbp, %rax
    imulq   %rbx, %rax
    leaq    (%r12,%rax,8), %rcx   # &A[k*n + k]
    movsd   (%rcx), %xmm0         # pivot

    movq    %rbp, %r15
    incq    %r15
.L_div_loop:
    cmpq    %rbx, %r15
    jge     .L_update

    # A[i*n + k] /= pivot
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %rbp, %rax
    leaq    (%r12,%rax,8), %rcx
    movsd   (%rcx), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

    incq    %r15
    jmp     .L_div_loop

    jmp     .L_update

.L_zero_pivot:
    # if (!info) info = k+1
    testq   %rax, %rax
    jne     .L_update
    leaq    1(%rbp), %rax        # info = k+1

.L_update:
    # A[i*n+j] -= A[i*n+k] * A[k*n+j] for i>k, j>k
    movq    %rbp, %r15
    incq    %r15
.L_i_loop:
    cmpq    %rbx, %r15
    jge     .L_end_i_loop

    # compute base offset for row i
    movq    %r15, %rax
    imulq   %rbx, %rax          # i*n

    # A[i*n+k] is at (rax + k)
    movq    %rax, %rcx
    leaq    (%r12,%rcx,8), %rsi_offset   # not needed

    # load A[i*n+k]
    addq    %rbp, %rcx
    movsd   (%r12,%rcx,8), %xmm2  # a_ik

    # A[k*n + j] base
    movq    %rbp, %rdx
    imulq   %rbx, %rdx           # k*n

    movq    %rbp, %r9            # j = k+1
    incq    %r9

.L_j_loop:
    cmpq    %rbx, %r9
    jge     .L_next_i_upd

    # A[i*n + j] = A[i*n + j] - a_ik * A[k*n + j]
    movq    %r15, %r10
    imulq   %rbx, %r10
    addq    %r9, %r10
    leaq    (%r12,%r10,8), %r11
    movsd   (%r11), %xmm0

    movq    %rbp, %r10
    imulq   %rbx, %r10
    addq    %r9, %r10
    leaq    (%r12,%r10,8), %r10
    movsd   (%r10), %xmm1

    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11)

    incq    %r9
    jmp     .L_j_loop

.L_next_i_upd:
    incq    %r15
    jmp     .L_i_loop

.L_end_i_loop:
    incq    %rbp
    jmp     .L_k_loop

.L_done:
    # restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.L_absmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0

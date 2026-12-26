    .text
    .globl lu

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r8 = n
    movq %rdi, %r8

    # If n <= 0 return 0 (though requirement says n >= 1)
    testq %r8, %r8
    jle .done_zero

    # r9 = A, r10 = ipiv
    movq %rsi, %r9
    movq %rdx, %r10

    # r11 = 0 (k)
    xorl %r11d, %r11d
    xorl %r12d, %r12d      # info = 0

.loop_k:
    cmpq %r8, %r11
    jge .done

    # p = k
    movq %r11, %r14       # p = k

    # compute k*n
    movq %r11, %rax
    imulq %r8, %rax
    movq %rax, %r15       # r15 = k*n

    # load A[k*n+k] abs value
    leaq (%r9,%r15,8), %rdx
    movsd (%rdx,%r11,8), %xmm0
    andpd .l_dbl_max(%rip), %xmm0

    # for i = k+1 to n-1
    leaq 1(%r11), %rcx    # i = k+1
    cmpq %r8, %rcx
    jge .no_pivot_loop

.pivot_loop:
    # compute i*n
    movq %rcx, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rdx
    movsd (%rdx,%r11,8), %xmm1
    andpd .l_dbl_max(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .next_i
    movq %rcx, %r14
    movapd %xmm1, %xmm0
.next_i:
    incq %rcx
    cmpq %r8, %rcx
    jl .pivot_loop

.no_pivot_loop:
    # store ipiv[k] = p
    movq %r14, (%r10,%r11,8)

    # compute A[p*n+k]
    movq %r14, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rdx
    movsd (%rdx,%r11,8), %xmm2
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je .check_info

    # if p != k, swap rows p and k
    cmpq %r11, %r14
    je .no_swap

    # swap rows: for j=0..n-1
    xorl %ecx, %ecx
    leaq (%r9,%r15,8), %rsi   # row k base
    movq %r14, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rdi   # row p base
.row_swap_loop:
    cmpq %r8, %rcx
    jge .no_swap
    movsd (%rsi,%rcx,8), %xmm4
    movsd (%rdi,%rcx,8), %xmm5
    movsd %xmm5, (%rsi,%rcx,8)
    movsd %xmm4, (%rdi,%rcx,8)
    incq %rcx
    jmp .row_swap_loop

.no_swap:
    # A[k*n+k] after potential swap
    leaq (%r9,%r15,8), %rdx
    movsd (%rdx,%r11,8), %xmm6

    # for i=k+1..n-1: A[i*n+k] /= A[k*n+k]
    leaq 1(%r11), %rcx
    cmpq %r8, %rcx
    jge .after_divide
.divide_loop:
    movq %rcx, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rdx
    movsd (%rdx,%r11,8), %xmm7
    divsd %xmm6, %xmm7
    movsd %xmm7, (%rdx,%r11,8)
    incq %rcx
    cmpq %r8, %rcx
    jl .divide_loop

.after_divide:
    jmp .update

.check_info:
    testq %r12, %r12
    jne .update
    leaq 1(%r11), %r12

.update:
    # for i=k+1..n-1
    leaq 1(%r11), %rcx
    cmpq %r8, %rcx
    jge .next_k
.update_outer:
    # for j=k+1..n-1
    leaq 1(%r11), %rdx
    cmpq %r8, %rdx
    jge .next_outer_i
.update_inner:
    movq %rcx, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rsi
    movsd (%rsi,%r11,8), %xmm8
    movq %r11, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rdi
    movsd (%rdi,%rdx,8), %xmm9
    mulsd %xmm8, %xmm9
    movq %rcx, %rax
    imulq %r8, %rax
    leaq (%r9,%rax,8), %rsi
    movsd (%rsi,%rdx,8), %xmm10
    subsd %xmm9, %xmm10
    movsd %xmm10, (%rsi,%rdx,8)
    incq %rdx
    cmpq %r8, %rdx
    jl .update_inner
.next_outer_i:
    incq %rcx
    cmpq %r8, %rcx
    jl .update_outer

.next_k:
    incq %r11
    jmp .loop_k

.done:
    movq %r12, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.done_zero:
    xorl %eax, %eax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.l_dbl_max:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

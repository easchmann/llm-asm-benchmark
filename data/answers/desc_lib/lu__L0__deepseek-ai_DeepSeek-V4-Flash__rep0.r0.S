.text
.globl lu
lu:
    # System V AMD64: 
    # rdi = n, rsi = double *A, rdx = long *ipiv
    # rax will be used for return (info)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r8  = n
    movq %rdi, %r8
    # r9  = A
    movq %rsi, %r9
    # r10 = ipiv
    movq %rdx, %r10

    xorl %r11d, %r11d            # info = 0, r11 holds it (but will return via rax)

    # Outer loop k from 0 to n-1
    xorl %ebx, %ebx              # k = 0
.Lfor_k:
    cmpq %r8, %rbx
    jge .Ldone

    # p = k
    movq %rbx, %r12              # r12 = p

    # find max abs(A[i*n+k]) for i = k+1 .. n-1
    leaq (%rbx,%rbx,8), %rax     # this is temp, but we'll compute offsets properly
    movq %rbx, %r13              # i
    movq %rbx, %r14              # best_i (like p)
    movq %rbx, %rcx              # p_index for offset
    # first compute A[p*n+k] to compare
    movq %rbx, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    leaq (%r9,%rax,8), %r15      # r15 = &A[p*n+k]
    movsd (%r15), %xmm0
    andpd .Lminus_zero(%rip), %xmm0    # fabs
    movq %r8, %rcx
    # i loop
    leaq 1(%rbx), %r13           # i = k+1
.Li_loop:
    cmpq %r8, %r13
    jge .Li_done
    # idx = i*n + k
    movq %r13, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r9,%rax,8), %xmm1
    andpd .Lminus_zero(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lno_update
    # p = i, update max
    movq %r13, %r12
    movsd %xmm1, %xmm0
.Lno_update:
    incq %r13
    jmp .Li_loop
.Li_done:

    # store ipiv[k] = p
    movq %r12, (%r10,%rbx,8)

    # check if A[p*n+k] != 0.0
    movq %r12, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r9,%rax,8), %xmm2    # A[p*n+k]
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je .Lzero_pivot

    # if p != k
    cmpq %rbx, %r12
    je .Lno_swap

    # swap row k and row p
    xorl %ecx, %ecx
.Lswap_loop:
    cmpq %r8, %rcx
    jge .Lswap_done
    # tmp = A[k*n+j]
    movq %rbx, %rax
    imulq %r8, %rax
    addq %rcx, %rax
    movsd (%r9,%rax,8), %xmm4
    # A[k*n+j] = A[p*n+j]
    movq %r12, %rdx
    imulq %r8, %rdx
    addq %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm5
    movsd %xmm5, (%r9,%rax,8)
    # A[p*n+j] = tmp
    movsd %xmm4, (%r9,%rdx,8)
    incq %rcx
    jmp .Lswap_loop
.Lswap_done:

.Lno_swap:
    # for i = k+1 .. n-1: A[i*n+k] /= A[k*n+k]
    movq %rbx, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r9,%rax,8), %xmm6    # A[k*n+k]
    leaq 1(%rbx), %r13
.Ldiv_loop:
    cmpq %r8, %r13
    jge .Ldiv_done
    movq %r13, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r9,%rax,8), %xmm7
    divsd %xmm6, %xmm7
    movsd %xmm7, (%r9,%rax,8)
    incq %r13
    jmp .Ldiv_loop
.Ldiv_done:
    jmp .Lupdate

.Lzero_pivot:
    # if !info, info = k+1
    cmpq $0, %r11
    jne .Lupdate
    leaq 1(%rbx), %r11

.Lupdate:
    # for i = k+1..n-1, j = k+1..n-1:
    # A[i*n+j] -= A[i*n+k] * A[k*n+j]
    leaq 1(%rbx), %r13          # i = k+1
.Li2_loop:
    cmpq %r8, %r13
    jge .Li2_done
    # compute A[i*n+k]
    movq %r13, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    movsd (%r9,%rax,8), %xmm8
    leaq 1(%rbx), %r14          # j = k+1
.Lj2_loop:
    cmpq %r8, %r14
    jge .Lj2_done
    # A[i*n+j] -= A[i*n+k] * A[k*n+j]
    movq %r13, %rax
    imulq %r8, %rax
    addq %r14, %rax
    movsd (%r9,%rax,8), %xmm9
    # compute A[k*n+j]
    movq %rbx, %rdx
    imulq %r8, %rdx
    addq %r14, %rdx
    movsd (%r9,%rdx,8), %xmm10
    mulsd %xmm8, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, (%r9,%rax,8)
    incq %r14
    jmp .Lj2_loop
.Lj2_done:
    incq %r13
    jmp .Li2_loop
.Li2_done:

    incq %rbx
    jmp .Lfor_k

.Ldone:
    movq %r11, %rax             # return info

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lminus_zero:
    .quad 0x7FFFFFFFFFFFFFFF      # to clear sign bit for fabs

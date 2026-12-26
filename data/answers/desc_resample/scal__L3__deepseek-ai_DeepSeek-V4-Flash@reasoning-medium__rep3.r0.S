    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n (long), xmm0 = a (double), rsi = x (double*)
    movq %rdi, %rax          # rax = n
    testq %rax, %rax
    jle .Ldone               # if n <= 0, return (n is at least 1 per spec)

    # duplicate a into both lanes of xmm0
    unpcklpd %xmm0, %xmm0    # xmm0 = [a, a]

    xorl %ecx, %ecx          # i = 0

.Lvector_loop:
    cmpq %rax, %rcx
    jge .Ldone               # if i >= n, done

    leaq -1(%rax), %rdx      # rdx = n - 1
    cmpq %rdx, %rcx          # if i >= n-1, only one element remains
    jae .Lscalar_loop

    # process 2 doubles at once (SSE2)
    movupd (%rsi,%rcx,8), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rsi,%rcx,8)
    addq $2, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rax, %rcx
    jge .Ldone

    # process single double
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    ret
.size scal, .-scal

    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    # rdi = n, rsi = A
    xorl %r9d, %r9d          # i = 0
    pxor %xmm3, %xmm3        # xmm3 = 0.0 constant
.Li_loop:
    cmpq %rdi, %r9
    jge .Ldone
    movq %r9, %r8
    imulq %rdi, %r8          # r8 = i*n
    xorl %r10d, %r10d        # j = 0
.Lj_loop:
    cmpq %r9, %r10
    jg .Lj_done              # while j <= i
    movq %r10, %rcx
    imulq %rdi, %rcx         # rcx = j*n
    movq %r8, %rax
    addq %r10, %rax          # i*n + j
    movsd (%rsi,%rax,8), %xmm0   # sum = A[i*n+j]
    xorl %r11d, %r11d        # k = 0
.Lk_loop:
    cmpq %r10, %r11
    jge .Lk_done              # while k < j
    movq %r8, %rax
    addq %r11, %rax          # i*n + k
    movsd (%rsi,%rax,8), %xmm1
    movq %rcx, %rdx
    addq %r11, %rdx          # j*n + k
    movsd (%rsi,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    incq %r11
    jmp .Lk_loop
.Lk_done:
    cmpq %r9, %r10
    je .Ldiag
    # off-diagonal: L[i,j] = sum / L[j,j]
    movq %rcx, %rax
    addq %r10, %rax          # j*n + j
    movsd (%rsi,%rax,8), %xmm1
    divsd %xmm1, %xmm0
    movq %r8, %rdx
    addq %r10, %rdx          # i*n + j
    movsd %xmm0, (%rsi,%rdx,8)
    jmp .Lj_next
.Ldiag:
    ucomisd %xmm3, %xmm0     # compare sum to 0.0
    jbe .Lfail
    sqrtsd %xmm0, %xmm0
    movq %r8, %rax
    addq %r9, %rax           # i*n + i
    movsd %xmm0, (%rsi,%rax,8)
.Lj_next:
    incq %r10
    jmp .Lj_loop
.Lj_done:
    incq %r9
    jmp .Li_loop
.Ldone:
    xorl %eax, %eax
    ret
.Lfail:
    movq %r9, %rax
    incq %rax
    ret
    .size cholesky, .-cholesky

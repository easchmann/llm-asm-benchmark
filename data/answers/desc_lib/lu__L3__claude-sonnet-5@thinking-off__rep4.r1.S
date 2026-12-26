# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
.globl lu
.text
.type lu,@function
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
    xor %r15, %r15          # r15 = "found zero pivot" flag/value; 0 means none yet

    xor %r12, %r12         # k = 0

.Louter:
    cmp %r8, %r12
    jge .Ldone             # if k >= n, done

    # Find pivot: among rows k..n-1, column k, max abs value
    mov %r12, %r13          # p = k
    mov %r12, %rax
    imul %r8, %rax           # rax = k*n
    add %r12, %rax           # rax = k*n+k
    lea (%r9,%rax,8), %rbx   # rbx = &A[k*n+k]
    movsd (%rbx), %xmm0
    movapd %xmm0, %xmm1
    andpd .Labsmask(%rip), %xmm1   # xmm1 = |A[k][k]|  (best value so far)

    mov %r12, %r14
    inc %r14                 # i = k+1
.Lpivloop:
    cmp %r8, %r14
    jge .Lpivdone
    mov %r14, %rax
    imul %r8, %rax
    add %r12, %rax
    lea (%r9,%rax,8), %rbx
    movsd (%rbx), %xmm2
    movapd %xmm2, %xmm3
    andpd .Labsmask(%rip), %xmm3
    comisd %xmm1, %xmm3
    jbe .Lpivnext
    movapd %xmm3, %xmm1
    mov %r14, %r13
.Lpivnext:
    inc %r14
    jmp .Lpivloop
.Lpivdone:

    # store ipiv[k] = p
    mov %r13, (%r10,%r12,8)

    # check if best value (xmm1) is zero
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm1
    jne .Lnonzero
    # zero pivot column: record k+1 if not already recorded, skip swap/elim
    cmp $0, %r15
    jne .Lskipcol
    mov %r12, %r15
    inc %r15
.Lskipcol:
    jmp .Lnextk

.Lnonzero:
    # swap rows k and p (full length n), if p != k
    cmp %r12, %r13
    je .Lnoswap
    mov %r12, %rax
    imul %r8, %rax           # rax = k*n
    lea (%r9,%rax,8), %rbx   # rbx = &A[k*n]
    mov %r13, %rax
    imul %r8, %rax           # rax = p*n
    lea (%r9,%rax,8), %rcx   # rcx = &A[p*n]

    xor %r14, %r14           # column index j
.Lswaploop:
    cmp %r8, %r14
    jge .Lswapdone
    movsd (%rbx,%r14,8), %xmm0
    movsd (%rcx,%r14,8), %xmm1
    movsd %xmm1, (%rbx,%r14,8)
    movsd %xmm0, (%rcx,%r14,8)
    inc %r14
    jmp .Lswaploop
.Lswapdone:
.Lnoswap:

    # compute addr of pivot row base: &A[k*n]
    mov %r12, %rax
    imul %r8, %rax
    lea (%r9,%rax,8), %rbp   # rbp = &A[k*n]  (pivot row)
    movsd (%rbp,%r12,8), %xmm5   # xmm5 = pivot value A[k][k]

    # for each row i = k+1 .. n-1
    mov %r12, %r14
    inc %r14
.Lrowloop:
    cmp %r8, %r14
    jge .Lnextk

    mov %r14, %rax
    imul %r8, %rax
    lea (%r9,%rax,8), %rbx    # rbx = &A[i*n]

    movsd (%rbx,%r12,8), %xmm6   # A[i][k]
    divsd %xmm5, %xmm6            # quotient = A[i][k] / A[k][k]
    movsd %xmm6, (%rbx,%r12,8)   # store L factor

    # broadcast quotient into xmm7 for vector use
    movapd %xmm6, %xmm7
    unpcklpd %xmm7, %xmm7          # xmm7 = [q, q]

    lea 1(%r12), %r11            # j start = k+1
    mov %r11, %rsi                # rsi = j (loop variable)

.Lcolloop:
    cmp %r8, %rsi
    jge .Lrownext
    mov %r8, %rdx
    sub %rsi, %rdx                 # remaining = n - j
    cmp $2, %rdx
    jl .Lcolscalar

    movupd (%rbp,%rsi,8), %xmm0    # row k columns [j, j+1]
    mulpd %xmm7, %xmm0              # * q
    movupd (%rbx,%rsi,8), %xmm1
    subpd %xmm0, %xmm1
    movupd %xmm1, (%rbx,%rsi,8)
    add $2, %rsi
    jmp .Lcolloop

.Lcolscalar:
    movsd (%rbp,%rsi,8), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rbx,%rsi,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%rsi,8)
    inc %rsi
    jmp .Lcolloop

.Lrownext:
    inc %r14
    jmp .Lrowloop

.Lnextk:
    inc %r12
    jmp .Louter

.Ldone:
    mov %r15, %rax

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

# trmm: B <- alpha * (B + L^T-style update), see description.
# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B

    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi
    jle .Ldone
    test %rsi, %rsi
    jle .Ldone

    unpcklpd %xmm0, %xmm0          # xmm0 = {alpha, alpha}

    mov  %rdi, %r8                 # r8  = m
    mov  %rsi, %r9                 # r9  = n
    lea  (,%r9,8), %rbp            # rbp = n*8  (byte stride of a B row)
    lea  (,%r8,8), %r15            # r15 = m*8  (byte stride of an A column step)
    xor  %r10, %r10                # r10 = i
    mov  %rcx, %rbx                # rbx = &B[i][0]

.Li:
    # r11 = &A[i+1][i] = A + ((i+1)*m + i)*8
    lea  1(%r10), %rax
    imul %r8, %rax
    add  %r10, %rax
    lea  (%rdx,%rax,8), %r11
    # r14 = number of k terms = m-1-i
    mov  %r8, %r14
    sub  %r10, %r14
    dec  %r14

    xor  %r12, %r12                # r12 = j
.Lj2:
    lea  2(%r12), %rax
    cmp  %r9, %rax
    jg   .Ljtail

    movupd (%rbx,%r12,8), %xmm1    # acc = B[i][j..j+1]

    mov  %r11, %rsi                # rsi -> A[k][i]
    lea  (%rbx,%rbp,1), %r13       # r13 -> B[i+1][j]
    lea  (%r13,%r12,8), %r13
    mov  %r14, %rcx
    test %rcx, %rcx
    jz   .Lk2done
.Lk2:
    movsd  (%rsi), %xmm2
    unpcklpd %xmm2, %xmm2          # broadcast A[k][i]
    movupd (%r13), %xmm3           # B[k][j..j+1]
    mulpd  %xmm2, %xmm3
    addpd  %xmm3, %xmm1
    add  %r15, %rsi
    add  %rbp, %r13
    dec  %rcx
    jnz  .Lk2
.Lk2done:
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rbx,%r12,8)
    add  $2, %r12
    jmp  .Lj2

.Ljtail:
    cmp  %r9, %r12
    jge  .Lnextrow

    movsd (%rbx,%r12,8), %xmm1     # acc = B[i][j]
    mov  %r11, %rsi
    lea  (%rbx,%rbp,1), %r13
    lea  (%r13,%r12,8), %r13
    mov  %r14, %rcx
    test %rcx, %rcx
    jz   .Lk1done
.Lk1:
    movsd (%rsi), %xmm2
    movsd (%r13), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    add  %r15, %rsi
    add  %rbp, %r13
    dec  %rcx
    jnz  .Lk1
.Lk1done:
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r12,8)

.Lnextrow:
    add  %rbp, %rbx                # next row of B
    inc  %r10
    cmp  %r8, %r10
    jl   .Li

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits

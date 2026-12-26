.section .rodata
.balign 16
.Lone_third:
    .double 0.33333333333333333333
    .balign 16
.Lone_third2:
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %r12
    pushq %r13

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    testq %r12, %r12
    jle .Lend

    movupd .Lone_third2(%rip), %xmm4
    movsd .Lone_third(%rip), %xmm5

.Louter:
    movq %r13, %r9
    subq $2, %r9             # r9 = n - 2
    movq %r9, %r10
    subq $1, %r10            # r10 = n - 3

    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq $1, %r8
    cmpq %r10, %r8
    jg .Ltail1

.Lloop1:
    movupd -8(%rdx,%r8,8), %xmm0
    movupd (%rdx,%r8,8), %xmm1
    movupd 8(%rdx,%r8,8), %xmm2
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    mulpd %xmm4, %xmm0
    movupd %xmm0, (%rcx,%r8,8)

    addq $2, %r8
    cmpq %r10, %r8
    jle .Lloop1

.Ltail1:
    cmpq %r9, %r8
    jg .Lstep2

    movsd -8(%rdx,%r8,8), %xmm0
    addsd (%rdx,%r8,8), %xmm0
    addsd 8(%rdx,%r8,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rcx,%r8,8)

.Lstep2:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq $1, %r8
    cmpq %r10, %r8
    jg .Ltail2

.Lloop2:
    movupd -8(%rcx,%r8,8), %xmm0
    movupd (%rcx,%r8,8), %xmm1
    movupd 8(%rcx,%r8,8), %xmm2
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    mulpd %xmm4, %xmm0
    movupd %xmm0, (%rdx,%r8,8)

    addq $2, %r8
    cmpq %r10, %r8
    jle .Lloop2

.Ltail2:
    cmpq %r9, %r8
    jg .Lnext

    movsd -8(%rcx,%r8,8), %xmm0
    addsd (%rcx,%r8,8), %xmm0
    addsd 8(%rcx,%r8,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdx,%r8,8)

.Lnext:
    decq %r12
    jne .Louter

.Lend:
    popq %r13
    popq %r12
    ret
.size jacobi1d, .-jacobi1d

.section .note.GNU-stack,"",@progbits

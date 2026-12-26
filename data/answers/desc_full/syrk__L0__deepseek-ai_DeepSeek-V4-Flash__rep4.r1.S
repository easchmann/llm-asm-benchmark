.text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp            # align stack

    # Store alpha and beta
    movsd %xmm0, %xmm8        # alpha
    movsd %xmm1, %xmm9        # beta

    # rdi = n, rsi = m
    # rdx = C, rcx = A
    # rax = i, rbx = j, r10 = k
    # r11 = temp, r12 = row pointer, r13 = &A[i][k], r14 = &A[j][k]

    xorl %eax, %eax           # i = 0
.Li_loop:
    cmpq %rdi, %rax
    jge  .Ldone

    # Compute i*n (row offset for C)
    movq %rax, %r11
    imulq %rdi, %r11          # r11 = i*n
    leaq (%rdx,%r11,8), %r12  # r12 = &C[i][0]

    # First: scale lower triangle including diagonal by beta
    xorl %ebx, %ebx           # j = 0
.Lj_scale:
    cmpq %rax, %rbx
    jg   .Lend_scale
    movsd (%r12,%rbx,8), %xmm2
    mulsd %xmm9, %xmm2
    movsd %xmm2, (%r12,%rbx,8)
    incq %rbx
    jmp .Lj_scale
.Lend_scale:

    # Now the k loop
    xorl %r10d, %r10d         # k = 0
.Lk_loop:
    cmpq %rsi, %r10
    jge  .Lnext_i

    # Load alpha * A[i*m + k]
    movq %rax, %r11
    imulq %rsi, %r11
    addq %r10, %r11
    leaq (%rcx,%r11,8), %r13  # &A[i][k]
    movsd (%r13), %xmm3       # A[i][k]
    mulsd %xmm8, %xmm3        # alpha * A[i][k]

    # Now inner loop j=0..i
    xorl %ebx, %ebx           # j = 0
.Lj_update:
    cmpq %rax, %rbx
    jg   .Lnext_k

    # Load A[j][k] and compute alpha*A[i][k]*A[j][k]
    movq %rbx, %r11
    imulq %rsi, %r11
    addq %r10, %r11
    leaq (%rcx,%r11,8), %r14  # &A[j][k]
    movsd (%r14), %xmm6
    mulsd %xmm3, %xmm6        # alpha*A[i][k]*A[j][k]

    # Update C[i][j] += alpha*A[i][k]*A[j][k]
    movsd (%r12,%rbx,8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%r12,%rbx,8)

    incq %rbx
    jmp .Lj_update
.Lnext_k:
    incq %r10
    jmp .Lk_loop

.Lnext_i:
    incq %rax
    jmp .Li_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

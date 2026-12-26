.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movsd %xmm0, %xmm7      # save alpha

    # Loop i = 0 .. m-1
    xorq %r10, %r10         # i = 0
.Li_loop:
    cmpq %r8, %r10
    jge .Ldone

    # Loop j = 0 .. n-1
    xorq %r11, %r11         # j = 0
.Lj_loop:
    cmpq %r9, %r11
    jge .Lnext_i

    # For each (i,j): compute sum of A[k][i] * B[k][j] for k=i+1..m-1
    # B[i][j] is at index i*n + j
    movq %r8, %rax          # rax = m
    leaq (%r10,%rax), %rbx  # rbx = i + m   (for 1-based index offset later)
    leaq (%r11), %rcx       # rcx = j
    movq %rcx, %rbp         # preserve j

    # compute base offset for B[i][j]
    movq %r10, %rax         # rax = i
    imulq %r9, %rax         # rax = i*n
    addq %r11, %rax         # rax = i*n + j
    leaq (%rcx,%rax,8), %rax # rax = B + (i*n+j)*8
    movq %rax, %r14         # r14 = address of B[i][j]

    # Load current B[i][j] into xmm0
    movsd (%r14), %xmm0

    # Sum for k = i+1 .. m-1
    movq %r10, %r12         # k = i+1
    incq %r12
.Lk_loop:
    cmpq %r8, %r12
    jge .Lapply_alpha

    # Compute A[k][i] at index k*m + i
    movq %r12, %rax
    imulq %r8, %rax         # rax = k*m
    addq %r10, %rax         # rax = k*m + i
    leaq (%rdx,%rax,8), %r13 # r13 = address of A[k][i]

    # Compute B[k][j] at index k*n + j
    movq %r12, %rax
    imulq %r9, %rax         # rax = k*n
    addq %rbp, %rax         # rax = k*n + j
    leaq (%rcx,%rax,8), %r15 # r15 = address of B[k][j]

    # Load A[k][i] and B[k][j], multiply-add
    movsd (%r13), %xmm1
    movsd (%r15), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %r12
    jmp .Lk_loop

.Lapply_alpha:
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r14)

    incq %r11
    jmp .Lj_loop

.Lnext_i:
    incq %r10
    jmp .Li_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

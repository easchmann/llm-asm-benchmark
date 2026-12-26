    .text
    .globl trmm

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

    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B

    movq $0, %r8             # i = 0
.Louter_i:
    cmpq %r12, %r8
    jge .Ldone

    movq $0, %r9             # j = 0
.Louter_j:
    cmpq %r13, %r9
    jge .Lnext_i

    # Compute &B[i][j] = B + i*n + j
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    addq %r9, %rax           # + j
    leaq (%r15,%rax,8), %rax # B + (i*n+j)*8
    movsd (%rax), %xmm1      # xmm1 = B[i][j]

    # Loop k = 0..i-1
    movq $0, %r10            # k = 0
.Linner_k:
    cmpq %r8, %r10
    jge .Ldone_k

    # Compute &A[k][i] = A + k*m + i
    movq %r10, %rax
    imulq %r12, %rax         # k*m
    addq %r8, %rax           # + i
    leaq (%r14,%rax,8), %rax # A + (k*m+i)*8
    movsd (%rax), %xmm2      # xmm2 = A[k][i]

    # Compute &B[k][j] = B + k*n + j
    movq %r10, %rax
    imulq %r13, %rax         # k*n
    addq %r9, %rax           # + j
    leaq (%r15,%rax,8), %rax # B + (k*n+j)*8
    movsd (%rax), %xmm3      # xmm3 = B[k][j]

    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %r10
    jmp .Linner_k
.Ldone_k:

    mulsd %xmm0, %xmm1

    # Store result back to B[i][j]
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    addq %r9, %rax           # + j
    leaq (%r15,%rax,8), %rax
    movsd %xmm1, (%rax)

    incq %r9
    jmp .Louter_j
.Lnext_i:
    incq %r8
    jmp .Louter_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

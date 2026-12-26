.text
.globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B
    vmovsd %xmm0, %xmm15     # save alpha

    # compute n * 8 (stride in bytes for a row of B)
    leaq (%r13,%r13,8), %r10 # 9n, not used later — placeholder

    # rbx = i index (0 .. m-1)
    xorl %ebx, %ebx
.L_i_loop:
    cmpq %r12, %rbx
    jge .L_done

    # for j = 0 .. n-1
    xorl %r8d, %r8d          # r8 = j
.L_j_loop:
    cmpq %r13, %r8
    jge .L_next_i

    # address of B[i][j] = B + (i*n + j)*8
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r8, %rax
    leaq (%r15,%rax,8), %r9  # r9 = &B[i][j]

    # k = i+1 .. m-1
    leaq 1(%rbx), %r10       # r10 = k start
    vmovsd (%r9), %xmm1      # acc = B[i][j]
.L_k_loop:
    cmpq %r12, %r10
    jge .L_k_done

    # A[k*m + i]  (since A is unit lower triangular, element at row k, col i)
    movq %r10, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    vmovsd (%r14,%rax,8), %xmm2

    # B[k][j] = B + (k*n + j)*8
    movq %r10, %rax
    imulq %r13, %rax
    addq %r8, %rax
    vmovsd (%r15,%rax,8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1   # acc += A[k][i] * B[k][j]

    incq %r10
    jmp .L_k_loop

.L_k_done:
    vmulpd %xmm15, %xmm1, %xmm1      # acc *= alpha
    vmovsd %xmm1, (%r9)

    incq %r8
    jmp .L_j_loop

.L_next_i:
    incq %rbx
    jmp .L_i_loop

.L_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

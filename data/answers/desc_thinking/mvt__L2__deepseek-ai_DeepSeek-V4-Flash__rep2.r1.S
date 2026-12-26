.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

.text
mvt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r15         # n
    movq %rsi, %r12         # x1
    movq %rdx, %r13         # x2
    movq %rcx, %r14         # y_1
    movq %r8, %rbx          # y_2
    movq %r9, %rbp          # A

    xorq %r10, %r10         # i = 0
.Lloop_i:
    cmpq %r15, %r10
    jge .Ldone

    # Compute dot product for x1[i] += sum_j A[i*n+j] * y_1[j]
    # and x2[i] += sum_j A[j*n+i] * y_2[j]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulate for x1
    vxorpd %ymm1, %ymm1, %ymm1   # accumulate for x2
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator for transpose access

    xorq %r11, %r11             # j = 0
.Lloop_j:
    cmpq %r15, %r11
    jge .Lend_j

    # Process 4 elements at a time if possible
    movq %r15, %rax
    subq %r11, %rax             # n - j
    cmpq $4, %rax
    jl .Lscalar

    # Vectorized part (4 doubles)
    # For A[i*n+j] row access
    movq %r10, %rax
    imulq %r15, %rax            # i*n
    addq %r11, %rax             # i*n + j
    leaq (%rbp,%rax,8), %rcx    # &A[i*n+j]

    vmovupd (%rcx), %ymm3       # A[i*n+j .. j+3]
    vmovupd (%r14,%r11,8), %ymm4 # y_1[j..j+3]
    vmovupd (%rbx,%r11,8), %ymm5 # y_2[j..j+3]
    vmulpd %ymm4, %ymm3, %ymm6  # A*y_1
    vaddpd %ymm6, %ymm0, %ymm0
    vmulpd %ymm5, %ymm3, %ymm7  # A*y_2
    vaddpd %ymm7, %ymm1, %ymm1

    # For A^T: element (i,j) of A^T = A[j*n+i]
    movq %r11, %rax
    imulq %r15, %rax            # j*n
    addq %r10, %rax             # j*n + i
    leaq (%rbp,%rax,8), %rcx    # &A[j*n+i]

    vmovupd (%rcx), %ymm3       # A[j*n+i .. j*n+i+3]  (for consecutive j)
    vmovupd (%rbx,%r11,8), %ymm4 # y_2[j..j+3]
    vmulpd %ymm4, %ymm3, %ymm6  # A^T*y_2
    vaddpd %ymm6, %ymm2, %ymm2

    addq $4, %r11
    jmp .Lloop_j

.Lscalar:
    # Scalar part: handle remaining 1..3 elements
    # For A[i*n+j]
    movq %r10, %rax
    imulq %r15, %rax            # i*n
    addq %r11, %rax             # i*n + j
    leaq (%rbp,%rax,8), %rcx    # &A[i*n+j]

    movsd (%rcx), %xmm3
    mulsd (%r14,%r11,8), %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    # For A^T: element (i,j) = A[j*n+i]
    movq %r11, %rax
    imulq %r15, %rax            # j*n
    addq %r10, %rax             # j*n + i
    leaq (%rbp,%rax,8), %rcx    # &A[j*n+i]

    movsd (%rcx), %xmm3
    mulsd (%rbx,%r11,8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    incq %r11
    jmp .Lloop_j

.Lend_j:
    # Sum the lanes of ymm0 and ymm2 into scalars
    # For x1 accumulator (ymm0)
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # For x2 accumulator (ymm2)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Add to x1[i] and x2[i]
    addsd (%r12,%r10,8), %xmm0
    movsd %xmm0, (%r12,%r10,8)
    addsd (%r13,%r10,8), %xmm2
    movsd %xmm2, (%r13,%r10,8)

    incq %r10
    jmp .Lloop_i

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

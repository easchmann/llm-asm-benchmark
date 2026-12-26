# syrk - symmetric rank-k update
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C is n x n (row-major), A is n x m (row-major)
# Updates lower triangle of C: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j <= i

    .text
    .globl syrk

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rsi, %rbx          # rbx = m

    # Save alpha and beta
    subq $16, %rsp
    vmovsd %xmm0, 8(%rsp)     # save alpha
    vmovsd %xmm1, 0(%rsp)     # save beta

    # Compute m4 = m & -4
    movq %rbx, %r15
    andq $-4, %r15            # r15 = m4

    movq $0, %r14             # r14 = i = 0

outer_i:
    cmpq %r12, %r14
    jge .done

    # Compute C[i] pointer and A[i] pointer
    movq %r14, %rax
    imulq %r12, %rax          # rax = i * n
    shlq $3, %rax             # rax = i * n * 8
    leaq (%rdx,%rax), %r9     # r9 = C + i*n*8

    movq %r14, %rax
    imulq %rbx, %rax          # rax = i * m
    shlq $3, %rax             # rax = i * m * 8
    leaq (%rcx,%rax), %r8     # r8 = A + i*m*8

    movq $0, %r11             # r11 = j = 0

inner_j:
    cmpq %r14, %r11
    jg .next_i

    # Compute A[j] pointer
    movq %r11, %rax
    imulq %rbx, %rax          # rax = j * m
    shlq $3, %rax             # rax = j * m * 8
    leaq (%rcx,%rax), %r10    # r10 = A + j*m*8

    # Compute dot product d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Vector part first

    vzeroall %ymm2            # ymm2 = 0

    # Vector loop: 4 doubles at a time
    testq %r15, %r15
    jz .scalar_tail

    # Number of vector iterations
    movq %r15, %r13
    shrq $2, %r13             # r13 = m4 / 4

    # r8 = A[i][0], r10 = A[j][0]
vec_loop:
    testq %r13, %r13
    jz .after_vec

    vmovupd 0(%r8), %ymm0
    vmovupd 0(%r10), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $32, %r8
    addq $32, %r10
    decq %r13
    jmp vec_loop

.after_vec:
    # Reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm3
    vpaddq %xmm3, %ymm2, %ymm2
    vshufpd $0x1, %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %xmm2, %xmm2
    vmovlpd %xmm2, %xmm3      # xmm3 = dot product (vector part)

    # Scalar tail
    # r8 and r10 point to A[i][m4] and A[j][m4]
    movq %r15, %r13           # r13 = m4
scalar_tail:
    cmpq %rbx, %r13
    jge .update_c

    vmovsd 0(%r8), %xmm0
    vmovsd 0(%r10), %xmm1
    vmulpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm0, %xmm3, %xmm3
    addq $8, %r8
    addq $8, %r10
    addq $1, %r13
    jmp scalar_tail

.update_c:
    # xmm3 = dot product
    # C[i][j] is at r9 + j*8
    movq %r11, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %rax     # rax = &C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%rax), %xmm0
    vmovsd 0(%rsp), %xmm1      # beta
    vmulpd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rsp), %xmm1      # alpha
    vmulpd %xmm3, %xmm1, %xmm3 # alpha * dot
    vaddpd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)

    # Next j
    addq $1, %r11
    jmp inner_j

.next_i:
    addq $1, %r14
    jmp outer_i

.done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

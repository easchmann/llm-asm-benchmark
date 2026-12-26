.globl syrk
.text

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)

# System V AMD64 ABI arguments:
# %rdi: n
# %rsi: m
# %xmm0: alpha
# %xmm1: beta
# %rdx: C
# %rcx: A

syrk:
    # Scale beta and alpha to memory to free up register space.
    # Allocate 48 bytes for: alpha (0), beta (8), n (16), m (24), C (32), A (40)
    subq $48, %rsp
    vmovsd %xmm0, (%rsp)       # alpha
    vmovsd %xmm1, 8(%rsp)      # beta
    movq %rdi, 16(%rsp)        # n
    movq %rsi, 24(%rsp)        # m
    movq %rdx, 32(%rsp)        # C
    movq %rcx, 40(%rsp)        # A

    vmovsd (%rsp), %xmm7       # xmm7 = alpha
    vmovsd 8(%rsp), %xmm6      # xmm6 = beta
    vbroadcastsd %xmm7, %ymm7  # ymm7 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm6, %ymm4  # ymm4 = [beta, beta, beta, beta]

    xorq %r8, %r8              # i = 0

.L_row_loop:
    cmpq 16(%rsp), %r8         # if i == n
    jge .L_end

    movq %r8, %rax
    imulq 16(%rsp), %rax       # i * n
    leaq (%rax, %rax), %rax
    leaq (%rax, %rax), %rax
    leaq (%rax, %rax), %rax    # i * n * 8
    addq 32(%rsp), %rax        # &C[i, 0]
    movq %rax, %r9             # r9 = &C[i, 0]

    xorq %r11, %r11            # j = 0

.L_col_loop:
    cmpq %r8, %r11
    jg .L_next_i               # if j > i, break

    # Calculate j_limit = j + 4 if j + 4 <= i + 1, else i + 1
    movq %r11, %r10
    addq $4, %r10
    movq %r8, %r12
    incq %r12                  # i + 1
    cmpq %r12, %r10
    cmovg %r12, %r10           # r10 = min(j+4, i+1)

    # Load row i and row j of A
    # r13 = &A[i, 0]
    movq %r8, %rax
    imulq 24(%rsp), %rax       # i * m
    leaq (%rax, %rax), %rax
    leaq (%rax, %rax), %rax
    leaq (%rax, %rax), %rax    # i * m * 8
    addq 40(%rsp), %rax
    movq %rax, %r13            # r13 = &A[i, 0]

    # r14 = &A[j, 0]
    movq %r11, %rax
    imulq 24(%rsp), %rax       # j * m
    leaq (%rax, %rax), %rax
    leaq (%rax, %rax), %rax
    leaq (%rax, %rax), %rax    # j * m * 8
    addq 40(%rsp), %rax
    movq %rax, %r14            # r14 = &A[j, 0]

    # ymm5 = alpha * (A[i,:] dot A[j,:])
    vxorpd %ymm5, %ymm5, %ymm5
    xorq %rcx, %rcx            # k = 0
    movq 24(%rsp), %r15
    shrq $2, %r15              # m / 4

.L_dot_vec_loop:
    testq %r15, %r15
    jz .L_dot_sse_loop

    vmovupd (%r13, %rcx, 8), %ymm0
    vmovupd (%r14, %rcx, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm5, %ymm0, %ymm5

    addq $4, %rcx
    decq %r15
    jmp .L_dot_vec_loop

.L_dot_sse_loop:
    movq 24(%rsp), %r15
    andq $2, %r15
    jz .L_dot_scalar_loop

    vmovupd (%r13, %rcx, 8), %xmm0
    vmovupd (%r14, %rcx, 8), %xmm1
    vmulpd %xmm0, %xmm1, %xmm0
    vaddpd %xmm5, %xmm0, %xmm5

    addq $2, %rcx
    jmp .L_dot_scalar_loop

.L_dot_scalar_loop:
    cmpq 24(%rsp), %rcx
    jge .L_dot_done

    vmovsd (%r13, %rcx, 8), %xmm0
    vmovsd (%r14, %rcx, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm5, %xmm0, %xmm5

    incq %rcx
    jmp .L_dot_scalar_loop

.L_dot_done:
    # ymm5 = alpha * sum
    vmulpd %ymm5, %ymm7, %ymm5

    # Vector update
    cmpq %r11, %r10
    je .L_scalar_update

    vmovupd (%r9, %r11, 8), %ymm0
    vmulpd %ymm0, %ymm4, %ymm0
    vaddpd %ymm0, %ymm5, %ymm0
    vmovupd %ymm0, (%r9, %r11, 8)

    addq $4, %r11
    jmp .L_col_loop

.L_scalar_update:
    # Scalar update
    vmovsd (%r9, %r11, 8), %xmm0
    vmulsd %xmm0, %xmm6, %xmm0
    vaddsd %xmm0, %xmm5, %xmm0
    vmovsd %xmm0, (%r9, %r11, 8)

    incq %r11
    jmp .L_col_loop

.L_next_i:
    incq %r8
    jmp .L_row_loop

.L_end:
    addq $48, %rsp
    ret

    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # ---------------------------------------------------------------
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ---------------------------------------------------------------
    xor %r12, %r12            # i = 0
.L1_outer:
    cmp %r12, %rdi
    jle .L1_done

    mov %r12, %rbx
    imul %rdi, %rbx            # rbx = i*n
    lea (%r9,%rbx,8), %r13     # r13 = row pointer A + i*n*8

    xor %r14, %r14             # j = 0
    vxorpd %ymm0, %ymm0, %ymm0 # accumulator

.L1_vec:
    lea 4(%r14), %r15
    cmp %r15, %rdi
    jl .L1_reduce

    vmovupd (%r13,%r14,8), %ymm1   # A row chunk
    vmovupd (%rcx,%r14,8), %ymm2   # y_1 chunk
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    mov %r15, %r14
    jmp .L1_vec

.L1_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.L1_scalar:
    cmp %r14, %rdi
    jle .L1_store

    vmovsd (%r13,%r14,8), %xmm1
    vmovsd (%rcx,%r14,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r14
    jmp .L1_scalar

.L1_store:
    vmovsd (%rsi,%r12,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%r12,8)

    inc %r12
    jmp .L1_outer
.L1_done:

    # ---------------------------------------------------------------
    # Loop 2: x2[j] += sum_i A[i*n+j] * y_2[i]
    # ---------------------------------------------------------------
    xor %r12, %r12            # i = 0
.L2_outer:
    cmp %r12, %rdi
    jle .L2_done

    mov %r12, %rbx
    imul %rdi, %rbx            # rbx = i*n
    lea (%r9,%rbx,8), %r13     # r13 = row pointer A + i*n*8

    vbroadcastsd (%r8,%r12,8), %ymm0  # yi broadcast to all lanes

    xor %r14, %r14             # j = 0

.L2_vec:
    lea 4(%r14), %r15
    cmp %r15, %rdi
    jl .L2_scalar

    vmovupd (%r13,%r14,8), %ymm1   # A row chunk
    vmulpd %ymm0, %ymm1, %ymm1     # A[j]*yi
    vmovupd (%rdx,%r14,8), %ymm2   # x2 chunk
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r14,8)

    mov %r15, %r14
    jmp .L2_vec

.L2_scalar:
    cmp %r14, %rdi
    jle .L2_next

    vmovsd (%r13,%r14,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx,%r14,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%r14,8)

    inc %r14
    jmp .L2_scalar

.L2_next:
    inc %r12
    jmp .L2_outer
.L2_done:

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mvt, .-mvt

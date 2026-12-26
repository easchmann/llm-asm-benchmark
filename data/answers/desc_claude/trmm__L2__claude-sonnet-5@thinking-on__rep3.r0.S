    .globl trmm
    .text
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # m -> rdi, n -> rsi, alpha -> xmm0, A -> rdx, B -> rcx
    #
    # B = alpha * A^T * B, A unit lower triangular (only strictly lower part
    # of A is meaningful; diagonal implicitly 1).
    #
    # For i = 0..m-1:
    #   B[i][:] already holds the original row i (untouched so far)
    #   for k = i+1..m-1 (rows below i, still original since not yet written):
    #       B[i][:] += A[k][i] * B[k][:]
    #   B[i][:] *= alpha

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r8          # r8 = m
    movq %rsi, %r9          # r9 = n

    vbroadcastsd %xmm0, %ymm1   # ymm1 = alpha broadcast (4 lanes)

    movq %r9, %r12
    shlq $3, %r12           # r12 = row_bytes = n*8

    movq %r12, %r11
    andq $-32, %r11         # r11 = vec_limit = row_bytes rounded down to mult of 32

    xorq %r13, %r13         # i = 0
    movq %rcx, %r14         # row_i_ptr = B

.Louter:
    cmpq %r8, %r13
    jge .Lend

    movq %r13, %r15
    incq %r15               # k = i + 1

    movq %r14, %rbx
    addq %r12, %rbx          # row_k_ptr = row_i_ptr + row_bytes

.Linner:
    cmpq %r8, %r15
    jge .Lscale

    # address of A[k][i] = A + (k*m + i)*8
    movq %r15, %rax
    imulq %r8, %rax
    addq %r13, %rax
    leaq (%rdx,%rax,8), %rax
    movsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq %rsi, %rsi

.Lvec:
    cmpq %r11, %rsi
    jge .Lrem
    vmovupd (%rbx,%rsi), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%r14,%rsi), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rsi)
    addq $32, %rsi
    jmp .Lvec

.Lrem:
    cmpq %r12, %rsi
    jge .Lk_next
    movsd (%rbx,%rsi), %xmm4
    mulsd %xmm2, %xmm4
    addsd (%r14,%rsi), %xmm4
    movsd %xmm4, (%r14,%rsi)
    addq $8, %rsi
    jmp .Lrem

.Lk_next:
    addq %r12, %rbx
    incq %r15
    jmp .Linner

.Lscale:
    xorq %rsi, %rsi
.Lscale_vec:
    cmpq %r11, %rsi
    jge .Lscale_rem
    vmovupd (%r14,%rsi), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rsi)
    addq $32, %rsi
    jmp .Lscale_vec
.Lscale_rem:
    cmpq %r12, %rsi
    jge .Louter_next
    movsd (%r14,%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r14,%rsi)
    addq $8, %rsi
    jmp .Lscale_rem

.Louter_next:
    addq %r12, %r14
    incq %r13
    jmp .Louter

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

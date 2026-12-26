/* trmm: void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * For each row i of B (increasing order):
 *   for each column j:
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * A is unit lower triangular (only entries below the diagonal are used).
 *
 * SysV AMD64 ABI:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

    .globl trmm
    .text
    .type trmm,@function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movq %rdx, %r10         # A
    movq %rcx, %r11         # B

    leaq (,%r9,8), %r12     # rowB_bytes = n*8
    leaq (,%r8,8), %r13     # rowA_bytes = m*8

    vbroadcastsd %xmm0, %ymm1   # alpha broadcast to 4 lanes (xmm0 left intact)

    xorq %rax, %rax             # i = 0
    movq %r11, %rbx             # Bi_ptr = B + 0
    movq %r10, %r14
    addq %r13, %r14              # A_col_i_start = A + rowA_bytes  (addr of A[1][0])

.Louter:
    cmpq %r8, %rax
    jge .Ldone

    movq %r8, %rcx
    subq %rax, %rcx
    decq %rcx                    # kcount = m - i - 1

    xorq %rsi, %rsi              # j_bytes = 0

.Lvec_loop:
    leaq 32(%rsi), %r15
    cmpq %r12, %r15
    jg .Lrem_loop

    vmovupd (%rbx,%rsi), %ymm2   # acc = B[i][j..j+3]

    movq %r14, %r10               # kptr_A = A_col_i_start
    leaq (%rbx,%r12), %r11
    addq %rsi, %r11                # kptr_B = Bi_ptr + rowB_bytes + j_bytes
    movq %rcx, %rdi                # k counter

.Lk_vec:
    testq %rdi, %rdi
    jz .Lk_vec_end

    vbroadcastsd (%r10), %ymm3
    vmovupd (%r11), %ymm4
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    addq %r13, %r10
    addq %r12, %r11
    decq %rdi
    jmp .Lk_vec

.Lk_vec_end:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rsi)

    addq $32, %rsi
    jmp .Lvec_loop

.Lrem_loop:
    cmpq %r12, %rsi
    jge .Lnext_i

    movsd (%rbx,%rsi), %xmm2

    movq %r14, %r10
    leaq (%rbx,%r12), %r11
    addq %rsi, %r11
    movq %rcx, %rdi

.Lk_scalar:
    testq %rdi, %rdi
    jz .Lk_scalar_end

    movsd (%r10), %xmm3
    movsd (%r11), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2

    addq %r13, %r10
    addq %r12, %r11
    decq %rdi
    jmp .Lk_scalar

.Lk_scalar_end:
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rbx,%rsi)

    addq $8, %rsi
    jmp .Lrem_loop

.Lnext_i:
    addq %r12, %rbx
    leaq 8(%r14,%r13), %r14
    incq %rax
    jmp .Louter

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm

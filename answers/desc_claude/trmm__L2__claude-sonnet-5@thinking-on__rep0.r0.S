# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# B := alpha * A^T * B
# A is m x m, unit lower triangular (only strictly-lower part used, diag = 1)
# B is m x n, row-major, overwritten with the result.
#
# For row i (processed in increasing order):
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
# Processing i from 0 upward is safe in-place: the sum only reads rows
# k > i of B, which have not yet been overwritten when row i is processed.

.text
.globl trmm
.type trmm, @function
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r12          # m
    mov %rsi, %r13          # n
    mov %rdx, %r14          # A
    mov %rcx, %r15          # B

    vbroadcastsd %xmm0, %ymm15   # ymm15 = alpha broadcast to 4 lanes

    mov %r12, %rbx
    shl $3, %rbx             # rowBytesA = m*8

    mov %r13, %r9
    shl $3, %r9              # rowBytesB = n*8

    mov %r13, %rax
    and $-4, %rax
    shl $3, %rax
    mov %rax, %r10           # nVec4Bytes = (n & ~3) * 8

    mov %r13, %r11
    and $3, %r11             # nRemCount = n & 3

    lea 8(%rbx), %rbp        # diagInc = rowBytesA + 8

    xor %rcx, %rcx           # i = 0
    mov %r15, %rsi           # row_i_ptr = B
    mov %r14, %rdi           # A_diag_ptr = A  (points at A[i][i])

.Louter:
    cmp %r12, %rcx
    jge .Louter_done

    mov %r12, %r8
    sub %rcx, %r8
    dec %r8                  # remaining = m - i - 1

    test %r8, %r8
    jz .Lscale

    lea (%rsi,%r9), %r13      # row_k_ptr = row_i_ptr + rowBytesB  (k = i+1)
    lea (%rdi,%rbx), %r14      # A_ki_ptr  = A_diag_ptr + rowBytesA (A[i+1][i])

.Linner:
    vbroadcastsd (%r14), %ymm1   # ymm1 = A[k][i] broadcast

    xor %rax, %rax
.Lvecj:
    cmp %r10, %rax
    jge .Lvecj_done
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%r13,%rax), %ymm3
    vmulpd %ymm1, %ymm3, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)
    add $32, %rax
    jmp .Lvecj
.Lvecj_done:

    mov %r11, %rdx
    test %rdx, %rdx
    jz .Lremk_done
.Lremk:
    vmovsd (%rsi,%rax), %xmm2
    vmovsd (%r13,%rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rax)
    add $8, %rax
    dec %rdx
    jnz .Lremk
.Lremk_done:

    add %r9, %r13
    add %rbx, %r14
    dec %r8
    jnz .Linner

.Lscale:
    xor %rax, %rax
.Lvecscale:
    cmp %r10, %rax
    jge .Lvecscale_done
    vmovupd (%rsi,%rax), %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax)
    add $32, %rax
    jmp .Lvecscale
.Lvecscale_done:

    mov %r11, %rdx
    test %rdx, %rdx
    jz .Lscale_done
.Lremscale:
    vmovsd (%rsi,%rax), %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rax)
    add $8, %rax
    dec %rdx
    jnz .Lremscale
.Lscale_done:

    add %r9, %rsi
    add %rbp, %rdi
    inc %rcx
    jmp .Louter

.Louter_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size trmm, .-trmm

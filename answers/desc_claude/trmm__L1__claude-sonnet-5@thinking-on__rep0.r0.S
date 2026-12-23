# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# A is unit lower triangular (m x m), row-major, only entries with row>col are used.
# B is (m x n), row-major, input/output.
#
# for i = 0 .. m-1:
#     for j = 0 .. n-1:
#         B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
# Implemented as, for each row i (processed in increasing order, so rows k>i
# are still untouched when row i is computed):
#     row_i = B[i][:]
#     for k = i+1 .. m-1:
#         row_i += A[k][i] * B[k][:]
#     B[i][:] = alpha * row_i

    .text
    .globl trmm
    .p2align 4
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8          # m
    mov %rsi, %r9          # n
    mov %rdx, %r10         # A
    mov %rcx, %r11         # B  -> will be used as Bi_ptr

    vbroadcastsd %xmm0, %ymm1   # ymm1 = {alpha,alpha,alpha,alpha}

    lea 0(,%r9,8), %rbx    # rbx = n*8  (row stride of B, bytes)
    lea 0(,%r8,8), %r12    # r12 = m*8  (row stride of A, bytes)

    mov %r10, %r15         # Acol_base = A + i*8   (i = 0 initially)
    xor %r13, %r13         # i = 0

.Louter:
    cmp %r8, %r13
    jge .Ldone

    # k_count = (m - 1) - i   (number of k iterations, k = i+1 .. m-1)
    mov %r8, %r14
    dec %r14
    sub %r13, %r14

    # Ak_ptr = Acol_base + (i+1)*m*8   == address of A[i+1][i]
    lea 1(%r13), %rax
    imul %r12, %rax
    lea (%r15,%rax), %rbp

    # Bk_ptr = Bi_ptr + n*8  == address of B[i+1][0]
    lea (%r11,%rbx), %rcx

    test %r14, %r14
    jz .Lscale

.Lkloop:
    vbroadcastsd (%rbp), %ymm2     # a_ki broadcast to 4 lanes

    mov %r9, %rsi
    shr $2, %rsi                   # number of 4-wide chunks
    xor %rdx, %rdx                 # byte offset

.Lj_vec:
    test %rsi, %rsi
    jz .Lj_rem_setup
    vmovupd (%r11,%rdx), %ymm3     # B_i chunk
    vmovupd (%rcx,%rdx), %ymm4     # B_k chunk
    vmulpd %ymm2, %ymm4, %ymm4     # a_ki * B_k
    vaddpd %ymm4, %ymm3, %ymm3     # B_i + a_ki*B_k
    vmovupd %ymm3, (%r11,%rdx)
    add $32, %rdx
    dec %rsi
    jmp .Lj_vec

.Lj_rem_setup:
    mov %r9, %rsi
    and $3, %rsi
.Lj_rem:
    test %rsi, %rsi
    jz .Lk_next
    vmovsd (%r11,%rdx), %xmm3
    vmovsd (%rcx,%rdx), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rdx)
    add $8, %rdx
    dec %rsi
    jmp .Lj_rem

.Lk_next:
    add %r12, %rbp
    add %rbx, %rcx
    dec %r14
    jnz .Lkloop

.Lscale:
    mov %r9, %rsi
    shr $2, %rsi
    xor %rdx, %rdx
.Lscale_vec:
    test %rsi, %rsi
    jz .Lscale_rem_setup
    vmovupd (%r11,%rdx), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rdx)
    add $32, %rdx
    dec %rsi
    jmp .Lscale_vec
.Lscale_rem_setup:
    mov %r9, %rsi
    and $3, %rsi
.Lscale_rem:
    test %rsi, %rsi
    jz .Lnext_i
    vmovsd (%r11,%rdx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%r11,%rdx)
    add $8, %rdx
    dec %rsi
    jmp .Lscale_rem

.Lnext_i:
    add %rbx, %r11         # Bi_ptr += n*8
    add $8, %r15            # Acol_base += 8
    inc %r13
    jmp .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

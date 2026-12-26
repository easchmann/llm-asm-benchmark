    .text
    .globl  trmm
    .type   trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# B := alpha * A^T * B, where A is unit lower triangular (m x m) and
# B is m x n, both row-major.
#
# Row i of the result is: alpha * ( B[i] + sum_{k=i+1}^{m-1} A[k][i]*B[k] ).
# Rows are processed from i = 0 upward, so every row k > i is still in its
# original state when read.  The diagonal of A (implicit 1) and its upper
# triangle are never accessed.

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm15      # alpha in all lanes (xmm15 = scalar alpha)

    mov     %rsi, %r9
    shl     $3, %r9                 # r9  = n*8  (B row stride)
    mov     %rdi, %r11
    shl     $3, %r11                # r11 = m*8  (A row stride)
    mov     %rsi, %rbp
    and     $-4, %rbp
    shl     $3, %rbp                # rbp = (n & ~3)*8 (end of vector columns)

    xor     %r8d, %r8d              # i = 0
    mov     %rcx, %rbx              # rbx = &B[i][0]
    mov     %rdx, %r12              # r12 = &A[0][i]
    mov     %r11, %r13              # r13 = (i+1)*m*8

.Li_loop:
    xor     %r15d, %r15d            # j byte offset = 0

# ---- vector part: 4 columns of B at a time ----
.Lchunk_loop:
    cmp     %rbp, %r15
    jae     .Lscalar_cols

    lea     (%r12,%r13), %r14       # r14 = &A[i+1][i]
    lea     (%rbx,%r9), %rax
    add     %r15, %rax              # rax = &B[i+1][j]
    lea     -1(%rdi), %r10
    sub     %r8, %r10               # r10 = m-1-i (# of k terms)

    vmovupd (%rbx,%r15), %ymm2      # acc0 = B[i][j..j+3]
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    cmp     $4, %r10
    jb      .Lk_tail_vec

.Lk_quad:                           # 4 k-steps per iteration
    vbroadcastsd (%r14), %ymm1
    vmovupd (%rax), %ymm0
    vbroadcastsd (%r14,%r11), %ymm5
    vmovupd (%rax,%r9), %ymm4
    vmulpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm3, %ymm3
    lea     (%rax,%r9,2), %rax
    lea     (%r14,%r11,2), %r14
    vbroadcastsd (%r14), %ymm1
    vmovupd (%rax), %ymm0
    vbroadcastsd (%r14,%r11), %ymm5
    vmovupd (%rax,%r9), %ymm4
    vmulpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm0, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm7, %ymm7
    lea     (%rax,%r9,2), %rax
    lea     (%r14,%r11,2), %r14
    sub     $4, %r10
    cmp     $4, %r10
    jae     .Lk_quad

.Lk_tail_vec:                       # 0..3 remaining k-steps
    test    %r10, %r10
    jle     .Lk_done_vec
.Lk_tail_vec_loop:
    vbroadcastsd (%r14), %ymm1
    vmovupd (%rax), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     %r9, %rax
    add     %r11, %r14
    dec     %r10
    jnz     .Lk_tail_vec_loop

.Lk_done_vec:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2    # scale by alpha
    vmovupd %ymm2, (%rbx,%r15)
    add     $32, %r15
    jmp     .Lchunk_loop

# ---- scalar remainder columns (n mod 4) ----
.Lscalar_cols:
    cmp     %r9, %r15
    jae     .Li_next

    lea     (%r12,%r13), %r14       # &A[i+1][i]
    lea     (%rbx,%r9), %rax
    add     %r15, %rax              # &B[i+1][j]
    lea     -1(%rdi), %r10
    sub     %r8, %r10               # m-1-i

    vmovsd  (%rbx,%r15), %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    cmp     $2, %r10
    jb      .Lk_tail_scalar
.Lk_pair:
    vmovsd  (%rax), %xmm0
    vmulsd  (%r14), %xmm0, %xmm0
    vmovsd  (%rax,%r9), %xmm1
    vmulsd  (%r14,%r11), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm3, %xmm3
    lea     (%rax,%r9,2), %rax
    lea     (%r14,%r11,2), %r14
    sub     $2, %r10
    cmp     $2, %r10
    jae     .Lk_pair

.Lk_tail_scalar:
    test    %r10, %r10
    jle     .Lk_done_scalar
    vmovsd  (%rax), %xmm0
    vmulsd  (%r14), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

.Lk_done_scalar:
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2    # scale by alpha
    vmovsd  %xmm2, (%rbx,%r15)
    add     $8, %r15
    jmp     .Lscalar_cols

.Li_next:
    inc     %r8
    add     %r9, %rbx               # next row of B
    add     $8, %r12                # next column of A
    add     %r11, %r13              # (i+1)*m*8 for new i
    cmp     %rdi, %r8
    jb      .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits

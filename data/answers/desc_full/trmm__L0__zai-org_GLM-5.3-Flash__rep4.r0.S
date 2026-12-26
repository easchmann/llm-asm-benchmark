# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes:
#   for i in [0,m):
#     for j in [0,n):
#       acc = B[i*n+j] + sum_{k=i+1..m-1} A[k*m+i] * B[k*n+j]
#       B[i*n+j] = alpha * acc
#
# Strategy: process i in ascending order. When updating row i, rows k>i are
# still untouched (original values), exactly as the reference requires.
# For each i, the update over k is an accumulation of scaled rows:
#   B_row_i[j..] += A[k*m+i] * B_row_k[j..]
# which vectorizes over j using AVX (4 doubles per vector). The last
# (n & ~3) ... full vectors are handled by a vector kernel, the remaining
# columns by a scalar tail. FMA is not used.

    .text
    .p2align 4
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    vbroadcastsd %xmm0, %ymm15          # %ymm15 = alpha broadcast (4x)

    mov     %rsi, %r12
    shl     $3, %r12                    # %r12 = 8*n  (B row stride, bytes)
    mov     %rdi, %r13
    shl     $3, %r13                    # %r13 = 8*m  (A row stride, bytes)
    mov     %rsi, %r14
    and     $-4, %r14                   # %r14 = n & ~3 (number of full-vector columns)

    xor     %r8, %r8                    # %r8 = i

.Li_loop:
    # %rbx = &B[i*n]  (row i of B)
    mov     %r8, %rbx
    imul    %r12, %rbx
    add     %rcx, %rbx

    # %rbp = 8*m + 8, used for coefficient-pointer setup
    lea     8(%r13), %rbp

    xor     %r10, %r10                  # %r10 = j (column index)

.Lblk:
    cmp     %r14, %r10
    jae     .Ltail

    # Reset coefficient pointer: %rax = &A[i + (i+1)*m]
    mov     %r8, %rax
    imul    %rbp, %rax                  # i*(8*m+8)
    add     %r13, %rax
    add     %rdx, %rax

    # Load 4 accumulators with B[i][j..j+15]
    vmovupd (%rbx,%r10,8), %ymm0
    vmovupd 32(%rbx,%r10,8), %ymm1
    vmovupd 64(%rbx,%r10,8), %ymm2
    vmovupd 96(%rbx,%r10,8), %ymm3

    # %r11 = &B[(i+1)*n + j]
    lea     (%rbx,%r12,1), %r11
    lea     (%r11,%r10,8), %r11

    mov     %rdi, %r9
    sub     %r8, %r9                    # %r9 = m - i - 1 (number of k rows)
    test    %r9, %r9
    jz      .Lk_done
    .p2align 4
.Lk:
    vbroadcastsd (%rax), %ymm4           # coef = A[k*m+i]
    vmulpd  %ymm4, (%r11), %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm4, 32(%r11), %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm4, 64(%r11), %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm4, 96(%r11), %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     %r13, %rax                  # next A column element
    add     %r12, %r11                  # next B row
    dec     %r9
    jnz     .Lk
.Lk_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%r10,8)
    vmovupd %ymm1, 32(%rbx,%r10,8)
    vmovupd %ymm2, 64(%rbx,%r10,8)
    vmovupd %ymm3, 96(%rbx,%r10,8)

    add     $4, %r10
    jmp     .Lblk

.Ltail:
    cmp     %rsi, %r10
    jae     .Li_next

.Ltj:
    # Reset coefficient pointer for this column: %rax = &A[i + (i+1)*m]
    lea     8(%r13), %rbp
    mov     %r8, %rax
    imul    %rbp, %rax
    add     %r13, %rax
    add     %rdx, %rax

    vmovsd  (%rbx,%r10,8), %xmm1        # acc = B[i][j]

    # %r11 = &B[(i+1)*n + j]
    lea     (%rbx,%r12,1), %r11
    lea     (%r11,%r10,8), %r11

    mov     %rdi, %r9
    sub     %r8, %r9                    # %r9 = m - i - 1
    test    %r9, %r9
    jz      .Ltk_done
.Ltk:
    vmovsd  (%r11), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2        # A[k*m+i] * B[k][j]
    vaddsd  %xmm2, %xmm1, %xmm1
    add     %r13, %rax
    add     %r12, %r11
    dec     %r9
    jnz     .Ltk
.Ltk_done:
    vmulsd  %xmm15, %xmm1, %xmm1        # scale by alpha
    vmovsd  %xmm1, (%rbx,%r10,8)

    inc     %r10
    cmp     %rsi, %r10
    jb      .Ltj

.Li_next:
    inc     %r8
    cmp     %rdi, %r8
    jb      .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.Lend:
    .size trmm, .Lend-trmm

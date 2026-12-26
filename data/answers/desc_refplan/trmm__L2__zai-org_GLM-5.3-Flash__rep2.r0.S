# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B, A unit lower triangular (only strictly lower part used).
# Row-major. In place: process rows in increasing i; row i uses only rows k > i,
# which have not been overwritten yet.
#
# Registers (System V): rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha.
# Internals:
#   rdi = m, rsi = n, rbp = A base, rbx = row index i, r12 = n & -4 (# vector cols)
#   r8  = pointer to B row i, r11 = 8*n (row stride of B in bytes)
#   r9  = k - i, r10 = pointer to B row k, rax = pointer to A[k][i]
#   rdx, rcx = scratch
#   ymm0 = alpha broadcast (low lane = alpha, used as scalar too),
#   ymm2 = broadcast of A[k][i], ymm3/ymm4 temporaries.

    .text
    .globl trmm
trmm:
    push    %rbx
    push    %rbp
    push    %r12

    mov     %rdx, %rbp          # rbp = A
    mov     %rcx, %r8           # r8 = B row i pointer (starts at B)
    mov     %rsi, %r11
    shl     $3, %r11            # r11 = 8*n (B row stride in bytes)
    mov     %rsi, %r12
    and     $-4, %r12           # r12 = n & -4
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha in every lane (low lane = alpha)
    xor     %ebx, %ebx          # i = 0

.Lrow_loop:
    cmp     %rdi, %rbx
    jge     .Ldone

    # count = m - i - 1 (number of k > i rows); i < m so count >= 0
    mov     %rdi, %rcx
    sub     %rbx, %rcx
    dec     %rcx
    jz      .Lscale_row         # i == m-1: only scaling

    # rax = A + 8*((i+1)*m + i)  -> address of A[i+1][i]
    mov     %rbx, %rax
    inc     %rax
    imul    %rdi, %rax
    add     %rbx, %rax
    shl     $3, %rax
    add     %rbp, %rax
    mov     $1, %r9             # r9 = k - i = 1

.Lk_loop:
    vbroadcastsd (%rax), %ymm2   # ymm2 = A[k][i]
    # r10 = B + 8*(k*n) = row i pointer + (k-i)*8*n
    mov     %r9, %r10
    imul    %r11, %r10
    add     %r8, %r10

    # vector part: j = 0 .. (n & -4) step 4
    xor     %edx, %edx
    test    %r12, %r12
    jz      .Lscalar_j
.Lv_loop:
    vmovupd (%r10,%rdx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3      # A[k][i]*B[k][j..j+3]
    vmovupd (%r8,%rdx,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4      # B[i][j..] + product
    vmovupd %ymm4, (%r8,%rdx,8)
    add     $4, %rdx
    cmp     %r12, %rdx
    jb      .Lv_loop

.Lscalar_j:
    cmp     %rsi, %rdx
    jge     .Lnext_k
.Ls_loop:
    vmovsd  (%r10,%rdx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r8,%rdx,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rdx,8)
    inc     %rdx
    cmp     %rsi, %rdx
    jb      .Ls_loop

.Lnext_k:
    lea     (%rax,%rdi,8), %rax  # A[k][i] += 8*m -> A[k+1][i]
    inc     %r9
    dec     %rcx
    jnz     .Lk_loop

.Lscale_row:
    # row i *= alpha, vector part
    xor     %edx, %edx
    test    %r12, %r12
    jz      .Ls_scale
.Lvs_loop:
    vmovupd (%r8,%rdx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rdx,8)
    add     $4, %rdx
    cmp     %r12, %rdx
    jb      .Lvs_loop

.Ls_scale:
    cmp     %rsi, %rdx
    jge     .Lnext_row
.Lss_loop:
    vmovsd  (%r8,%rdx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3   # reads low lane of ymm0 (= alpha)
    vmovsd  %xmm3, (%r8,%rdx,8)
    inc     %rdx
    cmp     %rsi, %rdx
    jb      .Lss_loop

.Lnext_row:
    add     %r11, %r8            # advance to B row i+1
    inc     %rbx
    jmp     .Lrow_loop

.Ldone:
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

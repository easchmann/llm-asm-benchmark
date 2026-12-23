# void trmm(long m, long n, double alpha, const double *A, double *B)
# B := alpha * (A^T * B), where A is unit lower triangular (m x m), B is m x n.
# Row-major. Only entries A[k][i] with k > i are used; diagonal is implicitly 1.

    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push   %rbx
    push   %r12
    push   %r13

    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    mov    %rsi, %r12
    and    $-4, %r12            # r12 = n & -4 (vector column bound)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast (low lane = alpha)

    mov    %rdi, %r13
    shl    $3, %r13             # r13 = 8*m (A row stride in bytes)

    xor    %r9d, %r9d           # r9 = i (row index)
    mov    %rcx, %r8            # r8 = B + 8*n*i (row i of B)

.Lrow_loop:                     # while (i < m)
    cmp    %rdi, %r9
    jae    .Ldone

    # ---- k loop setup: k = i+1, B row k, &A[k][i] ----
    lea    1(%r9), %r11         # r11 = k
    lea    (%r8,%rsi,8), %r10   # r10 = B row i+1 (first k row)
    mov    %r9, %rax
    imul   %rdi, %rax           # i*m
    add    %rdi, %rax           # + m  (k = i+1)
    add    %r9, %rax            # + i
    shl    $3, %rax
    add    %rdx, %rax           # rax = &A[i+1][i]

.Lk_loop:                       # while (k < m)
    cmp    %rdi, %r11
    jae    .Lscale_row

    vbroadcastsd (%rax), %ymm2 # ymm2 = A[k][i] broadcast to all lanes

    xor    %ebx, %ebx           # j = 0
.Lvec_loop:                     # vector part: j < n & -4, step 4
    cmp    %r12, %rbx
    jae    .Lvec_tail
    vmovupd (%r10,%rbx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    add    $4, %rbx
    jmp    .Lvec_loop
.Lvec_tail:                     # scalar tail: j < n
    cmp    %rsi, %rbx
    jae    .Lk_next
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%r8,%rbx,8), %xmm3, %xmm4
    vmovsd %xmm4, (%r8,%rbx,8)
    inc    %rbx
    jmp    .Lvec_tail

.Lk_next:
    add    %r13, %rax           # &A[k][i] += 8*m
    lea    (%r10,%rsi,8), %r10  # B row k += 8*n
    inc    %r11
    jmp    .Lk_loop

.Lscale_row:
    # row i = alpha * row i  (no k iterations touched it when i = m-1)
    xor    %ebx, %ebx           # j = 0
.Lsvec_loop:                    # vector part
    cmp    %r12, %rbx
    jae    .Lsvec_tail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add    $4, %rbx
    jmp    .Lsvec_loop
.Lsvec_tail:                    # scalar tail
    cmp    %rsi, %rbx
    jae    .Lrow_next
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc    %rbx
    jmp    .Lsvec_tail

.Lrow_next:
    lea    (%r8,%rsi,8), %r8    # B row i += 8*n
    inc    %r9
    jmp    .Lrow_loop

.Ldone:
    vzeroupper
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    .size trmm, .-trmm

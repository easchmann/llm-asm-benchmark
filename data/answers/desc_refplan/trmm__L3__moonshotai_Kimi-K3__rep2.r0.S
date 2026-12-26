# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes B = alpha * A^T * B in place, where A is unit lower triangular.
# Result row i = alpha * (B[i] + sum_{k=i+1..m-1} A[k][i] * B[k]).
# Rows are processed in increasing i; row i only reads rows k > i, which
# have not been overwritten yet, so the in-place update is safe.
#
# Register use:
#   r9  = i            r8  = &B[i][0]
#   r11 = k            r10 = &B[k][0]
#   rbx = j            r12 = n & -4
#   rax = &A[k][i] (advances by 8*m per k)
#   ymm0 = alpha broadcast, ymm2 = A[k][i] broadcast, ymm3/xmm3 = temp

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %r12
    andq    $-4, %r12               # r12 = n & -4 (vector part length)
    vbroadcastsd %xmm0, %ymm0       # ymm0 = {alpha, alpha, alpha, alpha}

    xorq    %r9, %r9                # i = 0
    movq    %rcx, %r8               # r8 = &B[0][0]

.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone                  # while (i < m)

    # ---- accumulate B[i] += A[k][i] * B[k] for k = i+1 .. m-1 ----
    leaq    1(%r9), %r11            # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale_row             # no k iterations -> only scale

    leaq    (%r8,%rsi,8), %r10      # r10 = &B[k][0]  (k = i+1)
    movq    %r11, %rax
    imulq   %rdi, %rax              # k*m
    addq    %r9, %rax               # k*m + i
    leaq    (%rdx,%rax,8), %rax     # rax = &A[k][i]

.Lk_loop:
    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i] in all lanes
    xorq    %rbx, %rbx              # j = 0
.Lk_vec:
    cmpq    %r12, %rbx
    jge     .Lk_tail
    vmovupd (%r10,%rbx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3     # A[k][i] * B[k][j..j+3]
    vaddpd  (%r8,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)     # B[i][j..j+3] += ...
    addq    $4, %rbx
    jmp     .Lk_vec
.Lk_tail:
    cmpq    %rsi, %rbx
    jge     .Lk_next
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3     # low lane of ymm2 is A[k][i]
    vaddsd  (%r8,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Lk_tail
.Lk_next:
    incq    %r11                    # ++k
    cmpq    %rdi, %r11
    jge     .Lscale_row
    leaq    (%r10,%rsi,8), %r10     # &B[k+1][0]
    leaq    (%rax,%rdi,8), %rax     # &A[k+1][i]
    jmp     .Lk_loop

    # ---- scale row i by alpha (diagonal of A is 1) ----
.Lscale_row:
    xorq    %rbx, %rbx              # j = 0
.Ls_vec:
    cmpq    %r12, %rbx
    jge     .Ls_tail
    vmulpd  (%r8,%rbx,8), %ymm0, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .Ls_vec
.Ls_tail:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
    vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    jmp     .Ls_tail

.Lnext_row:
    incq    %r9                     # ++i
    leaq    (%r8,%rsi,8), %r8       # &B[i+1][0]
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# For each row i of B (in increasing order):
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# Rows k > i are only read while processing row i and are still untouched
# (they are scaled later), so the update can be done in place.
# A is unit lower triangular: only entries with k > i are read.
#
# System V registers on entry:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Internal register usage:
#   rbx = column index j              (callee-saved)
#   r12 = n & -4  (vector tail bound) (callee-saved)
#   r9  = row index i
#   r8  = &B[i][0]
#   r11 = row index k
#   r10 = &B[k][0]
#   rax = &A[k][i]
#   ymm0 = alpha broadcast (low xmm lane = alpha, used for scalar code)
#   ymm2 = broadcast of A[k][i] (low xmm lane used for scalar code)
#   ymm3, ymm4 = temporaries

    .text
    .globl trmm
    .p2align 4
    .type trmm, @function
trmm:
    push    %rbx
    push    %r12

    vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha in every lane
    mov     %rsi, %r12
    and     $-4, %r12                # r12 = n & ~3  (vector column bound)
    xor     %r9d, %r9d               # i = 0
    mov     %rcx, %r8                # r8 = B (row i pointer)

.Li_loop:
    # ---- k loop: k = i+1 .. m-1 ------------------------------------
    lea     1(%r9), %r11             # k = i + 1
    cmp     %rdi, %r11
    jge     .Lk_done                 # no rows below row i

    # rax = &A[i+1][i] = A + 8*((i+1)*m + i)
    mov     %r9, %rax
    imul    %rdi, %rax               # i * m
    lea     (%rdx,%rax,8), %rax      # &A[i][0] = A + 8*i*m
    lea     (%rax,%r9,8), %rax       # &A[i][i] = A + 8*(i*m + i)
    lea     (%rax,%rdi,8), %rax      # &A[i+1][i] = A + 8*((i+1)*m + i)

    lea     (%r8,%rsi,8), %r10       # &B[i+1][0] = r8 + 8*n

.Lk_loop:
    vmovddup (%rax), %ymm2            # ymm2 = A[k][i] in every lane

    xor     %ebx, %ebx               # j = 0
.Lvec:
    vmovupd (%r8,%rbx,8), %ymm3       # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4      # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4       # A[k][i] * B[k][j..]
    vaddpd  %ymm3, %ymm4, %ymm4       # += old B[i][j..]
    vmovupd %ymm4, (%r8,%rbx,8)
    add     $4, %rbx
    cmp     %r12, %rbx
    jb      .Lvec

.Lscal:
    cmp     %rsi, %rbx                # j < n ?
    jae     .Lk_next
    vmovsd  (%r8,%rbx,8), %xmm3       # B[i][j]
    vmovsd  (%r10,%rbx,8), %xmm4      # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4       # A[k][i] * B[k][j]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)
    inc     %rbx
    jmp     .Lscal

.Lk_next:
    lea     (%r10,%rsi,8), %r10       # next row of B
    lea     (%rax,%rdi,8), %rax       # &A[k+1][i] += 8*m
    inc     %r11
    cmp     %rdi, %r11
    jb      .Lk_loop

.Lk_done:
    # ---- scale row i by alpha --------------------------------------
    xor     %ebx, %ebx                # j = 0
.Lsvc:
    cmp     %r12, %rbx
    jae     .Lsss
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .Lsvc
.Lsss:
    cmp     %rsi, %rbx                # j < n ?
    jae     .Lrow_next
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    jmp     .Lsss

.Lrow_next:
    lea     (%r8,%rsi,8), %r8         # &B[i+1][0]
    inc     %r9
    cmp     %rdi, %r9
    jb      .Li_loop

    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size trmm, .-trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * A^T * B, where A is m x m unit lower triangular
# (row-major, only strictly lower part read) and B is m x n row-major,
# overwritten in place. AVX only, no AVX-512, no function calls.
#
# Register usage (System V):
#   rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
#   rbx = column index j (callee-saved)
#   r12 = n & -4, vector part length (callee-saved)
#   r9  = row index i
#   r8  = B + 8*n*i, pointer to row i of B
#   r11 = iteration count / scratch
#   rax = &A[k][i], advances by 8*m per k
#   r10 = B + 8*n*k, pointer to row k of B
#   ymm0 = alpha broadcast, ymm2 = A[k][i] broadcast, ymm3/ymm4 temps

    .text
    .globl trmm
trmm:
    push %rbx
    push %r12

    vbroadcastsd %xmm0, %ymm0      # ymm0 = alpha in all lanes (xmm0 keeps alpha)
    mov %rsi, %r12
    and $-4, %r12                  # r12 = n & -4 (vector part length)

    mov %rcx, %r8                  # r8 = B + 8*n*i (pointer to row i)
    xor %r9d, %r9d                 # i = 0

.Li_loop:
    # rax = A + 8*(i*m + i)  ->  advance by one row to &A[i+1][i],
    # so the first k iteration reads A[i+1][i], never the diagonal A[i][i]
    mov %r9, %r11
    imul %rdi, %r11
    add %r9, %r11
    lea (%rdx,%r11,8), %rax
    lea (%rax,%rdi,8), %rax        # rax = &A[i+1][i]

    # count = m - i - 1  (number of k iterations)
    mov %rdi, %r11
    sub %r9, %r11
    sub $1, %r11
    test %r11, %r11
    je .Lscale_row                 # i == m-1: nothing to accumulate

    lea (%r8,%rsi,8), %r10         # r10 = B + 8*n*(i+1) (pointer to row k)

.Lk_loop:
    vbroadcastsd (%rax), %ymm2     # ymm2 = A[k][i]

    # vector part: j = 0 .. (n&-4)-1, step 4
    xor %ebx, %ebx
.Lvec:
    cmp %r12, %rbx
    jae .Lvec_done
    vmovupd (%r8,%rbx,8), %ymm3    # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4   # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4     # A[k][i] * B[k][j..j+3]
    vaddpd %ymm4, %ymm3, %ymm3     # += B[i][j..j+3]
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    jmp .Lvec
.Lvec_done:

    # scalar tail: j = n&-4 .. n-1
    mov %r12, %rbx
.Lscal:
    cmp %rsi, %rbx
    jae .Lscal_done
    vmovsd (%r8,%rbx,8), %xmm3     # B[i][j]
    vmovsd (%r10,%rbx,8), %xmm4    # B[k][j]
    vmulsd %xmm2, %xmm4, %xmm4     # A[k][i] * B[k][j]
    vaddsd %xmm4, %xmm3, %xmm3     # += B[i][j]
    vmovsd %xmm3, (%r8,%rbx,8)
    inc %rbx
    jmp .Lscal
.Lscal_done:

    lea (%rax,%rdi,8), %rax        # advance to A[k+1][i]
    lea (%r10,%rsi,8), %r10        # advance to B row k+1
    dec %r11
    jnz .Lk_loop

.Lscale_row:
    # row i *= alpha, vector part
    xor %ebx, %ebx
.Lsvec:
    cmp %r12, %rbx
    jae .Lsvec_done
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    jmp .Lsvec
.Lsvec_done:

    # row i *= alpha, scalar tail
    mov %r12, %rbx
.Lsscal:
    cmp %rsi, %rbx
    jae .Lsscal_done
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc %rbx
    jmp .Lsscal
.Lsscal_done:

    lea (%r8,%rsi,8), %r8          # advance to B row i+1
    inc %r9
    cmp %rdi, %r9
    jb .Li_loop

    pop %r12
    pop %rbx
    vzeroupper
    ret

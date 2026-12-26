# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i in increasing order and each column j:
#   B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
# A is unit lower triangular (row-major, m x m); only entries with k > i are read.
# Rows are updated in place in increasing i order: rows k > i still hold their
# original values when row i is processed, so the in-place update is correct.
#
# GNU assembler, AT&T syntax, System V AMD64. Uses AVX/AVX2 (no AVX-512).

    .text
    .globl trmm
    .p2align 4

# Register map (System V): m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx
#
#   rdi  : m                              (kept)
#   rsi  : n                              (kept)
#   r8   : pointer to B row i
#   r9   : row index i
#   r10  : pointer to B row k
#   r11  : row index k
#   rax  : pointer to A[k][i]
#   r13  : A base pointer                 (callee-saved)
#   r15  : 8*n, byte stride of B rows     (callee-saved)
#   r12  : n & -4, vector column limit    (callee-saved)
#   rbx  : column index j                 (callee-saved)
#   ymm0/xmm0 : alpha broadcast (low lane still alpha, usable as scalar)
#   ymm2 : broadcast of A[k][i]
#   ymm3, ymm4 : temporaries

trmm:
    push %rbx
    push %r12
    push %r13
    push %r15

    vbroadcastsd %xmm0, %ymm0           # alpha into every lane
    mov %rdx, %r13                      # A base
    mov %rcx, %r8                       # B, row 0
    imul $8, %rsi, %r15                 # 8*n : B row stride in bytes
    mov %rsi, %r12
    and $-4, %r12                       # n & -4 : vector part limit
    xor %r9d, %r9d                      # i = 0

.Lrow_loop:
    cmp %rdi, %r9                       # i < m ?
    jae .Ldone

    # rax = &A[(i+1)][i] = A + 8*(i*m + m + i)
    mov %r9, %rax
    imul %rdi, %rax                     # i*m
    add %rdi, %rax                      # + m
    add %r9, %rax                       # + i
    lea (%r13,%rax,8), %rax

    lea (%r8,%r15), %r10                # B row i+1
    lea 1(%r9), %r11                    # k = i + 1

    .p2align 4
.Lk_loop:
    cmp %rdi, %r11                      # k < m ?
    jae .Lk_end

    vbroadcastsd (%rax), %ymm2          # A[k][i]

    # ---- vector columns: B[i][j] += A[k][i] * B[k][j], j < r12 ----
    xor %ebx, %ebx                      # j = 0
    cmp %r12, %rbx
    jae .Lscalar1
    .p2align 4
.Lvec1:
    vmovupd (%r10,%rbx,8), %ymm4        # B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4          # A[k][i] * B[k][j..]
    vmovupd (%r8,%rbx,8), %ymm3         # B[i][j..j+3]
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    cmp %r12, %rbx
    jb .Lvec1

    # ---- scalar tail: j in [r12, n) ----
.Lscalar1:
    cmp %rsi, %rbx
    jae .Lk_next
    .p2align 4
.Lsc_loop1:
    vmovsd (%r10,%rbx,8), %xmm3         # B[k][j]
    vmulsd %xmm2, %xmm3, %xmm3          # * A[k][i]
    vaddsd (%r8,%rbx,8), %xmm3, %xmm3   # + B[i][j]
    vmovsd %xmm3, (%r8,%rbx,8)          # -> B[i][j]
    inc %rbx
    cmp %rsi, %rbx
    jb .Lsc_loop1

.Lk_next:
    lea (%rax,%rdi,8), %rax             # &A[k][i] += 8*m
    add %r15, %r10                      # next B row
    inc %r11
    jmp .Lk_loop

.Lk_end:
    # ---- scale row i by alpha: vector part ----
    xor %ebx, %ebx                      # j = 0
    cmp %r12, %rbx
    jae .Lscalar2
    .p2align 4
.Lvec2:
    vmulpd (%r8,%rbx,8), %ymm0, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    cmp %r12, %rbx
    jb .Lvec2

    # ---- scale row i by alpha: scalar tail ----
.Lscalar2:
    cmp %rsi, %rbx
    jae .Lrow_next
    .p2align 4
.Lsc_loop2:
    vmulsd (%r8,%rbx,8), %xmm0, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc %rbx
    cmp %rsi, %rbx
    jb .Lsc_loop2

.Lrow_next:
    add %r15, %r8                       # B row i pointer += 8*n
    inc %r9
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r13
    pop %r12
    pop %rbx
    vzeroupper
    ret

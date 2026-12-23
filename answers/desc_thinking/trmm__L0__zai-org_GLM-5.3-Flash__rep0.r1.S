# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
# for a unit lower triangular A (m x m) and row-major B (m x n).
# Rows are processed in increasing i, so rows k > i still hold their
# original values when row i is updated (matches the reference loop order).
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for vector work and scalar SSE for the tail.
#
# Register usage:
#   rdi = m, rsi = n, rdx = A, rcx = B        (arguments, kept intact)
#   xmm0/ymm0 = alpha (broadcast)
#   r12 = i (row loop counter)
#   r10 = pointer to B row i
#   rbp = pointer to A column i, starting at element (i+1, i)
#   r8  = pointer to B row (i+1) (base, without chunk offset)
#   r13 = chunk element index jv
#   r14 = k loop counter (recomputed for every chunk)
#   r15 = n*8  (B row stride in bytes)
#   r11 = m*8  (A row stride in bytes)
#   rbx = current B row k pointer, r9 = current A column pointer
#   rax = scratch

.text
.globl trmm
.type trmm, @function
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha x4 (low xmm0 still alpha)
    mov    %rsi, %r15
    shl    $3, %r15                  # r15 = n*8
    mov    %rdi, %r11
    shl    $3, %r11                  # r11 = m*8
    xor    %r12, %r12                # i = 0

.Louter:
    # r10 = B + i*n*8  (row i of B)
    mov    %r12, %r10
    imul   %r15, %r10
    add    %rcx, %r10

    # rbp = A + ((i+1)*m + i)*8  (element (i+1, i) of A)
    lea    1(%r12), %rbp
    imul   %rdi, %rbp
    add    %r12, %rbp
    shl    $3, %rbp
    add    %rdx, %rbp

    # r8 = B + (i+1)*n*8  (row i+1 of B)
    lea    1(%r12), %rax
    imul   %r15, %rax
    lea    (%rcx,%rax), %r8

    xor    %r13, %r13                # jv = 0 (element index of chunk start)

.Lvchunk:
    mov    %rsi, %rax
    sub    %r13, %rax
    cmp    $4, %rax
    jl     .Lvtail                   # fewer than 4 columns left -> scalar tail

    # acc = B_i[jv..jv+3] (unmodified; scaled by alpha only at the end)
    vmovupd (%r10,%r13,8), %ymm1

    lea    (%r8,%r13,8), %rbx        # B row i+1, chunk offset
    mov    %rbp, %r9                 # A column pointer, element (i+1, i)

    # r14 = number of k iterations = m - i - 1 (must be redone for each chunk)
    mov    %rdi, %r14
    sub    %r12, %r14
    dec    %r14
    test   %r14, %r14
    jz     .Lvstore
.Lkloop:
    movsd  (%r9), %xmm2              # A[k][i]
    vbroadcastsd %xmm2, %ymm2
    vmulpd (%rbx), %ymm2, %ymm3      # A[k][i] * B[k][jv..jv+3]
    vaddpd %ymm3, %ymm1, %ymm1
    add    %r11, %r9                 # next A row
    add    %r15, %rbx                # next B row
    dec    %r14
    jnz    .Lkloop
.Lvstore:
    vmulpd %ymm0, %ymm1, %ymm1       # scale the full sum by alpha
    vmovupd %ymm1, (%r10,%r13,8)
    add    $4, %r13
    jmp    .Lvchunk

.Lvtail:
    cmp    %rsi, %r13
    jge    .Lnext_i

    # scalar handling of column j = r13 for row i
    movsd  (%r10,%r13,8), %xmm1      # B_i[j]
    mov    %rbp, %r9
    lea    (%r8,%r13,8), %rbx
    mov    %rdi, %r14
    sub    %r12, %r14
    dec    %r14
    test   %r14, %r14
    jz     .Ltscale
.Ltkloop:
    movsd  (%r9), %xmm2              # A[k][i]
    movsd  (%rbx), %xmm3             # B[k][j]
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    add    %r11, %r9
    add    %r15, %rbx
    dec    %r14
    jnz    .Ltkloop
.Ltscale:
    mulsd  %xmm0, %xmm1              # multiply by alpha
    movsd  %xmm1, (%r10,%r13,8)
    inc    %r13
    jmp    .Lvtail

.Lnext_i:
    inc    %r12
    cmp    %rdi, %r12
    jl     .Louter

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size trmm, .-trmm

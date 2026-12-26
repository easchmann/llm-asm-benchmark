# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i of B (increasing order), for each column j:
#   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# Since writes only ever touch row i (and i increases), every read of
# B[k][j] with k > i observes the original (not yet overwritten) value,
# so the loop order below reproduces the specified semantics exactly.
#
# Columns are processed in blocks of 4 doubles using AVX (ymm), with a
# scalar AVX fallback for the (n mod 4) trailing columns.
# alpha is broadcast to all four lanes of ymm15 so the vector multiply
# scales every lane correctly.
#
# GNU assembler, AT&T syntax, x86-64 System V.

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14

    vbroadcastsd %xmm0, %ymm15     # ymm15 = alpha in all four lanes

    mov    %rdi, %r13
    shl    $3, %r13                # r13 = 8*m : byte stride between rows of A

    xor    %ebx, %ebx              # rbx = jb : first column of current block

.Lcol_block:
    mov    %rsi, %rax
    sub    %rbx, %rax              # rax = n - jb
    cmp    $4, %rax
    jb     .Lscalar_tail           # fewer than 4 columns left -> scalar path

    lea    (%rcx,%rbx,8), %r14     # r14 = B + jb  (byte offset 8*jb)
    xor    %r12d, %r12d            # r12 = i = 0

.Lv_row:
    # r8 = &B[i][jb]
    mov    %r12, %rax
    imul   %rsi, %rax              # rax = i*n
    lea    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm0           # accumulator = B[i][jb..jb+3] (original value)

    lea    (%r8,%rsi,8), %r9       # r9 = &B[i+1][jb] (walks down rows of B)

    # r10 = &A[k][i] with k = i+1 : element index (i+1)*m + i
    mov    %r12, %rax
    imul   %rdi, %rax              # i*m
    add    %rdi, %rax              # (i+1)*m
    add    %r12, %rax              # (i+1)*m + i
    lea    (%rdx,%rax,8), %r10

    # inner loop trip count = m - i - 1
    mov    %rdi, %rax
    sub    %r12, %rax
    dec    %rax
    je     .Lv_store

.Lv_k:
    vbroadcastsd (%r10), %ymm1     # A[k][i] in all lanes (AVX2)
    vmulpd  (%r9), %ymm1, %ymm2    # A[k][i] * B[k][jb..jb+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    lea     (%r9,%rsi,8), %r9      # r9 += 8*n (next row of B)
    add     %r13, %r10             # r10 += 8*m (next element of column i of A)
    dec     %rax
    jnz     .Lv_k

.Lv_store:
    vmulpd  %ymm15, %ymm0, %ymm0   # multiply by alpha
    vmovupd %ymm0, (%r8)           # store B[i][jb..jb+3]
    inc     %r12
    cmp     %rdi, %r12
    jb      .Lv_row                # i < m

    add     $4, %rbx
    jmp     .Lcol_block

# ---------------- scalar tail: columns jb .. n-1 (at most 3) --------------
.Lscalar_tail:
    cmp    %rsi, %rbx
    jae    .Ldone

    lea    (%rcx,%rbx,8), %r14     # r14 = B + jb
    xor    %r12d, %r12d            # i = 0

.Ls_row:
    mov    %r12, %rax
    imul   %rsi, %rax
    lea    (%r14,%rax,8), %r8      # r8 = &B[i][jb]
    vmovsd (%r8), %xmm0            # accumulator = B[i][jb]

    lea    (%r8,%rsi,8), %r9       # r9 = &B[i+1][jb]

    mov    %r12, %rax
    imul   %rdi, %rax
    add    %rdi, %rax
    add    %r12, %rax
    lea    (%rdx,%rax,8), %r10     # r10 = &A[k][i] with k = i+1

    mov    %rdi, %rax
    sub    %r12, %rax
    dec    %rax                    # count = m - i - 1
    je     .Ls_store

.Ls_k:
    vmovsd (%r9), %xmm1            # B[k][jb]
    vmulsd (%r10), %xmm1, %xmm2    # * A[k][i]
    vaddsd %xmm2, %xmm0, %xmm0
    lea    (%r9,%rsi,8), %r9       # next B row
    add    %r13, %r10              # next A column element
    dec    %rax
    jnz    .Ls_k

.Ls_store:
    vmulsd %xmm15, %xmm0, %xmm0    # multiply by alpha
    vmovsd %xmm0, (%r8)
    inc    %r12
    cmp    %rdi, %r12
    jb     .Ls_row                 # i < m

    inc    %rbx
    jmp    .Lscalar_tail

.Ldone:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits

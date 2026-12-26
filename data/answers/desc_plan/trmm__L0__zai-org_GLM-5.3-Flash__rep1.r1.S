# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Unit lower triangular: B <- alpha * (I + strict_lower(A)^T) * B, in place.
# Computes:  for i ascending:  B[i][j] <- B[i][j] + sum_{k>i} A[k][i]*B[k][j]
# (using original B values of rows k > i, which are untouched until their own
# row is processed), then one extra contiguous pass scaling all of B by alpha.
#
# AT&T syntax, System V AMD64, AVX (256-bit), no FMA3, no AVX-512, no calls.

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
    sub  $16, %rsp                  # alpha spill slot (no alignment requirement)

    # alpha broadcast into ymm2 across the whole routine
    vmovsd     %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm2

    mov  %rdi, %r12                 # r12 = m
    mov  %rsi, %rbx                 # rbx = n
    mov  %rdx, %r13                 # r13 = A
    mov  %rcx, %r14                 # r14 = B
    mov  %rbx, %r15
    shl  $3, %r15                   # r15 = 8*n   (B row stride in bytes)
    mov  %r12, %r10
    shl  $3, %r10                   # r10 = 8*m   (A column stride in bytes)

    xor  %eax, %eax                 # rax = 8*i*(m+1) = byte offset of A[i][i]
    mov  %r14, %rbp                 # rbp = B row i base pointer
    mov  %r12, %r8                  # r8  = outer counter (rows left incl. current)

.Lmrow:
    mov  %r8, %rdx
    dec  %rdx                       # rdx = cnt = m - i - 1
    jz   .Ladv                      # last row: no k-sum needed

    # ---- vectorized chunks of 4 doubles over j ----
    mov  %rbx, %r11
    shr  $2, %r11                   # full chunks = n >> 2
    jz   .Ltail0
    xor  %edi, %edi                 # rdi = byte offset of chunk within B row
.Lchunk:
    vmovupd   (%rbp,%rdi), %ymm0    # accumulator = B[i][j..j+3]
    lea  (%rbp,%r15), %r9           # r9 = B row i+1
    lea  (%r13,%rax), %rsi          # rsi = &A[i][i] (diagonal element)
    add  %r10, %rsi                 # rsi = &A[i+1][i] (first element of column i below diag)
    mov  %rdx, %rcx
.Lk:
    vbroadcastsd (%rsi), %ymm1      # broadcast A[k][i]
    vmulpd    (%r9,%rdi), %ymm1, %ymm3
    vaddpd    %ymm3, %ymm0, %ymm0
    add  %r10, %rsi                 # next A element down the column (stride 8m)
    add  %r15, %r9                  # next B row (stride 8n)
    dec  %rcx
    jnz  .Lk
    vmovupd   %ymm0, (%rbp,%rdi)
    add  $32, %rdi
    dec  %r11
    jnz  .Lchunk

    # ---- scalar tail: n & 3 columns ----
.Ltail0:
    mov  %rbx, %r11
    and  $3, %r11
    jz   .Ladv
    mov  %rbx, %rdi
    and  $-4, %rdi
    shl  $3, %rdi                   # rdi = (n & ~3)*8 = byte offset of first tail element
.Lt:
    vmovsd    (%rbp,%rdi), %xmm0    # accumulator = B[i][j]
    lea  (%rbp,%r15), %r9           # r9 = B row i+1
    lea  (%r13,%rax), %rsi          # rsi = &A[i][i]
    add  %r10, %rsi                 # rsi = &A[i+1][i]
    mov  %rdx, %rcx
.Ltk:
    vmovsd    (%rsi), %xmm1         # A[k][i]
    vmulsd    (%r9,%rdi), %xmm1, %xmm3
    vaddsd    %xmm3, %xmm0, %xmm0
    add  %r10, %rsi
    add  %r15, %r9
    dec  %rcx
    jnz  .Ltk
    vmovsd    %xmm0, (%rbp,%rdi)
    add  $8, %rdi
    dec  %r11
    jnz  .Lt

.Ladv:
    add  %r15, %rbp                 # next B row
    lea  8(%rax,%r10), %rax         # rax += 8*(m+1): next diagonal element A[i+1][i+1]
    dec  %r8
    jnz  .Lmrow

    # ---- phase 2: scale every element of B by alpha (contiguous m*n block) ----
    mov  %r12, %rcx
    imul %rbx, %rcx                 # rcx = m*n
    mov  %r14, %r8                  # r8 = running pointer into B
    mov  %rcx, %rdx
    shr  $2, %rdx                   # full YMM chunks
    jz   .Lp2t0
.Lp2c:
    vmulpd    (%r8), %ymm2, %ymm3
    vmovupd   %ymm3, (%r8)
    add  $32, %r8
    dec  %rdx
    jnz  .Lp2c
.Lp2t0:
    mov  %rcx, %r11
    and  $3, %r11
    jz   .Ldone
.Lp2t:
    vmulsd    (%r8), %xmm2, %xmm3
    vmovsd    %xmm3, (%r8)
    add  $8, %r8
    dec  %r11
    jnz  .Lp2t

.Ldone:
    vzeroupper
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size trmm, .-trmm

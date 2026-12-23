# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B, with A unit lower triangular (m x m), B m x n,
# both row-major, B overwritten in place.
# GNU assembler, AT&T syntax, System V x86-64 Linux.

    .text
    .globl trmm
    .type trmm, @function
trmm:
    push %rbx
    push %r12

    # ymm0 = alpha broadcast; xmm0 keeps plain alpha for the scalar tail
    vbroadcastsd %xmm0, %ymm0

    mov  %rsi, %r12
    and  $-4, %r12                 # r12 = n & ~3 (limit of the vector part)

    mov  %rcx, %r8                 # r8 = pointer to row i of B (row 0 first)
    xor  %r9d, %r9d                # r9 = i

    .p2align 4
outer:
    # rax = &A[i+1][i] = A + 8*((i+1)*m + i) = A + 8*(i*(m+1) + m)
    mov  %r9, %rax
    lea  1(%rdi), %r10
    imul %r10, %rax                # i*(m+1)
    add  %rdi, %rax                # i*(m+1) + m
    lea  (%rdx,%rax,8), %rax

    # r10 = pointer to row k of B, starting with k = i+1
    lea  (%r8,%rsi,8), %r10
    lea  1(%r9), %r11              # r11 = k

    .p2align 4
kloop:
    cmp  %rdi, %r11
    jge  kdone                     # k >= m -> column i finished

    vbroadcastsd (%rax), %ymm2     # ymm2 = A[k][i]

    xor  %ebx, %ebx                # j = 0

    .p2align 4
vloop:
    cmp  %r12, %rbx
    jge  vtail
    vmovupd (%r10,%rbx,8), %ymm3   # B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3     # A[k][i] * B[k][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm4    # B[i][j..j+3] (current accumulator)
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    add  $4, %rbx
    jmp  vloop

    .p2align 4
vtail:
    cmp  %rsi, %rbx
    jge  knext
sloop:
    vmovsd (%r10,%rbx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%r8,%rbx,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc  %rbx
    cmp  %rsi, %rbx
    jl   sloop

knext:
    lea  (%r10,%rsi,8), %r10       # next row k of B
    lea  (%rax,%rdi,8), %rax       # &A[k+1][i]
    inc  %r11
    jmp  kloop

kdone:
    # row i is now alpha-dependent: scale it by alpha
    xor  %ebx, %ebx

    .p2align 4
svloop:
    cmp  %r12, %rbx
    jge  svtail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add  $4, %rbx
    jmp  svloop

    .p2align 4
svtail:
    cmp  %rsi, %rbx
    jge  inext
ssloop:
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc  %rbx
    cmp  %rsi, %rbx
    jl   ssloop

inext:
    lea  (%r8,%rsi,8), %r8         # next row i of B
    inc  %r9
    cmp  %rdi, %r9
    jl   outer

    pop  %r12
    pop  %rbx
    vzeroupper
    ret

    .text
    .globl  syrk
    .type   syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m & ~3 (vector part length)

    movq    %rdx, %r9               # r9 = current row of C (starts at C)
    xorq    %rdx, %rdx              # rdx = i = 0
    movq    %rcx, %r8               # r8 = row i of A

.Lrow:
    cmpq    %rdi, %rdx
    jge     .Ldone                  # while i < n

    movq    %rcx, %r10              # r10 = row j of A (starts at A)
    xorq    %r11, %r11              # r11 = j = 0

.Lcol:                              # while j <= i (lower triangle incl. diagonal)
    # d = sum_k A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xorq    %rax, %rax              # k = 0
.Lvec:
    cmpq    %rbx, %rax
    jge     .Lvecend
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec
.Lvecend:
    # horizontal sum of ymm2 into scalar xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Ltail:                             # scalar remainder k < m
    cmpq    %rsi, %rax
    jge     .Ltailend
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Ltail
.Ltailend:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3   # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2          # alpha * d
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # A row j += m
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcol                   # j <= i

    leaq    (%r9,%rdi,8), %r9       # C row += n
    leaq    (%r8,%rsi,8), %r8       # A row i += m
    incq    %rdx
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits

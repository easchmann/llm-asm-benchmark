# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C is n x n, A is n x m, both row-major.
# Only the lower triangle of C (j <= i) is updated:
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
#
# GNU assembler, AT&T syntax, System V x86-64, AVX (no AVX-512).

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbp
    push    %rbx

    mov     %rsi, %rbx              # rbx = m & ~3  (length of vector part)
    and     $-4, %rbx
    mov     %rcx, %rbp              # rbp = A (base, used to reset row-j pointer)
    mov     %rdx, %r9               # r9 = pointer to C[i][j] (starts at C)
    mov     %rcx, %r8               # r8 = row i of A
    mov     %rcx, %r10              # r10 = row j of A
    xor     %edx, %edx              # rdx = i

.Louter:
    cmp     %rdx, %rdi              # while (i < n)
    jle     .Ldone

    lea     1(%rdx), %rcx           # inner loop runs i+1 times (j = 0 .. i)

.Linner:
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator = 0
    xor     %eax, %eax              # k = 0

    cmp     %rbx, %rax              # if m < 4, skip vector part
    jae     .LnoVec

.Lvecloop:
    vmovupd (%r8,%rax,8), %ymm3     # A[i][k..k+3]  (unaligned load)
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3   # * A[j][k..k+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %eax
    cmp     %rax, %rbx              # while (k < m & ~3)
    ja      .Lvecloop

    # horizontal reduction of ymm2 into xmm3
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [p2, p3]
    vaddpd  %xmm2, %xmm3, %xmm3     # xmm3 = [p0+p2, p1+p3]
    vhaddpd %xmm3, %xmm3, %xmm3     # xmm3 = [p0+p1+p2+p3, ...]
    # (a single vhaddpd is sufficient: with identical operands it
    #  computes dest[63:0] = dest[127:64] + dest[63:0], the total sum;
    #  doing it twice would double the result)
    jmp     .Lscalar

.LnoVec:
    vxorpd  %xmm3, %xmm3, %xmm3     # no vector part: dot product starts at 0

.Lscalar:
    # scalar tail: k from rax (= m & ~3, or 0) up to m
    cmp     %rsi, %rax
    jae     .Lsdone
.Lsloop:
    vmovsd  (%r8,%rax,8), %xmm4     # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4   # * A[j][k]
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %rax
    cmp     %rax, %rsi              # while (k < m)
    ja      .Lsloop

.Lsdone:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmovsd  (%r9), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # * beta
    vmulsd  %xmm0, %xmm3, %xmm5     # alpha * d
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)

    add     $8, %r9                 # next j entry in C row
    lea     (%r10,%rsi,8), %r10     # row j of A advances by 8*m
    dec     %rcx
    jne     .Linner

    # End of row i: the write pointer r9 is now at element index
    # i*n + (i+1); the next row of C starts at index (i+1)*n.
    # Required advance: (i+1)*n - (i*n + (i+1)) = n - i - 1 elements.
    mov     %rdi, %rax
    sub     %rdx, %rax              # n - i
    dec     %rax                    # n - i - 1
    lea     (%r9,%rax,8), %r9       # r9 = start of row i+1 of C

    lea     (%r8,%rsi,8), %r8       # row i of A advances by 8*m
    mov     %rbp, %r10              # reset row-j pointer to A
    inc     %rdx                    # i++
    jmp     .Louter

.Ldone:
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret
    .size   syrk, .-syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for 0 <= j <= i < n:
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# (alpha * A * A^T added to beta * C, lower triangle incl. diagonal only).
# Entries above the diagonal of C are left untouched.
#
# Memory layout (row-major): C[i][j] = C[i*n + j], A[i][k] = A[i*m + k].
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (128/256-bit),
# no AVX-512, no external calls. n and m are runtime arguments (>= 1).

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # keep alpha / beta in scratch scalar registers
    movsd   %xmm0, %xmm15           # xmm15 = alpha
    movsd   %xmm1, %xmm14           # xmm14 = beta

    # register map:
    #   %rdi = n    %rsi = m    %rdx = C    %rcx = A
    #   %r8  = i                %r11 = j
    #   %r9  = &A[i][0]         %r10 = &C[i][0] (bytes)
    #   %r12 = &A[j][0]
    #   %rbx = k    %rax = limits / scratch
    xor     %r8d, %r8d              # i = 0
.Liloop:
    cmp     %rdi, %r8
    jae     .Ldone                  # i >= n -> finished

    # r9 = &A[i][0] = A + i*m
    mov     %r8, %r9
    imul    %rsi, %r9
    add     %rcx, %r9
    # r10 = &C[i][0] = C + i*n   (in bytes)
    mov     %r8, %r10
    imul    %rdi, %r10
    lea     (%rdx,%r10,8), %r10

    xor     %r11d, %r11d            # j = 0

    # ---- loop over columns j = 0..i of row i of C ----
.Ljloop:
    cmp     %r8, %r11
    ja      .Lnexti                 # j > i -> row done (never touch upper tri.)

    # r12 = &A[j][0] = A + j*m
    mov     %r11, %r12
    imul    %rsi, %r12
    add     %rcx, %r12

    # ---- dot product: sum_k A[i][k]*A[j][k], 4 doubles at a time ----
    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
    mov     %rsi, %rax
    and     $-4, %rax               # klim = m & ~3
    xor     %ebx, %ebx              # k = 0
.Lkvec:
    cmp     %rax, %rbx
    jae     .Lkhsum
    vmovupd (%r9,%rbx,8), %ymm1     # A[i][k..k+3]
    vmovupd (%r12,%rbx,8), %ymm2    # A[j][k..k+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rbx
    jmp     .Lkvec

.Lkhsum:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [p2, p3]
    vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [p0+p2, p1+p3]
    vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = [p1+p3, p1+p3]
    vaddsd  %xmm2, %xmm1, %xmm0     # xmm0 = p0+p1+p2+p3

    # ---- scalar k-tail (m mod 4 elements) ----
    cmp     %rsi, %rbx
    jae     .Lstore
.Lktail:
    vmovsd  (%r9,%rbx,8), %xmm1     # A[i][k]
    vmovsd  (%r12,%rbx,8), %xmm2    # A[j][k]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rbx
    cmp     %rsi, %rbx
    jb      .Lktail

.Lstore:
    # C[i][j] = beta*C[i][j] + alpha*dot
    lea     (%r10,%r11,8), %rax     # &C[i][j]
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1    # * beta
    vmulsd  %xmm15, %xmm0, %xmm2    # alpha * dot
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    inc     %r11
    jmp     .Ljloop

.Lnexti:
    inc     %r8
    jmp     .Liloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   syrk, .-syrk

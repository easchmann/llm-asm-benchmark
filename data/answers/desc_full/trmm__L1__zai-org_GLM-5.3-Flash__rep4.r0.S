# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for each row i of B (increasing i) and each column j:
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
#
# A is m x m unit lower triangular (row-major, unit diagonal implied),
# B is m x n row-major, overwritten in place.
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX (256-bit FP). No AVX-512. No external calls. Leaf function.

    .text
    .globl  trmm
    .type   trmm, @function
    .p2align 4
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov     %rdx, %rbx              # rbx = A
    mov     %rcx, %rbp              # rbp = B
    mov     %rdi, %r12              # r12 = m
    mov     %rsi, %r13              # r13 = n
    movq    %xmm0, -8(%rsp)         # stash alpha in red zone (leaf function)
    xor     %r14d, %r14d            # r14 = i = 0

.Lrow_loop:
    # --- per-row setup ---------------------------------------------------
    # r11 = &B[i*n]                       (row i of B)
    mov     %r14, %rax
    imul    %r13, %rax
    lea     (%rbp,%rax,8), %r11

    # rsi = &A[(i+1)*m + i]               (A[k][i], k = i+1 .. m-1, stride m)
    lea     1(%r14), %rax
    imul    %r12, %rax
    add     %r14, %rax
    lea     (%rbx,%rax,8), %rsi

    # rdi = &B[(i+1)*n]                   (rows k > i of B)
    lea     1(%r14), %rax
    imul    %r13, %rax
    lea     (%rbp,%rax,8), %rdi

    # rdx = 8*m   (A row stride in bytes), rax = 8*n (B row stride in bytes)
    mov     %r12, %rdx
    shl     $3, %rdx
    mov     %r13, %rax
    shl     $3, %rax

    # rcx = n & ~3 : limit of the 4-wide column-block loop
    mov     %r13, %rcx
    and     $-4, %rcx

    xor     %r15d, %r15d            # r15 = j0 (block start column)

    # --- main loop over blocks of 4 columns -------------------------------
.Lcols:
    cmp     %rcx, %r15
    jge     .Ltail                  # no full block left -> scalar tail

    mov     %rsi, %r8               # aptr = &A[(i+1)*m + i]
    lea     (%rdi,%r15,8), %r9      # bcol = &B[(i+1)*n + j0]
    mov     %r12, %r10
    sub     %r14, %r10
    dec     %r10                    # r10 = kk = m - i - 1
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1 = 0

.Lkloop:
    cmp     $2, %r10
    jl      .Lkrem
    # pair of rows k, k+1
    vbroadcastsd (%r8), %ymm2            # a0 = A[k][i]
    vbroadcastsd (%r8,%rdx,1), %ymm3     # a1 = A[k+1][i]
    vmulpd  (%r9), %ymm2, %ymm4          # B[k][j0..j0+3] * a0
    vmulpd  (%r9,%rax,1), %ymm3, %ymm5   # B[k+1][j0..j0+3] * a1
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    lea     (%r8,%rdx,2), %r8            # aptr += 2 rows of A
    lea     (%r9,%rax,2), %r9            # bcol += 2 rows of B
    sub     $2, %r10
    jmp     .Lkloop

.Lkrem:
    test    %r10, %r10
    jz      .Lcombine
    # single remaining row k
    vbroadcastsd (%r8), %ymm2
    vmulpd  (%r9), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

.Lcombine:
    vaddpd  %ymm1, %ymm0, %ymm0          # acc = acc0 + acc1
    vbroadcastsd -8(%rsp), %ymm2         # alpha in all lanes
    vmovupd (%r11,%r15,8), %ymm3         # B[i][j0..j0+3]
    vaddpd  %ymm0, %ymm3, %ymm3          # B row i + acc
    vmulpd  %ymm2, %ymm3, %ymm3          # * alpha
    vmovupd %ymm3, (%r11,%r15,8)         # store back
    add     $4, %r15
    cmp     %rcx, %r15
    jl      .Lcols

    # --- scalar tail for n % 4 remaining columns --------------------------
.Ltail:
    cmp     %r13, %rcx
    jge     .Lnextrow
    mov     %rsi, %r8               # aptr = &A[(i+1)*m + i]
    lea     (%rdi,%rcx,8), %r9      # bcol = &B[(i+1)*n + j]
    mov     %r12, %r10
    sub     %r14, %r10
    dec     %r10                    # kk = m - i - 1
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0

.Ltailk:
    test    %r10, %r10
    jz      .Ltailstore
    vmovsd  (%r8), %xmm1            # A[k][i]
    vmulsd  (%r9), %xmm1, %xmm1     # * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0     # s += ...
    add     %rdx, %r8               # next A row
    add     %rax, %r9               # next B row
    dec     %r10
    jnz     .Ltailk

.Ltailstore:
    vmovsd  -8(%rsp), %xmm1         # alpha (scalar)
    vmovsd  (%r11,%rcx,8), %xmm2    # B[i][j]
    vaddsd  %xmm0, %xmm2, %xmm2     # B[i][j] + s
    vmulsd  %xmm1, %xmm2, %xmm2     # * alpha
    vmovsd  %xmm2, (%r11,%rcx,8)
    inc     %rcx
    cmp     %r13, %rcx
    jl      .Ltail

.Lnextrow:
    inc     %r14                    # i++
    cmp     %r12, %r14
    jl      .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm

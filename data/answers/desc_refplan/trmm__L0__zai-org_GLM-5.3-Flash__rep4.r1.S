# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * (B + strict-lower-part-of-A * B), A unit lower
# triangular (only entries A[k][i] with k > i are read).  Rows are processed
# in increasing i, so rows k > i (needed as inputs) still hold original
# values when row i is updated in place.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %r12

    # ymm0 = alpha broadcast (low 64 bits of xmm0 still == alpha)
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & ~3  (number of doubles handled by the vector loop)
    mov     %rsi, %r12
    and     $-4, %r12

    # r8 = B + 8*n*i  (row i of B); starts at B for i = 0
    mov     %rcx, %r8

    # r9 = i = 0
    xor     %r9d, %r9d

.Lrow_loop:
    # is there any k > i ?
    lea     1(%r9), %r11            # r11 = k = i + 1
    cmp     %rdi, %r11
    jge     .Lscale                 # no k loop for i = m-1 (or m == 1)

    # rax = A + 8*(i*m + i): one row stride (8*m) "behind" the first entry
    # A[i+1][i] that the k-loop must read; each k iteration adds 8*m so that
    # iteration with k reads A[k*m + i].  ( Initializing to A + 8*i instead
    # would read A[t][i] for row i > 0 -- the bug in the previous version. )
    mov     %r9, %rax
    imul    %rdi, %rax              # i*m
    add     %r9, %rax               # i*m + i
    lea     (%rdx,%rax,8), %rax

    # r10 = B row i  (will advance by 8*n per k: B row k)
    mov     %r8, %r10

.Lk_loop:
    # advance to k = r11
    lea     (%rax,%rdi,8), %rax     # A[k][i]
    lea     (%r10,%rsi,8), %r10     # B row k
    vbroadcastsd (%rax), %ymm2     # ymm2 = A[k][i]

    # ---- vector part: j = 0 .. r12-1, step 4 ----
    xor     %ebx, %ebx
    jmp     .Lkv_check
.Lkv:
    vmovupd (%r8,%rbx,8), %ymm3    # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4   # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4    # A[k][i] * B[k][j..]
    vaddpd  %ymm4, %ymm3, %ymm3    # accumulate
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
.Lkv_check:
    cmp     %r12, %rbx
    jl      .Lkv

    # ---- scalar tail: j = r12 .. n-1 ----
    mov     %r12, %rbx
    cmp     %rsi, %rbx
    jge     .Lk_next
.Lks:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    cmp     %rsi, %rbx
    jl      .Lks

.Lk_next:
    inc     %r11                    # k++
    cmp     %rdi, %r11
    jl      .Lk_loop

.Lscale:
    # ---- scale row i by alpha: vector part ----
    xor     %ebx, %ebx
    jmp     .Lsc_check
.Lsc:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
.Lsc_check:
    cmp     %r12, %rbx
    jl      .Lsc

    # ---- scale row i by alpha: scalar tail ----
    mov     %r12, %rbx
    cmp     %rsi, %rbx
    jge     .Lrow_next
.Lss:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    cmp     %rsi, %rbx
    jl      .Lss

.Lrow_next:
    inc     %r9                     # i++
    lea     (%r8,%rsi,8), %r8       # advance B row pointer by 8*n
    cmp     %rdi, %r9
    jl      .Lrow_loop

    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   trmm, . - trmm

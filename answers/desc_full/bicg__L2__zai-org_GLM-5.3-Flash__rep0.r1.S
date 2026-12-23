# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   q[i] = sum_j A[i*m + j] * p[j]      (i = 0..n-1)   -> q = A p
#   s[j] = sum_i A[i*m + j] * r[i]      (j = 0..m-1)   -> s = A^T r
#
# Strategy: single pass over the rows of A. For each row i we
# accumulate the dot product with p into q[i] (fresh accumulators
# per row) and, at the same time, add A[i][j]*r[i] into s[j]
# (s is zeroed up front). Uses AVX/AVX2 (256-bit), unaligned
# loads/stores; no FMA needed.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15            # 6 pushes = 48 bytes; 7th arg (r) at 56(%rsp)

    mov     %rdi, %rbx      # rbx = m
    mov     %rsi, %r14      # r14 = n (row counter)
    mov     %rdx, %r12      # r12 = A (running pointer, advanced per element)
    mov     %rcx, %r13      # r13 = s base pointer
    mov     %r8,  %r10      # r10 = q write pointer
    mov     %r9,  %r15      # r15 = p base pointer
    mov     56(%rsp), %r11  # r11 = r pointer

    mov     %rbx, %rbp
    and     $3, %rbp        # rbp = tail count (m & 3), kept constant

    # ---------------- zero s ----------------
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rbx, %rax
    shr     $2, %rax        # number of full 4-double blocks in m
    mov     %r13, %rsi
    test    %rax, %rax
    jz      .Lztail
.Lzero4:
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rax
    jnz     .Lzero4
.Lztail:
    test    %rbp, %rbp
    jz      .Lzdone
    mov     %rbp, %rax
.Lzt:
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Lzt
.Lzdone:

    # ---------------- main loop over rows i ----------------
.Lrowloop:
    # q accumulators must be fresh for every row
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = per-row 4-wide q accumulator
    vxorpd  %xmm2, %xmm2, %xmm2     # xmm2 = per-row scalar q tail accumulator

    vbroadcastsd (%r11), %ymm4      # ymm4[all lanes] = r[i]

    mov     %rbx, %rdx
    shr     $2, %rdx                # vector block counter (recomputed per row)
    mov     %r15, %rdi              # rdi = running p pointer
    mov     %r13, %rsi              # rsi = running s pointer (from base)
    test    %rdx, %rdx
    jz      .Ltail

.Lvecloop:
    vmovupd (%r12), %ymm3           # A row block
    vmovupd (%rdi),  %ymm5          # p block
    vmulpd  %ymm3, %ymm5, %ymm5     # A * p
    vaddpd  %ymm5, %ymm1, %ymm1     # accumulate q
    vmulpd  %ymm3, %ymm4, %ymm3     # A * r[i]
    vaddpd  (%rsi), %ymm3, %ymm3    # += s[j..j+3]
    vmovupd %ymm3, (%rsi)           # store back to s
    add     $32, %r12
    add     $32, %rdi
    add     $32, %rsi
    dec     %rdx
    jnz     .Lvecloop

.Ltail:
    test    %rbp, %rbp
    jz      .Lreduce
    mov     %rbp, %rax              # fresh tail counter every row
.Lscaloop:
    vmovsd  (%r12), %xmm6           # a = A[i][j]
    vmulsd  (%rdi), %xmm6, %xmm7    # a * p[j]
    vaddsd  %xmm7, %xmm2, %xmm2     # accumulate q tail
    vmulsd  %xmm4, %xmm6, %xmm7     # a * r[i]
    vaddsd  (%rsi), %xmm7, %xmm7    # += s[j]
    vmovsd  %xmm7, (%rsi)           # store back to s
    add     $8, %r12
    add     $8, %rdi
    add     $8, %rsi
    dec     %rax
    jnz     .Lscaloop

.Lreduce:
    # horizontal sum of the 4 lanes of ymm1 + scalar tail -> q[i]
    vextractf128 $1, %ymm1, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0     # [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0     # lane0 = total
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)           # q[i]
    add     $8, %r10

    add     $8, %r11                # advance r
    dec     %r14
    jnz     .Lrowloop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg

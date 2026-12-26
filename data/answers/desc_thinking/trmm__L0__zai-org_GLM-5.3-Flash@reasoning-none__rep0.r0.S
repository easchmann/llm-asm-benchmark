# =============================================================================
# trmm.S - unit lower triangular matrix times general matrix, row-major
#
# Reference C:
#   for (long i = 0; i < m; i++)
#     for (long j = 0; j < n; j++) {
#       for (long k = i+1; k < m; k++)
#         B[i*n+j] += A[k*m+i] * B[k*n+j];
#       B[i*n+j] = alpha * B[i*n+j];
#     }
#
# Strategy: process rows i in ascending order.  When row i is finalized, the
# rows k > i have not been touched yet (they are only written at iteration
# i == k, which comes later), so every product reads the original B values
# exactly like the reference loop and everything can be done in place:
#     B_i = alpha * ( B_i + sum_{k>i} A[k][i] * B_k )
# The k-sum is accumulated in ymm registers over column chunks of 32 doubles
# (8 x 256-bit accumulator registers); the n%32 tail is handled with 4-double
# chunks and a scalar loop.  Per element the operation sequence (mul into
# temp, add into accumulator, finally multiply by alpha) matches the C loop.
#
# ABI (System V AMD64): rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Uses only SSE2/AVX/AVX2. No calls. Leaf function.
# =============================================================================

    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm15          # ymm15 = alpha in all lanes (%xmm15 = alpha)

    mov     %rsi, %r13
    shl     $3, %r13                    # r13 = 8*n   (B row stride, bytes)
    mov     %rsi, %rbx
    shr     $5, %rbx                    # rbx = n >> 5  (full 32-column chunks)
    mov     %rsi, %rbp
    and     $31, %rbp                   # rbp = n & 31  (remainder columns)

    mov     %rdi, %r12                  # r12 = m (row countdown)
    shl     $3, %rdi                    # rdi = 8*m   (A row stride, bytes)
    lea     (%rdx,%rdi), %r15           # r15 -> &A[1*m + 0]  (A[k][i] for i=0,k=1)
    mov     %rcx, %r14                  # r14 -> B row 0

    .p2align 4
.Li_loop:                               # ---------------- finalize row i ----------------
    xor     %r11, %r11                  # r11 = column byte offset inside the row
    mov     %rbx, %rsi                  # number of full 32-column chunks
    test    %rsi, %rsi
    jz      .Lrem

.Lch32:                                 # ---------- 32-column chunk ----------
    # accumulator registers = B[i][c .. c+31]
    vmovupd    (%r14,%r11), %ymm0
    vmovupd  32(%r14,%r11), %ymm1
    vmovupd  64(%r14,%r11), %ymm2
    vmovupd  96(%r14,%r11), %ymm3
    vmovupd 128(%r14,%r11), %ymm4
    vmovupd 160(%r14,%r11), %ymm5
    vmovupd 192(%r14,%r11), %ymm6
    vmovupd 224(%r14,%r11), %ymm7

    mov     %r15, %r8                   # r8 -> A[k][i],  k = i+1
    lea     (%r14,%r13), %r9            # r9 -> B[k][c],  k = i+1
    add     %r11, %r9
    mov     %r12, %rcx
    dec     %rcx                        # rcx = kcount = m - 1 - i
    jz      .Lst32
    .p2align 4
.Lk32:
    vbroadcastsd (%r8), %ymm14          # broadcast a = A[k][i]
    vmovupd    (%r9), %ymm8
    vmovupd  32(%r9), %ymm9
    vmovupd  64(%r9), %ymm10
    vmovupd  96(%r9), %ymm11
    vmulpd  %ymm14, %ymm8,  %ymm8       # a * B[k][c..c+3]
    vmulpd  %ymm14, %ymm9,  %ymm9
    vmulpd  %ymm14, %ymm10, %ymm10
    vmulpd  %ymm14, %ymm11, %ymm11
    vaddpd  %ymm8,  %ymm0,  %ymm0       # acc += a * B[k][...]
    vaddpd  %ymm9,  %ymm1,  %ymm1
    vaddpd  %ymm10, %ymm2,  %ymm2
    vaddpd  %ymm11, %ymm3,  %ymm3
    vmovupd 128(%r9), %ymm8
    vmovupd 160(%r9), %ymm9
    vmovupd 192(%r9), %ymm10
    vmovupd 224(%r9), %ymm11
    vmulpd  %ymm14, %ymm8,  %ymm8
    vmulpd  %ymm14, %ymm9,  %ymm9
    vmulpd  %ymm14, %ymm10, %ymm10
    vmulpd  %ymm14, %ymm11, %ymm11
    vaddpd  %ymm8,  %ymm4,  %ymm4
    vaddpd  %ymm9,  %ymm5,  %ymm5
    vaddpd  %ymm10, %ymm6,  %ymm6
    vaddpd  %ymm11, %ymm7,  %ymm7
    add     %rdi, %r8                   # next k: A row step
    add     %r13, %r9                   # next k: B row step
    dec     %rcx
    jnz     .Lk32
.Lst32:
    vmulpd  %ymm15, %ymm0, %ymm0        # scale finished sums by alpha
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vmovupd %ymm0,    (%r14,%r11)
    vmovupd %ymm1,  32(%r14,%r11)
    vmovupd %ymm2,  64(%r14,%r11)
    vmovupd %ymm3,  96(%r14,%r11)
    vmovupd %ymm4, 128(%r14,%r11)
    vmovupd %ymm5, 160(%r14,%r11)
    vmovupd %ymm6, 192(%r14,%r11)
    vmovupd %ymm7, 224(%r14,%r11)
    add     $256, %r11
    dec     %rsi
    jnz     .Lch32

.Lrem:                                  # ---------- remainder (n % 32 columns) ----------
    mov     %rbp, %rsi
    shr     $2, %rsi                    # number of 4-column chunks
    jz      .Ltail
    .p2align 4
.Lch4:
    vmovupd (%r14,%r11), %ymm0
    mov     %r15, %r8
    lea     (%r14,%r13), %r9
    add     %r11, %r9
    mov     %r12, %rcx
    dec     %rcx
    jz      .Lst4
    .p2align 4
.Lk4:
    vbroadcastsd (%r8), %ymm14
    vmovupd (%r9), %ymm8
    vmulpd  %ymm14, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
    add     %rdi, %r8
    add     %r13, %r9
    dec     %rcx
    jnz     .Lk4
.Lst4:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r11)
    add     $32, %r11
    dec     %rsi
    jnz     .Lch4

.Ltail:                                 # ---------- last 0..3 columns, scalar ----------
    mov     %rbp, %rdx
    and     $3, %rdx
    jz      .Lnext
    .p2align 4
.Lsc:
    vmovsd  (%r14,%r11), %xmm0
    mov     %r15, %r8
    lea     (%r14,%r13), %r9
    add     %r11, %r9
    mov     %r12, %rcx
    dec     %rcx
    jz      .Lsts
    .p2align 4
.Lks:
    vmovsd  (%r8), %xmm1                # a = A[k][i]
    vmulsd  (%r9), %xmm1, %xmm2         # a * B[k][j]
    vaddsd  %xmm2, %xmm0, %xmm0
    add     %rdi, %r8
    add     %r13, %r9
    dec     %rcx
    jnz     .Lks
.Lsts:
    vmulsd  %xmm15, %xmm0, %xmm0        # * alpha
    vmovsd  %xmm0, (%r14,%r11)
    add     $8, %r11
    dec     %rdx
    jnz     .Lsc

.Lnext:                                 # ---------- advance to next row ----------
    add     %r13, %r14                  # next B row
    add     %rdi, %r15                  # A pointer for next i (stride (m+1) elements)
    add     $8, %r15
    dec     %r12
    jnz     .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits

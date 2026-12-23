# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]
#   x2[i] += sum_j A[j*n + i] * y_2[j]
#
# Strategy:
#   Part 1 (x1): for each row i, vectorized dot product of row i with y_1,
#                reduce horizontally, add to x1[i].
#   Part 2 (x2): reformulated as a sequence of AXPYs over rows:
#                for each j: x2[k] += y_2[j] * A[j*n + k]
#                which gives sequential (row-major) access to A as well.
#
# Uses AVX (256-bit) with scalar (SSE2) remainder handling. No FMA, no AVX-512.
#
# System V AMD64 args:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register usage:
#   r10 = n
#   r11 = n * 8  (row stride in bytes)
#   rbx = end pointer of current output vector
#   rsi = current x1 pointer (part 1)
#   rcx = y_1 (kept intact, indexed by j)
#   r8  = current y_2 pointer (part 2)
#   r9  = current row pointer of A
#   r12 = inner loop index j (part 1)
#   r13 = running pointer into current row of A
#   r14 = saved base pointer of A
#   r15 = current x2 pointer (part 2)
#   rbp = outer counter for part 2
#   rax = scratch / remaining count
#   ymm0, xmm0       scratch
#   ymm1, xmm1, xmm4 vector accumulator + reduction (part 1)
#   ymm2, xmm2       broadcast y_2[j] (part 2)
#   ymm3, xmm3       scratch
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10              # r10 = n
    mov     %r10, %r11
    shl     $3, %r11                # r11 = n*8 = row stride in bytes
    mov     %r9, %r14               # r14 = base of A (part 1 walks r9; restore later)

# ------------------------------------------------------------------
# Part 1: x1[i] += dot(row i of A, y_1)
# ------------------------------------------------------------------
    lea     (%rsi,%r10,8), %rbx     # rbx = x1 + n  (end pointer)
.Lp1_row:
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator = 0
    mov     %r9, %r13               # r13 = pointer to current row of A
    xor     %r12d, %r12d            # r12 = j = 0
.Lp1_vec:
    mov     %r10, %rax
    sub     %r12, %rax              # remaining = n - j
    cmp     $4, %rax
    jl      .Lp1_tail
    vmovupd (%rcx,%r12,8), %ymm0    # y_1[j..j+3]
    vmulpd  (%r13), %ymm0, %ymm0    # * A[i*n + j .. j+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    add     $4, %r12
    add     $32, %r13
    jmp     .Lp1_vec
.Lp1_tail:
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator for tail
.Lp1_tloop:
    cmp     %r10, %r12
    jae     .Lp1_fin
    movsd   (%rcx,%r12,8), %xmm3    # y_1[j]
    mulsd   (%r13), %xmm3           # * A[i*n + j]
    addsd   %xmm3, %xmm0
    inc     %r12
    add     $8, %r13
    jmp     .Lp1_tloop
.Lp1_fin:
    vextractf128 $1, %ymm1, %xmm4   # high two partial sums
    vaddpd  %xmm1, %xmm4, %xmm4     # pairwise add
    vhaddpd %xmm4, %xmm4, %xmm4     # total dot product in low lane
    vaddsd  %xmm0, %xmm4, %xmm4     # add scalar tail
    vaddsd  (%rsi), %xmm4, %xmm4    # += x1[i]
    vmovsd  %xmm4, (%rsi)           # x1[i] = result
    add     $8, %rsi
    add     %r11, %r9               # advance to next row of A
    cmp     %rbx, %rsi
    jb      .Lp1_row

# ------------------------------------------------------------------
# Part 2: x2 += A^T * y_2, as rank-1 updates:
#   for j:  x2[k] += y_2[j] * A[j*n + k]
# ------------------------------------------------------------------
    mov     %r14, %r9               # reset A to its base (part 1 advanced r9 past it)
    mov     %r10, %rbp              # outer loop counter (rows j)
.Lp2_row:
    vbroadcastsd (%r8), %ymm2       # ymm2 = y_2[j] in all lanes
    mov     %rdx, %r15              # r15 = x2 base pointer
    mov     %r9, %r13               # r13 = pointer to current row of A
    mov     %r10, %rax              # inner loop: remaining k
.Lp2_vec:
    sub     $4, %rax
    jl      .Lp2_tail
    vmovupd (%r13), %ymm0           # A[j*n + k .. k+3]
    vmulpd  %ymm2, %ymm0, %ymm0     # * y_2[j]
    vaddpd  (%r15), %ymm0, %ymm0    # + x2[k..k+3]
    vmovupd %ymm0, (%r15)           # store back
    add     $32, %r13
    add     $32, %r15
    jmp     .Lp2_vec
.Lp2_tail:
    add     $4, %rax                # tail count = n - k  (0..3)
.Lp2_tloop:
    test    %rax, %rax
    jle     .Lp2_next
    movsd   (%r13), %xmm0           # A[j*n + k]
    mulsd   %xmm2, %xmm0            # * y_2[j]
    addsd   (%r15), %xmm0           # + x2[k]
    vmovsd  %xmm0, (%r15)
    add     $8, %r13
    add     $8, %r15
    dec     %rax
    jmp     .Lp2_tloop
.Lp2_next:
    add     %r11, %r9               # advance to next row of A
    add     $8, %r8                 # next y_2[j]
    dec     %rbp
    jnz     .Lp2_row

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mvt, .-mvt

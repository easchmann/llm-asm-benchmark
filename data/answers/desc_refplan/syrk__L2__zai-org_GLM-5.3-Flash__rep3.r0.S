# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C = alpha * A * A^T + beta * C for the lower triangle (j <= i) of C.
# C is n x n, A is n x m, both row-major. Entries above the diagonal stay unchanged.
#
# System V AMD64, GNU assembler, AT&T syntax. Uses AVX (256-bit), no AVX-512, no FMA.
#
# Register usage:
#   rdi = n (row loop bound, kept), rsi = m (kept), rdx = C -> 8*m (stride),
#   rcx = rows remaining (counts down from n), rax = k (dot-product index),
#   rbx = m & ~3 (4-wide vector part limit), [rsp] = saved A base pointer,
#   r8  = A row j pointer (restarts at A each row, advances 8*m per j),
#   r9  = C element pointer (walks only the lower-triangle entries),
#   r10 = A row i pointer (advances 8*m per row),
#   r11 = j iteration counter (counts down),
#   xmm0 = alpha, xmm1 = beta (untouched), ymm2 = accumulator, ymm3/ymm4 = temps.

    .text
    .globl  syrk
    .p2align 4
syrk:
    push    %rbx                      # callee-saved register
    sub     $24, %rsp                 # keep stack 16-byte aligned; slot for A base
    mov     %rcx, (%rsp)              # [rsp] = A base pointer

    mov     %rsi, %rbx                # rbx = m & ~3 (size of fully vectorized part)
    and     $-4, %rbx
    mov     %rcx, %r10                # r10 = A row i pointer
    mov     %rdx, %r9                 # r9  = C element pointer (starts at C[0][0])
    lea     (,%rsi,8), %rdx           # rdx = 8*m (A row stride in bytes)
    mov     %rdi, %rcx                # rcx = number of rows remaining (n down to 1)

.Lrow_loop:
    # Row index i = n - rcx.  Process j = 0 .. i  => rcx ... wait: n - rcx + 1 values.
    mov     (%rsp), %r8               # r8 = A row j pointer, restarts at A
    lea     1(%rdi), %r11             # r11 = n + 1 - rcx = number of j iterations
    sub     %rcx, %r11

.Lj_loop:
    # ---- d = dot(A[i][*], A[j][*]) ----
    vpxor   %ymm2, %ymm2, %ymm2      # clear the 4-lane accumulator
    xor     %eax, %eax
    test    %rbx, %rbx
    jz      .Lreduce
.Lk_vec:
    vmovupd (%r8,%rax,8), %ymm3      # A[j][k..k+3]
    vmovupd (%r10,%rax,8), %ymm4     # A[i][k..k+3]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lk_vec
.Lreduce:
    # Reduce the 4 partial sums in ymm2 to a scalar in xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2      # pair-wise: [a0+a2, a1+a3]
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2      # xmm2 = d
.Lk_tail:
    cmp     %rsi, %rax
    jae     .Lupdate
    vmovsd  (%r8,%rax,8), %xmm4      # A[j][k]
    vmulsd  (%r10,%rax,8), %xmm4, %xmm4   # A[j][k] * A[i][k]
    vaddsd  %xmm4, %xmm2, %xmm2
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lk_tail
.Lupdate:
    # ---- C[i][j] = beta * C[i][j] + alpha * d ----
    vmulsd  (%r9), %xmm1, %xmm3      # xmm3 = beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm4      # xmm4 = alpha * d
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)
    add     $8, %r9                  # next C element (j+1, same row)
    add     %rdx, %r8                # advance to A row j+1
    dec     %r11
    jnz     .Lj_loop

    # ---- end of row i ----
    add     %rdx, %r10               # advance to A row i+1
    lea     -8(,%rcx,8), %rax        # skip n - (i+1) upper-triangle doubles of C
    add     %rax, %r9                # r9 now points at C[i+1][0]
    dec     %rcx
    jnz     .Lrow_loop

    vzeroupper
    add     $24, %rsp
    pop     %rbx
    ret

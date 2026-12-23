# syrk -- rank-k update of the lower triangle of C with data from A.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# for (i = 0; i < n; i++) {
#     for (j = 0; j <= i; j++) C[i*n+j] *= beta;
#     for (k = 0; k < m; k++)
#         for (j = 0; j <= i; j++)
#             C[i * n + j] += alpha * A[i * m + k] * A[j * m + k];
# }
#
# Implementation notes (bit-exact with the reference loop):
#  - Per row i, fac[k] = alpha * A[i*m+k] is precomputed once into a stack
#    buffer with a scalar mulsd, exactly like the reference's per-k product.
#  - The j and k loops are exchanged: for each j, C[i][j] accumulates
#    fac[k]*A[j*m+k] over k ascending -- the exact same mul/add rounding
#    sequence as the reference for each element.
#  - Alpha and beta are saved on the stack and reloaded every row, because
#    the accumulator registers clobber xmm0/xmm1.
#  - The j dimension is vectorized 8-wide with AVX.  For a block of 8
#    elements j..j+7 and a fixed k, the vector holding A[j..j+7][k] (i.e.
#    ONE column of A across 8 rows, stride m) is gathered with
#    vmovsd/vmovhpd/vinsertf128, then multiplied by broadcast fac[k] and
#    added.  Every load stays inside the A array and inside the valid
#    rows, so no garbage is ever read.  Each accumulator lane performs
#    its adds for k = 0..m-1 strictly in order (no FMA, no tree
#    reduction), so results are identical to the scalar loop.
#  - Row lengths vary (j <= i); 8-wide blocks plus a scalar remainder
#    handle every length without touching the upper triangle of C.
#  - The only legal SIB scale factors are 1, 2, 4, 8.  Offsets of 3, 5,
#    6 and 7 row-strides are materialized in scratch pointer registers
#    (r14, rbx) with lea/add before the vmovhpd loads.

    .text
    .globl syrk
    .type  syrk, @function
    .p2align 4
syrk:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # ---- stack: fac buffer (m doubles, 16-aligned) + 16 bytes for alpha/beta ----
    mov    %rsi, %rax
    shl    $3, %rax
    add    $15, %rax
    and    $-16, %rax
    add    $16, %rax
    sub    %rax, %rsp
    mov    %rsp, %r15              # r15 = fac buffer base
    lea    (%r15,%rsi,8), %rbp     # rbp = fac buffer end
    vmovsd %xmm0, (%rbp)           # save alpha at (%rbp)
    vmovsd %xmm1, 8(%rbp)          # save beta at 8(%rbp)

    # persistent registers:
    #   rdi = n  rsi = m  rdx = C  rcx = A
    #   r12 = i  r13 = C + i*n  r14 = A + i*m
    #   r15 = fac base  rbp = fac end (also holds alpha/beta slots)
    xor    %r12, %r12              # i = 0
.Li_loop:
    cmp    %rdi, %r12
    jge    .Ldone

    mov    %r12, %rax
    imul   %rdi, %rax
    shl    $3, %rax
    lea    (%rdx,%rax), %r13       # r13 = C + i*n
    mov    %r12, %rax
    imul   %rsi, %rax
    shl    $3, %rax
    lea    (%rcx,%rax), %r14       # r14 = A + i*m

    # ---- scale row segment C[i][0 .. i] by beta (length L = i+1) ----
    mov    %r12, %r9
    inc    %r9                     # r9 = L
    mov    %r9, %r10
    and    $-4, %r10               # r10 = vector element count
    mov    %r10, %rax
    shr    $2, %rax                # number of 4-double blocks
    mov    %r13, %rbx              # rbx = running pointer
    vmovsd 8(%rbp), %xmm1          # xmm1 = beta
    test   %rax, %rax
    jz     .Lsc_tail
    vbroadcastsd %xmm1, %ymm2      # ymm2 = {beta x4}
.Lsc_vec:
    vmulpd (%rbx), %ymm2, %ymm3
    vmovupd %ymm3, (%rbx)
    add    $32, %rbx
    dec    %rax
    jnz    .Lsc_vec
.Lsc_tail:
    sub    %r10, %r9               # remainder count
    jz     .Lsc_done
.Lsc_scal:
    vmovsd (%rbx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx)
    add    $8, %rbx
    dec    %r9
    jnz    .Lsc_scal
.Lsc_done:

    # ---- fac[k] = alpha * A[i][k], k = 0..m-1 ----
    mov    %r14, %rbx              # source: A row i
    mov    %r15, %r9               # dest:   fac buffer
    vmovsd (%rbp), %xmm0           # xmm0 = alpha (reload, was clobbered)
.Lfac_loop:
    vmulsd (%rbx), %xmm0, %xmm2    # alpha * A[i*m+k]
    vmovsd %xmm2, (%r9)
    add    $8, %rbx
    add    $8, %r9
    cmp    %rbp, %r9
    jb     .Lfac_loop

    # ---- C[i][j] += fac[k]*A[j][k] summed over k ascending, j = 0..i ----
    mov    %r12, %r9
    inc    %r9                     # L = i+1
    mov    %r9, %r8
    shr    $3, %r8                 # number of 8-element blocks
    xor    %r11, %r11              # r11 = j (element index)
    test   %r8, %r8
    jz     .Lj_scal

.Lj_vec:
    mov    %r11, %rax
    imul   %rsi, %rax              # j*m
    shl    $3, %rax
    lea    (%rcx,%rax), %r9        # r9 = &A[j][0] (column 0 of row block)
    mov    %rsi, %r10
    shl    $3, %r10                # r10 = row stride of A in bytes
    xor    %rax, %rax              # rax = k counter
    vmovupd (%r13,%r11,8), %ymm0   # accumulators for j .. j+3
    vmovupd 32(%r13,%r11,8), %ymm1 # accumulators for j+4 .. j+7
.Lkv_loop:
    vbroadcastsd (%r15,%rax,8), %ymm2   # f = fac[k]
    # scratch pointers (scale 3/5/6/7 are not encodable):
    lea    (%r9,%r10,2), %r14
    add    %r10, %r14              # r14 = r9 + 3*r10  -> &A[j+3][k]
    lea    (%r9,%r10,4), %rbx
    add    %r10, %rbx              # rbx = r9 + 5*r10  -> &A[j+5][k]
    # gather column k of rows j..j+3 :  [A[j][k], A[j+1][k], A[j+2][k], A[j+3][k]]
    vmovsd (%r9), %xmm3                   # p = 0
    vmovhpd (%r9,%r10,1), %xmm3, %xmm3    # p = 1
    vmovsd (%r9,%r10,2), %xmm4            # p = 2
    vmovhpd (%r14), %xmm4, %xmm4          # p = 3
    vinsertf128 $1, %xmm4, %ymm3, %ymm3
    # gather column k of rows j+4..j+7
    vmovsd (%r9,%r10,4), %xmm5            # p = 4
    vmovhpd (%rbx), %xmm5, %xmm5          # p = 5
    vmovsd (%rbx,%r10,1), %xmm6           # p = 6
    vmovhpd (%rbx,%r10,2), %xmm6, %xmm6   # p = 7
    vinsertf128 $1, %xmm6, %ymm5, %ymm5
    vmulpd %ymm2, %ymm3, %ymm3     # f * A[j+p][k]  (rounds like mulsd)
    vmulpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm0, %ymm0     # lane j+p : acc += ...  (adds like addsd)
    vaddpd %ymm5, %ymm1, %ymm1
    add    $8, %r9                 # advance to column k+1
    inc    %rax
    cmp    %rsi, %rax
    jb     .Lkv_loop
    vmovupd %ymm0, (%r13,%r11,8)
    vmovupd %ymm1, 32(%r13,%r11,8)
    add    $8, %r11
    dec    %r8
    jnz    .Lj_vec

.Lj_scal:
    mov    %r12, %r8
    inc    %r8
    and    $7, %r8                 # remaining element count (0..7)
    jz     .Li_next
.Lj_scal_loop:
    mov    %r11, %rax
    imul   %rsi, %rax
    shl    $3, %rax
    lea    (%rcx,%rax), %r9        # A + j*m
    lea    (%r9,%rsi,8), %r10      # end of row j
    mov    %r15, %rbx              # fac pointer
    vmovsd (%r13,%r11,8), %xmm3    # accumulator = C[i][j] (already scaled)
.Ljs_k:
    vmovsd (%rbx), %xmm5           # f = fac[k]
    vmulsd (%r9), %xmm5, %xmm5     # f * A[j][k]
    vaddsd %xmm5, %xmm3, %xmm3     # acc += f*A[j][k]   (k ascending)
    add    $8, %rbx
    add    $8, %r9
    cmp    %r10, %r9
    jb     .Ljs_k
    vmovsd %xmm3, (%r13,%r11,8)
    inc    %r11
    dec    %r8
    jnz    .Lj_scal_loop

.Li_next:
    inc    %r12
    jmp    .Li_loop

.Ldone:
    vzeroupper
    # release the fac buffer (same size computation as in prologue)
    mov    %rsi, %rax
    shl    $3, %rax
    add    $15, %rax
    and    $-16, %rax
    add    $16, %rax
    add    %rax, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size syrk, .-syrk

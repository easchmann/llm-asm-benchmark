# syrk -- rank-k update of the lower triangle of C with data from A.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# for (i = 0; i < n; i++) {
#     for (j = 0; j <= i; j++) C[i*n+j] *= beta;
#     for (k = 0; k < m; k++)
#         for (j = 0; j <= i; j++)
#             C[i*n+j] += alpha * A[i*m+k] * A[j*m+k];
# }
#
# Implementation notes (bit-exact with the reference loop):
#  - Per row i, fac[k] = alpha * A[i*m+k] is precomputed once into a stack
#    buffer (same scalar mulsd, same rounding as the reference).
#  - The j and k loops are exchanged: for each j, C[i][j] accumulates
#    fac[k]*A[j*m+k] over k = 0..m-1 in ascending order -- the exact same
#    sequence of mulsd/addsd roundings as the reference for each element.
#  - The j dimension is vectorized with AVX (4 doubles per lane, 8 per
#    iteration).  Each accumulator lane accumulates across k strictly in
#    order (no FMA, no intra-dot-tree reduction), so results are identical.
#  - The j loop is a ranged loop (j <= i), so row lengths vary; 8-wide
#    blocks plus a scalar remainder handle every length without touching
#    the upper triangle.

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

    # ---- stack buffer for fac[k], k = 0..m-1 (rounded to 16 bytes) ----
    mov    %rsi, %rax
    shl    $3, %rax
    add    $15, %rax
    and    $-16, %rax
    sub    %rax, %rsp
    mov    %rsp, %r15              # r15 = fac buffer base
    lea    (%r15,%rsi,8), %rbp     # rbp = fac buffer end

    # persistent registers:
    #   rdi = n  rsi = m  rdx = C  rcx = A  xmm0 = alpha  xmm1 = beta
    #   r12 = i  r13 = C + i*n  r14 = A + i*m  r15 = fac  rbp = fac end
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
    vbroadcastsd %xmm1, %ymm2     # ymm2 = {beta x4}
    lea    1(%r12), %r9            # r9 = L
    mov    %r9, %r10
    and    $-4, %r10               # r10 = vector element count
    mov    %r13, %rbx              # rbx = running pointer
    mov    %r10, %rax
    shr    $2, %rax                # number of 4-double blocks
    test   %rax, %rax
    jz     .Lsc_tail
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
.Lfac_loop:
    vmulsd (%rbx), %xmm0, %xmm2    # alpha * A[i*m+k]
    vmovsd %xmm2, (%r9)
    add    $8, %rbx
    add    $8, %r9
    cmp    %rbp, %r9
    jb     .Lfac_loop

    # ---- C[i][j] += dot_k fac[k]*A[j][k], j = 0..i, k in ascending order ----
    mov    %r12, %r9
    inc    %r9                     # r9 = L
    mov    %r9, %r8
    shr    $3, %r8                 # number of 8-element blocks
    xor    %r11, %r11              # r11 = j (element index)
    test   %r8, %r8
    jz     .Lj_scal

.Lj_vec:
    mov    %r11, %rax
    imul   %rsi, %rax              # j*m
    shl    $3, %rax
    lea    (%rcx,%rax), %r9        # r9 = A + j*m   (row j of A)
    lea    (%r9,%rsi,8), %r10      # r10 = end of row j (m doubles)
    mov    %r15, %rbx              # rbx = fac pointer
    vmovupd (%r13,%r11,8), %ymm0   # accumulators for j .. j+3
    vmovupd 32(%r13,%r11,8), %ymm1 # accumulators for j+4 .. j+7
.Lkv_loop:
    vbroadcastsd (%rbx), %ymm2     # f = fac[k]
    vmulpd (%r9), %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0     # lane j..j+3 : acc += f*A[j][k]
    vmulpd 32(%r9), %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1     # lane j+4..j+7
    add    $8, %rbx
    add    $8, %r9
    cmp    %r10, %r9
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
    add    %rax, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size syrk, .-syrk

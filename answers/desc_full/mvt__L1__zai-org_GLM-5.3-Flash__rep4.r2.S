# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j] * y_1[j]   (dot product of row i with y_1)
# x2[i] += sum_j A[j][i] * y_2[j]   (computed row-major friendly:
#                                    for each row j: x2[i] += A[j][i]*y_2[j])
#
# System V ABI: n=rdi, x1=rsi, x2=rdx, y_1=rcx, y_2=r8, A=r9

    .text
    .globl mvt
    .type  mvt, @function
mvt:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # r15 = n
    mov    %rdi, %r15
    # rbp = A base, r13 = y_1 base, r12 = y_2 base
    mov    %r9,  %rbp
    mov    %rcx, %r13
    mov    %r8,  %r12
    # r10 = n * 8 (row stride of A in bytes)
    mov    %r15, %r10
    shl    $3,   %r10
    # r11 = n & ~3  (elements processed 4 at a time)
    mov    %r15, %r11
    and    $-4,  %r11
    # rdi = n - (n & ~3)  (scalar remainder count)
    mov    %r15, %rdi
    sub    %r11, %rdi

    # ------------------------------------------------------------------
    # Part 1: x1[i] += dot(A row i, y_1)
    #   r14 walks the rows of A (advanced by stride only),
    #   rsi walks x1; per-row element pointers are re-derived fresh.
    # ------------------------------------------------------------------
    mov    %r15, %rbx
    mov    %rbp, %r14
.Lrow:
    vxorpd %xmm0, %xmm0, %xmm0        # accumulator = 0
    test   %r11, %r11
    jz     .Lrow_scalar

    mov    %r13, %r8                  # r8 -> y_1 (fresh each row)
    mov    %r14, %r9                  # r9 -> A row (fresh each row)
    mov    %r11, %rcx
.Lrow_vec:
    vmovupd (%r9), %ymm1
    vmulpd  (%r8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %r8
    add     $32, %r9
    sub     $4,  %rcx
    jnz     .Lrow_vec

    # horizontal sum of ymm0 into low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_scalar:
    test   %rdi, %rdi
    jz     .Lrow_store
    lea    (%r14,%r11,8), %r9         # A row + vector part (fresh)
    lea    (%r13,%r11,8), %r8         # y_1  + vector part (fresh)
    mov    %rdi, %rcx
.Lrow_sca:
    vmovsd (%r9),  %xmm1
    vmulsd (%r8),  %xmm1, %xmm1
    vaddsd %xmm1,  %xmm0, %xmm0
    add    $8, %r8
    add    $8, %r9
    dec    %rcx
    jnz    .Lrow_sca

.Lrow_store:
    vaddsd (%rsi), %xmm0, %xmm0       # x1[i] + dot
    vmovsd %xmm0, (%rsi)
    add    $8,   %rsi
    add    %r10, %r14                 # next A row (row base only)
    dec    %rbx
    jnz    .Lrow

    # ------------------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j][i] * y_2[j]
    #   Iterated over rows j: x2[i] += A row j * y_2[j]
    #   r9 is the A row BASE and is advanced ONLY by the row stride
    #   per outer iteration; the inner loops use a separate element
    #   pointer (%rax) derived fresh from the row base each row. This
    #   avoids advancing the row base twice per row.
    # ------------------------------------------------------------------
    mov    %rbp, %r9                  # r9 -> current A row (base)
    mov    %r15, %rbx
.Lcol:
    vbroadcastsd (%r12), %ymm0        # y_2[j] in all lanes (AVX2)
    test   %r11, %r11
    jz     .Lcol_scalar

    mov    %rdx, %r8                  # r8 -> x2 (fresh each row)
    mov    %r9,  %rax                 # rax -> A row elements (fresh each row)
    mov    %r11, %rcx
.Lcol_vec:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8), %ymm1, %ymm2
    vmovupd %ymm2, (%r8)
    add     $32, %rax
    add     $32, %r8
    sub     $4,  %rcx
    jnz     .Lcol_vec

.Lcol_scalar:
    test   %rdi, %rdi
    jz     .Lcol_next
    mov    %rdi, %rcx
    lea    (%r9, %r11,8), %rax        # A row base + vector part
    lea    (%rdx,%r11,8), %r8         # x2 + vector part
.Lcol_sca:
    vmovsd (%rax), %xmm1
    vmulsd %xmm1,  %xmm0, %xmm1       # xmm1 = A[j][i] * y_2[j]
    vaddsd (%r8),  %xmm1, %xmm1       # xmm1 += x2[i]
    vmovsd %xmm1,  (%r8)
    add    $8, %rax
    add    $8, %r8
    dec    %rcx
    jnz    .Lcol_sca

.Lcol_next:
    add    $8,   %r12                 # next y_2 element
    add    %r10, %r9                  # next A row (advance base once)
    dec    %rbx
    jnz    .Lcol

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size mvt, .-mvt

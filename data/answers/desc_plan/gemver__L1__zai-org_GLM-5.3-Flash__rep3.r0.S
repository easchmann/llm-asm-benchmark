# ---------------------------------------------------------------------------
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# x86-64, System V ABI, GNU assembler (AT&T syntax).
# Uses AVX (256-bit) + FMA3 (vfmadd231pd). No calls, no AVX-512.
#
# Register plan:
#   callee-saved: rbx=n  rbp=A  r10=8*n (row stride in bytes)
#                 r12=w  r13=x  r14=y  r15=z
#   scratch: rax, rcx, rdx, rsi, rdi, r8, r9, r11, xmm0-7
#   stack slots: (%rsp)=alpha, 8(%rsp)=beta, 16(%rsp)=broadcast scratch
# ---------------------------------------------------------------------------

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Load stack arguments (entry: w at rsp+8, x at +16, y at +24, z at +32;
    # after 6 pushes: +56, +64, +72, +80).
    mov  %rdi, %rbx                 # n
    mov  %rsi, %rbp                 # A
    mov  56(%rsp), %r12             # w
    mov  64(%rsp), %r13             # x
    mov  72(%rsp), %r14             # y
    mov  80(%rsp), %r15             # z

    sub  $56, %rsp                  # realigned frame + spill slots
    vmovsd %xmm0, (%rsp)            # alpha (stable across phases)
    vmovsd %xmm1, 8(%rsp)           # beta  (stable across phases)

    mov  %rbx, %r10
    shl  $3, %r10                   # r10 = 8*n : row stride of A in bytes

# ===========================================================================
# Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]    (vectorized over j)
# ===========================================================================
    mov  %rdx, %rsi                 # rsi = u1
    mov  %r8,  %rdi                 # rdi = u2
    mov  %r9,  %rdx                 # rdx = v2
    # %rcx = v1 (unchanged from entry)
    xor  %r9d, %r9d                 # i = 0
    mov  %rbp, %r8                  # r8 = row base = A + i*8n
.Lp1_row:
    vbroadcastsd (%rsi,%r9,8), %ymm1        # u1[i] in all lanes
    vbroadcastsd (%rdi,%r9,8), %ymm2        # u2[i] in all lanes
    mov  %rbx, %rax
    and  $-4, %rax
    shl  $3, %rax                   # rax = 8*vc : vector-loop byte limit
    xor  %r11d, %r11d               # byte counter
.Lp1_vec:
    cmp  %rax, %r11
    jae  .Lp1_tail
    vmovupd (%rcx,%r11), %ymm3      # v1[j..j+3]
    vmovupd (%rdx,%r11), %ymm4      # v2[j..j+3]
    vmovupd (%r8,%r11),  %ymm0      # A[i][j..j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm0 # A += u1[i]*v1[j]
    vfmadd231pd %ymm4, %ymm2, %ymm0 # A += u2[i]*v2[j]
    vmovupd %ymm0, (%r8,%r11)
    add  $32, %r11
    jmp  .Lp1_vec
.Lp1_tail:
    mov  %rax, %r11
    shr  $3, %r11                   # j = vc
    vmovsd (%rsi,%r9,8), %xmm4      # u1[i]
    vmovsd (%rdi,%r9,8), %xmm5      # u2[i]
.Lp1_tl:
    cmp  %rbx, %r11
    jae  .Lp1_next
    vmovsd (%r8,%r11,8), %xmm0      # A[i][j]
    vmovsd (%rcx,%r11,8), %xmm6     # v1[j]
    vmulsd %xmm6, %xmm4, %xmm6      # u1[i]*v1[j]
    vaddsd %xmm6, %xmm0, %xmm0
    vmovsd (%rdx,%r11,8), %xmm7     # v2[j]
    vmulsd %xmm7, %xmm5, %xmm7      # u2[i]*v2[j]
    vaddsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%r11,8)
    inc  %r11
    jmp  .Lp1_tl
.Lp1_next:
    inc  %r9
    add  %r10, %r8
    cmp  %rbx, %r9
    jb   .Lp1_row

# ===========================================================================
# Phase 2:  x[i] += beta * A[j][i] * y[j]
#   Restructured as "for each row j: for each column i: x[i] += ...".
#   For a fixed i the terms are added in ascending j order, exactly as the
#   row-major formulation; the strided column access becomes contiguous.
#   s = beta*y[j] is broadcast and multiplied across the row of A.
# ===========================================================================
    xor  %r9d, %r9d                 # j = 0 (row index)
    mov  %rbp, %r8                  # r8 = row base = A + j*8n
.Lp2_row:
    vmovsd (%r14,%r9,8), %xmm0      # y[j]
    vmulsd 8(%rsp), %xmm0, %xmm0    # s = beta * y[j]
    vmovsd %xmm0, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm1    # s in all lanes
    mov  %rbx, %rax
    and  $-4, %rax
    shl  $3, %rax                   # byte limit = 8*vc
    xor  %r11d, %r11d
.Lp2_vec:
    cmp  %rax, %r11
    jae  .Lp2_tail
    vmovupd (%r13,%r11), %ymm0      # x[i..i+3]
    vmovupd (%r8,%r11),  %ymm2      # A[j][i..i+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0 # x += s * A[j][i]
    vmovupd %ymm0, (%r13,%r11)
    add  $32, %r11
    jmp  .Lp2_vec
.Lp2_tail:
    mov  %rax, %r11
    shr  $3, %r11                   # i = vc
.Lp2_tl:
    cmp  %rbx, %r11
    jae  .Lp2_next
    vmovsd (%r13,%r11,8), %xmm2     # x[i]
    vmovsd (%r8,%r11,8),  %xmm3     # A[j][i]
    vmulsd %xmm3, %xmm0, %xmm3      # s * A[j][i]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%r11,8)
    inc  %r11
    jmp  .Lp2_tl
.Lp2_next:
    inc  %r9
    add  %r10, %r8
    cmp  %rbx, %r9
    jb   .Lp2_row

# ===========================================================================
# Phase 3:  x[i] += z[i]
# ===========================================================================
    mov  %rbx, %rax
    and  $-4, %rax
    shl  $3, %rax                   # byte limit = 8*vc
    xor  %r11d, %r11d
.Lp3_vec:
    cmp  %rax, %r11
    jae  .Lp3_tail
    vmovupd (%r13,%r11), %ymm0
    vaddpd (%r15,%r11), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r11)
    add  $32, %r11
    jmp  .Lp3_vec
.Lp3_tail:
    mov  %rax, %r11
    shr  $3, %r11                   # i = vc
.Lp3_tl:
    cmp  %rbx, %r11
    jae  .Lp4_start
    vmovsd (%r13,%r11,8), %xmm0
    vaddsd (%r15,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r11,8)
    inc  %r11
    jmp  .Lp3_tl

# ===========================================================================
# Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
#   Per-row dot product with a 4-lane vector accumulator; the horizontal
#   reduction is a pairwise tree sum of the 4 lane partials; the scalar tail
#   is accumulated in ascending j order and added last.
# ===========================================================================
.Lp4_start:
    xor  %r9d, %r9d                 # i = 0
    mov  %rbp, %r8                  # r8 = row base = A + i*8n
.Lp4_row:
    vxorpd %ymm0, %ymm0, %ymm0      # zero 4-lane accumulator
    mov  %rbx, %rax
    and  $-4, %rax
    shl  $3, %rax                   # byte limit = 8*vc
    xor  %r11d, %r11d
.Lp4_vec:
    cmp  %rax, %r11
    jae  .Lp4_tail
    vmovupd (%r8,%r11),  %ymm1      # A[i][j..j+3]
    vmovupd (%r13,%r11), %ymm2      # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0 # acc += A*x
    add  $32, %r11
    jmp  .Lp4_vec
.Lp4_tail:
    vxorpd %xmm4, %xmm4, %xmm4      # scalar tail accumulator = 0
    mov  %rax, %r11
    shr  $3, %r11                   # j = vc
.Lp4_tl:
    cmp  %rbx, %r11
    jae  .Lp4_reduce
    vmovsd (%r13,%r11,8), %xmm5     # x[j]
    vmulsd (%r8,%r11,8), %xmm5, %xmm5   # A[i][j]*x[j]
    vaddsd %xmm5, %xmm4, %xmm4
    inc  %r11
    jmp  .Lp4_tl
.Lp4_reduce:
    # Horizontal reduction: tree-combine the 4 lane partial sums.
    vextractf128 $1, %ymm0, %xmm1   # upper two lanes (p2, p3)
    vaddpd  %xmm1, %xmm0, %xmm0     # low pair: p0+p2, p1+p3
    unpckhpd %xmm0, %xmm2           # xmm2[63:0] = p1+p3
    vaddsd  %xmm2, %xmm0, %xmm0     # (p0+p2) + (p1+p3)
    vaddsd  %xmm4, %xmm0, %xmm0     # add scalar tail partial
    vmulsd (%rsp), %xmm0, %xmm0     # * alpha
    vmovsd (%r12,%r9,8), %xmm2      # w[i]
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%r9,8)
.Lp4_next:
    inc  %r9
    add  %r10, %r8
    cmp  %rbx, %r9
    jb   .Lp4_row

    add  $56, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size gemver, . - gemver

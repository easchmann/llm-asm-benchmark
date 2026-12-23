# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#       q[i] = sum_j A[i*m+j] * p[j]
#       s[j] += r[i] * A[i*m+j]   for j in 0..m-1
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (no AVX-512, no FMA needed).

    .text
    .globl bicg
    .type  bicg, @function
    .p2align 4
bicg:
    # Callee-saved registers used:
    #   rbx : pointer to r[i]
    #   r12 : m
    #   r13 : p
    #   r14 : s (base)
    #   r15 : pointer to current row of A
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # 7th argument (r) is at 8(%rsp) on entry; with 5 pushes: 48(%rsp)
    movq 48(%rsp), %rbx
    movq %rdi, %r12            # m
    movq %r9,  %r13            # p
    movq %rcx, %r14            # s
    movq %rdx, %r15            # A (current row pointer)
    # rsi = n (loop counter), r8 = q (current element pointer)

    # ---------------- zero s[0..m-1] ----------------
    vpxor  %ymm0, %ymm0, %ymm0
    movq   %r14, %r10          # moving copy of s
    movq   %r12, %rdi
    shr    $2, %rdi            # number of 4-double blocks
    jz     .Lzero_tail
.Lzero4:
    vmovupd %ymm0, (%r10)
    add    $32, %r10
    dec    %rdi
    jnz    .Lzero4
.Lzero_tail:
    movq   %r12, %rdi
    and    $3, %rdi
    jz     .Lzero_done
.Lzero_sc:
    vmovsd %xmm0, (%r10)
    add    $8, %r10
    dec    %rdi
    jnz    .Lzero_sc
.Lzero_done:

    # ---------------- main i loop ----------------
    # rsi = remaining n, r15 = current A row, rbx = current r, r8 = current q
.Li_loop:
    # ---- q[i] = dot(row, p) ----
    vxorpd %ymm1, %ymm1, %ymm1 # vector accumulator (4 partial sums)
    movq   %r15, %r10          # copy of row pointer
    movq   %r13, %r11          # copy of p pointer
    movq   %r12, %rdi
    shr    $2, %rdi
    jz     .Lq_tail
.Lq_vec:
    vmovupd (%r10), %ymm2      # A row element block
    vmovupd (%r11), %ymm3      # p element block
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    add    $32, %r10
    add    $32, %r11
    dec    %rdi
    jnz    .Lq_vec
    # horizontal sum of the 4 partial sums into xmm1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1    # [a+c, b+d]
    vunpckhpd %xmm1, %xmm1, %xmm2 # [b+d, b+d]
    vaddsd %xmm2, %xmm1, %xmm1    # a+b+c+d
.Lq_tail:
    movq   %r12, %rdi
    and    $3, %rdi
    jz     .Lq_store
.Lq_sc:
    vmovsd (%r10), %xmm2       # A[i*m+j]
    vmulsd (%r11), %xmm2, %xmm2 # * p[j]
    vaddsd %xmm2, %xmm1, %xmm1
    add    $8, %r10
    add    $8, %r11
    dec    %rdi
    jnz    .Lq_sc
.Lq_store:
    vmovsd %xmm1, (%r8)        # q[i] = dot product

    # ---- s[j] += r[i] * A[i*m+j] ----
    vbroadcastsd (%rbx), %ymm5  # all lanes = r[i]
    movq   %r15, %r10          # copy of row pointer
    movq   %r14, %r11          # copy of s pointer
    movq   %r12, %rdi
    shr    $2, %rdi
    jz     .Ls_tail
.Ls_vec:
    vmovupd (%r10), %ymm2      # A row element block
    vmovupd (%r11), %ymm3      # s element block
    vmulpd %ymm5, %ymm2, %ymm6 # r[i] * A
    vaddpd %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r11)      # store back to s
    add    $32, %r10
    add    $32, %r11
    dec    %rdi
    jnz    .Ls_vec
.Ls_tail:
    movq   %r12, %rdi
    and    $3, %rdi
    jz     .Ls_done
.Ls_sc:
    vmovsd (%r11), %xmm3       # s[j]
    vmovsd (%r10), %xmm2       # A[i*m+j]
    vmulsd %xmm5, %xmm2, %xmm2 # r[i] * A (r[i] is in low lane of xmm5)
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r11)
    add    $8, %r10
    add    $8, %r11
    dec    %rdi
    jnz    .Ls_sc
.Ls_done:

    # ---- advance per-i pointers ----
    add    $8, %rbx            # r++
    add    $8, %r8             # q++
    movq   %r12, %rax
    shl    $3, %rax
    add    %rax, %r15          # row pointer += 8*m
    dec    %rsi
    jnz    .Li_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size bicg, .-bicg

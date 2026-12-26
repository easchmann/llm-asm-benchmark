# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 arguments:
#   rdi = m
#   rsi = n
#   rdx = A (n x m, row-major)
#   rcx = s (m elements, output)
#   r8  = q (n elements, output)
#   r9  = p (m elements)
#   stack[8(%rsp) on entry] = r (n elements, i.e. 56(%rsp) after the pushes)
#
# Computes:
#   s = 0 (all m elements)
#   for i in 0..n-1:
#       q[i] = sum_j A[i][j] * p[j]
#       for j: s[j] += r[i] * A[i][j]

    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m (constant)
    movq    %rsi, %r13          # r13 = n (outer loop counter)
    movq    %rdx, %r14          # r14 = base of current row of A
    movq    %rcx, %rbx          # rbx = s
    movq    %r9,  %r15          # r15 = p
    movq    56(%rsp), %rbp      # rbp = r (return addr + 6 saved regs)
                                # r8 already holds q

    # ---------------- zero s ----------------
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rbx, %rdx
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lzero_vec
.Lzero_tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Louter
.Lzero_scalar:
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lzero_scalar

    # ---------------- outer loop over rows ----------------
.Louter:
    # ---- q[i] = dot(A[i][:], p) ----
    vpxor   %xmm2, %xmm2, %xmm2     # vector accumulator
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Ldot_tailsetup
    movq    %r14, %rsi              # moving pointer: A row
    movq    %r15, %r10              # moving pointer: p
.Ldot_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  (%r10), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %r10
    decq    %rcx
    jnz     .Ldot_vec
.Ldot_tailsetup:
    vpxor   %xmm3, %xmm3, %xmm3     # scalar tail accumulator
    movq    %r12, %rcx
    shrq    $2, %rcx
    shlq    $5, %rcx                # offset = (m>>2)*32 bytes = (m&~3)*8
    movq    %r14, %rsi
    addq    %rcx, %rsi
    movq    %r15, %r10
    addq    %rcx, %r10
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Ldot_reduce
.Ldot_scalar:
    movsd   (%rsi), %xmm0
    mulsd   (%r10), %xmm0
    addsd   %xmm0, %xmm3
    addq    $8, %rsi
    addq    $8, %r10
    decq    %rcx
    jnz     .Ldot_scalar
.Ldot_reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2     # lanes: [a0+a2, a1+a3]
    vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = a0+a2+a1+a3 (full horizontal sum)
    vaddsd  %xmm3, %xmm2, %xmm2     # add scalar-tail partial
    vmovsd  %xmm2, (%r8)

    # ---- s[j] += r[i] * A[i][j] ----
    vbroadcastsd (%rbp), %ymm1      # broadcast r[i] to all lanes (AVX1 form)
    movsd   (%rbp), %xmm4           # keep r[i] scalar for the tail
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Ls_tailsetup
    movq    %r14, %rsi              # moving pointer: A row
    movq    %rbx, %rdx              # moving pointer: s
.Ls_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Ls_vec
.Ls_tailsetup:
    movq    %r12, %rcx
    shrq    $2, %rcx
    shlq    $5, %rcx                # offset = (m>>2)*32 bytes = (m&~3)*8
    movq    %r14, %rsi
    addq    %rcx, %rsi
    movq    %rbx, %rdx
    addq    %rcx, %rdx
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Lrow_done
.Ls_scalar:
    movsd   (%rsi), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ls_scalar
.Lrow_done:
    leaq    (%r14, %r12, 8), %r14   # next row of A
    addq    $8, %rbp                # next r[i]
    addq    $8, %r8                 # next q slot
    decq    %r13
    jnz     .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg

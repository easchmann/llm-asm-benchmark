    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %r12
    pushq   %r13
    leaq    (,%rdi,8), %r12         # r12 = row stride in bytes (8*n)
    leaq    -4(%rdi), %r13          # r13 = n - 4 (vector loop limit)

# ------------------------------------------------------------------
# Pass 1: x1[i] += sum_j A[i*n+j] * y_1[j]
# ------------------------------------------------------------------
    xorl    %r10d, %r10d            # r10 = i
    movq    %r9, %r11               # r11 = &A[i*n]
.Lp1_outer:
    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
    xorl    %eax, %eax              # rax = j
    cmpq    %r13, %rax
    jg      .Lp1_reduce             # n < 4: skip vector loop
.Lp1_vec:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r13, %rax
    jle     .Lp1_vec
.Lp1_reduce:
    # Horizontal sum FIRST. Scalar (VEX xmm) ops used by the tail
    # below zero bits 128-255 of the destination ymm register, so the
    # tail must not run while partial sums still live in lanes 2-3.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [y0+y2, y1+y3]
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # total in lane 0
    cmpq    %rdi, %rax
    jge     .Lp1_store
.Lp1_tail:                          # scalar remainder, lane 0 only
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp1_tail
.Lp1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    addq    %r12, %r11              # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lp1_outer

# ------------------------------------------------------------------
# Pass 2: x2[j] += sum_i A[i*n+j] * y_2[i]
#   iterate rows, broadcast y_2[i], update x2 vector-wise
# ------------------------------------------------------------------
    xorl    %r10d, %r10d            # r10 = i
    movq    %r9, %r11               # r11 = &A[i*n]
.Lp2_outer:
    vbroadcastsd (%r8,%r10,8), %ymm3
    xorl    %eax, %eax              # rax = j
    cmpq    %r13, %rax
    jg      .Lp2_tail_entry         # n < 4: skip vector loop
.Lp2_vec:
    vmovupd (%r11,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jle     .Lp2_vec
.Lp2_tail_entry:
    cmpq    %rdi, %rax
    jge     .Lp2_next
.Lp2_tail:
    vmovsd  (%r11,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp2_tail
.Lp2_next:
    addq    %r12, %r11              # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lp2_outer

    vzeroupper
    popq    %r13
    popq    %r12
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits

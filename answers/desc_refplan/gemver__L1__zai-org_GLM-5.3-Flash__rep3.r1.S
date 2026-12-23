# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX/AVX2 (no AVX-512).
#
# Register usage:
#   xmm0 = alpha, xmm1 = beta (kept live through all steps; never clobbered)
#   r15 = n, rdi = n & -4 (vector limit), r14 = row index,
#   r13 = current row pointer of A, rax = column index
#   r10 = w, r11 = x, rbx = y, r12 = z
#   ymm2..ymm6 = temporaries

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 48(%rsp), %r10          # w
    movq 56(%rsp), %r11          # x
    movq 64(%rsp), %rbx          # y
    movq 72(%rsp), %r12          # z
    movq %rdi, %r15              # n
    movq %r15, %rdi
    andq $-4, %rdi               # limit = n & -4
    movq %rsi, %r13              # row pointer = A

/* ---------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    xorl %r14d, %r14d
.L1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm3      # u1[i]
    vbroadcastsd (%r8,%r14,8), %ymm4       # u2[i]
    xorl %eax, %eax
    cmpq %rdi, %rax
    jge .L1_tail
.L1_vec:
    vmulpd (%rcx,%rax,8), %ymm3, %ymm5     # u1[i]*v1[j..j+3]
    vmulpd (%r9,%rax,8), %ymm4, %ymm6      # u2[i]*v2[j..]
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd (%r13,%rax,8), %ymm5, %ymm5     # + A[i][j..]
    vmovups %ymm5, (%r13,%rax,8)
    addq $4, %rax
    cmpq %rdi, %rax
    jl .L1_vec
.L1_tail:
    cmpq %r15, %rax
    jge .L1_end
    vmulsd (%rcx,%rax,8), %xmm3, %xmm5
    vmulsd (%r9,%rax,8), %xmm4, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd (%r13,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L1_tail
.L1_end:
    leaq (%r13,%r15,8), %r13               # next row
    incq %r14
    cmpq %r15, %r14
    jl .L1_row

/* ---------- Step 2: x[c] += beta * sum_r A[r][c]*y[r] ---------- */
    movq %rsi, %r13
    xorl %r14d, %r14d
.L2_row:
    vmulsd (%rbx,%r14,8), %xmm1, %xmm3     # beta * y[r]
    vbroadcastsd %xmm3, %ymm3
    xorl %eax, %eax
    cmpq %rdi, %rax
    jge .L2_tail
.L2_vec:
    vmulpd (%r13,%rax,8), %ymm3, %ymm4     # t*A[r][c..]
    vaddpd (%r11,%rax,8), %ymm4, %ymm4     # + x[c..]
    vmovups %ymm4, (%r11,%rax,8)
    addq $4, %rax
    cmpq %rdi, %rax
    jl .L2_vec
.L2_tail:
    cmpq %r15, %rax
    jge .L2_end
    vmulsd (%r13,%rax,8), %xmm3, %xmm4
    vaddsd (%r11,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L2_tail
.L2_end:
    leaq (%r13,%r15,8), %r13
    incq %r14
    cmpq %r15, %r14
    jl .L2_row

/* ---------- Step 3: x[i] += z[i] ---------- */
    xorl %eax, %eax
    cmpq %rdi, %rax
    jge .L3_tail
.L3_vec:
    vmovups (%r11,%rax,8), %ymm4
    vaddpd (%r12,%rax,8), %ymm4, %ymm4
    vmovups %ymm4, (%r11,%rax,8)
    addq $4, %rax
    cmpq %rdi, %rax
    jl .L3_vec
.L3_tail:
    cmpq %r15, %rax
    jge .L4_start
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd (%r12,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L3_tail

/* ---------- Step 4: w[i] += alpha * sum_j A[i][j]*x[j] ---------- */
.L4_start:
    movq %rsi, %r13
    xorl %r14d, %r14d
.L4_row:
    vxorpd %ymm2, %ymm2, %ymm2             # vector accumulator
    xorl %eax, %eax
    cmpq %rdi, %rax
    jge .L4_reduce
.L4_vec:
    vmovups (%r11,%rax,8), %ymm4           # x[j..]
    vmulpd (%r13,%rax,8), %ymm4, %ymm4     # * A[i][j..]
    vaddpd %ymm4, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rdi, %rax
    jl .L4_vec
.L4_reduce:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm5, %xmm2, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6            # full dot product in both lanes
.L4_tail:
    cmpq %r15, %rax
    jge .L4_end
    vmovsd (%r13,%rax,8), %xmm5
    vmulsd (%r11,%rax,8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    incq %rax
    jmp .L4_tail
.L4_end:
    vmulsd %xmm6, %xmm0, %xmm3             # alpha * d
    vaddsd (%r10,%r14,8), %xmm3, %xmm3     # + w[i]
    vmovsd %xmm3, (%r10,%r14,8)
    leaq (%r13,%r15,8), %r13
    incq %r14
    cmpq %r15, %r14
    jl .L4_row

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver

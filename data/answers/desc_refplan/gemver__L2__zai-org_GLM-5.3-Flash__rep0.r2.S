# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes, in order:
#   1) A = A + u1*v1^T + u2*v2^T
#   2) x = x + beta * A^T y + z      (uses updated A)
#   3) w = w + alpha * A x           (uses updated A and updated x)
#
# GNU assembler, AT&T syntax, System V AMD64. Uses AVX/AVX2, no FMA, no AVX-512.

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15                     # 40 bytes pushed

    # Stack arguments are now at rsp+48 (w), +56 (x), +64 (y), +72 (z)
    movq 48(%rsp), %r10            # r10 = w
    movq 56(%rsp), %r11            # r11 = x
    movq 64(%rsp), %rbx            # rbx = y
    movq 72(%rsp), %r12            # r12 = z

    movq %rdi, %r14                # r14 = n (tail bound)
    movq %rsi, %r13                # r13 = A (row pointer, step 1)
    movq %rdi, %rsi
    salq $3, %rsi                  # rsi = 8*n (row stride in bytes)
    movq %rdi, %r15
    andq $-4, %r15                 # r15 = n & ~3 (vector part bound)

    # ---------------- Step 1: A = A + u1*v1^T + u2*v2^T ----------------
    movq %r14, %rdi                # row counter = n
.L1_row:
    vbroadcastsd (%rdx), %ymm2     # ymm2 = u1[i]
    vbroadcastsd (%r8),  %ymm3     # ymm3 = u2[i]
    xorq %rax, %rax
.L1_vec:
    cmpq %r15, %rax
    jae .L1_tail
    vmovupd (%r13,%rax,8), %ymm4         # A[i][j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm5  # u1[i]*v1[j]
    vmulpd  (%r9, %rax,8), %ymm3, %ymm6  # u2[i]*v2[j]
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_vec
.L1_tail:
    cmpq %r14, %rax
    jae .L1_next
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%rcx,%rax,8), %xmm2, %xmm5
    vmulsd (%r9, %rax,8), %xmm3, %xmm6
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L1_tail
.L1_next:
    addq $8, %rdx
    addq $8, %r8
    addq %rsi, %r13                # next row of A
    decq %rdi
    jnz .L1_row

    # restore r13 = A base (r13 advanced by n rows of 8*n bytes)
    movq %r14, %rax
    salq $3, %rax                  # 8*n
    imulq %r14, %rax               # 8*n*n
    subq %rax, %r13

    # ---------------- Step 2: x = x + beta * A^T y ----------------
    # For each row r: t = beta*y[r]; x[c] += t * A[r][c] for all c.
    movq %r14, %rdi                # row counter = n
    movq %r13, %rcx                # rcx = A row walker
    movq %rbx, %rdx                # rdx = y walker
.L2_row:
    vmulsd (%rdx), %xmm1, %xmm2    # t = beta * y[r]
    vbroadcastsd %xmm2, %ymm2
    xorq %rax, %rax
.L2_vec:
    cmpq %r15, %rax
    jae .L2_tail
    vmovupd (%r11,%rax,8), %ymm4         # x[c..c+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm5  # t * A[r][c]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq $4, %rax
    jmp .L2_vec
.L2_tail:
    cmpq %r14, %rax
    jae .L2_next
    vmovsd (%r11,%rax,8), %xmm4
    vmulsd (%rcx,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L2_tail
.L2_next:
    addq $8, %rdx
    addq %rsi, %rcx                # next row of A
    decq %rdi
    jnz .L2_row

    # ---------------- Step 3: x = x + z ----------------
    xorq %rax, %rax
.L3_vec:
    cmpq %r15, %rax
    jae .L3_tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_tail:
    cmpq %r14, %rax
    jae .L4_init
    vmovsd (%r11,%rax,8), %xmm4
    vaddsd (%r12,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .L3_tail

    # ---------------- Step 4: w = w + alpha * A x ----------------
    # For each row i: d = dot product of A row i with the updated x (four-lane
    # vector sum plus a separate scalar tail sum, reduced at the end);
    # w[i] = w[i] + alpha * d.
.L4_init:
    movq %r14, %rdi                # row counter = n
    movq %r13, %rcx                # rcx = A row walker
.L4_row:
    vxorpd %ymm4, %ymm4, %ymm4     # vector part accumulator (four lanes)
    vxorpd %xmm7, %xmm7, %xmm7     # scalar tail accumulator (separate: a
    xorq %rax, %rax                # VEX-128 write would zero ymm4's upper half)
.L4_vec:
    cmpq %r15, %rax
    jae .L4_tail
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  (%r11,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq $4, %rax
    jmp .L4_vec
.L4_tail:
    cmpq %r14, %rax
    jae .L4_red
    vmovsd (%rcx,%rax,8), %xmm5
    vmulsd (%r11,%rax,8), %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7
    incq %rax
    jmp .L4_tail
.L4_red:
    # Reduce: ymm4 holds lane partial sums [l0,l1,l2,l3]; xmm7 the tail sum.
    vextractf128 $1, %ymm4, %xmm5        # xmm5 = [l2, l3]
    vaddpd  %xmm5, %xmm4, %xmm5          # xmm5 = [l0+l2, l1+l3]
    vaddsd  %xmm7, %xmm5, %xmm5          # lane 0 = l0+l2 + tail sum
    vhaddpd %xmm5, %xmm5, %xmm5          # lane 0 = total dot product
    vmulsd  %xmm5, %xmm0, %xmm5          # alpha * d
    vmovsd  (%r10), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6          # w[i] + alpha*d
    vmovsd  %xmm6, (%r10)
    addq $8, %r10                        # next w element
    addq %rsi, %rcx                      # next row of A
    decq %rdi
    jnz .L4_row

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemver, .-gemver

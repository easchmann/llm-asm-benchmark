    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp        # align stack

    # constants
    movsd .Lone(%rip), %xmm4       # 1.0
    movsd .Lhalf(%rip), %xmm5      # 0.5
    movsd .L125(%rip), %xmm6       # 0.125

    # n-2 for loop limits
    movq %rsi, %r10
    subq $2, %r10            # r10 = n-2 (loop count for i, j)

    # precompute n*n
    movq %rsi, %r11
    imulq %rsi, %r11         # r11 = n*n

    # Time step loop
    movq %rdi, %r9           # tsteps counter
.Ltloop:
    testq %r9, %r9
    jz .Ldone

    # ========== FIRST SWEEP: B from A ==========
    # for i = 1 .. n-2
    movq $1, %r12            # i loop
.Li1:
    cmpq %r10, %r12
    jg .Lend_i1

    # for j = 1 .. n-2
    movq $1, %r13            # j loop
.Lj1:
    cmpq %r10, %r13
    jg .Lend_j1

    # pointer setup
    # base = (i*n + j)*n + 1
    movq %r12, %rax
    imulq %rsi, %rax         # i*n
    addq %r13, %rax          # i*n + j
    imulq %rsi, %rax         # (i*n+j)*n
    addq $1, %rax            # +1
    leaq (%rdx,%rax,8), %r14 # &A[i][j][1]
    leaq (%rcx,%rax,8), %r15 # &B[i][j][1]

    # k = 1 to n-2, vectorized 4 at a time
    movq $1, %r8
    movq %r10, %rbx
    subq $3, %rbx            # rbx = n-4 (last safe k for 4-wide)
.Lk1:
    cmpq %rbx, %r8
    jg .Lk1scalar

    # load A[i][j][k..k+3] and neighbors
    vmovupd (%r14), %ymm0        # A[i][j][k]
    vmovupd -8(%r14), %ymm1      # A[i][j][k-1]
    vmovupd 8(%r14), %ymm2       # A[i][j][k+1]
    vmovupd -8(%r14,%r11,8), %ymm3  # A[i-1][j][k]
    vmovupd 8(%r14,%r11,8), %ymm4   # A[i+1][j][k]

    # compute A[i][j+1][k] and A[i][j-1][k]
    leaq (%r14,%rsi,8), %rax    # A[i][j+1]
    leaq (%r14,%rsi,8), %rcx
    subq %rsi, %rax
    subq %rsi, %rcx
    subq $8, %rax
    addq $8, %rcx
    vmovupd -8(%rax), %ymm5    # A[i][j-1]
    vmovupd 8(%rcx), %ymm6     # A[i][j+1]

    # compute 0.125*(A[i+1] - 2*A[i] + A[i-1]) along k
    vsubpd %ymm0, %ymm4, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vmulpd %ymm6, %ymm0, %ymm8  # not used individually; do below

    # Actually do: tmp1 = A[i][j+1] - 2*A[i][j] + A[i][j-1]
    vsubpd %ymm0, %ymm6, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7

    # tmp2 = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    vsubpd %ymm0, %ymm2, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vaddpd %ymm1, %ymm8, %ymm8

    # tmp3 = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
    vsubpd %ymm0, %ymm4, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vaddpd %ymm3, %ymm9, %ymm9

    # combine: B = A + 0.125*(tmp1+tmp2+tmp3)
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vmulpd %ymm6, %ymm7, %ymm7   # note: %ymm6 still holds 0.125
    vaddpd %ymm0, %ymm7, %ymm7
    vmovupd %ymm7, (%r15)

    addq $8, %r14
    addq $8, %r15
    addq $4, %r8
    jmp .Lk1

.Lk1scalar:
    # remaining k values (0,1,2,3 left)
.Lk1scalarloop:
    cmpq %r10, %r8
    jg .Lend_k1

    movsd (%r14), %xmm0          # A[i][j][k]
    movsd -8(%r14), %xmm1        # A[i][j][k-1]
    movsd 8(%r14), %xmm2         # A[i][j][k+1]
    movsd -8(%r14,%r11,8), %xmm3 # A[i-1][j][k]
    movsd 8(%r14,%r11,8), %xmm4  # A[i+1][j][k]
    movsd -8(%r14,%rsi,8), %xmm5 # A[i][j-1]
    movsd 8(%r14,%rsi,8), %xmm6  # A[i][j+1]

    # tmp = A[i][j+1] - 2*A[i][j] + A[i][j-1]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm5, %xmm6

    # tmp2 = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm2
    addsd %xmm1, %xmm2

    # tmp3 = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm4
    addsd %xmm3, %xmm4

    addsd %xmm6, %xmm2
    addsd %xmm4, %xmm2
    mulsd %xmm6, %xmm2      # *0.125
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15)

    addq $8, %r14
    addq $8, %r15
    incq %r8
    jmp .Lk1scalarloop

.Lend_k1:
    # next j
    incq %r13
    jmp .Lj1

.Lend_j1:
    # next i
    incq %r12
    jmp .Li1

.Lend_i1:

    # ========== SECOND SWEEP: A from B ==========
    movq $1, %r12
.Li2:
    cmpq %r10, %r12
    jg .Lend_i2

    movq $1, %r13
.Lj2:
    cmpq %r10, %r13
    jg .Lend_j2

    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax
    imulq %rsi, %rax
    addq $1, %rax
    leaq (%rcx,%rax,8), %r14   # &B[i][j][1]
    leaq (%rdx,%rax,8), %r15   # &A[i][j][1]

    movq $1, %r8
    movq %r10, %rbx
    subq $3, %rbx
.Lk2:
    cmpq %rbx, %r8
    jg .Lk2scalar

    # load B's
    vmovupd (%r14), %ymm0
    vmovupd -8(%r14), %ymm1
    vmovupd 8(%r14), %ymm2
    vmovupd -8(%r14,%r11,8), %ymm3  # B[i-1]
    vmovupd 8(%r14,%r11,8), %ymm4   # B[i+1]
    vmovupd -8(%r14,%rsi,8), %ymm5  # B[i][j-1]
    vmovupd 8(%r14,%rsi,8), %ymm6   # B[i][j+1]

    # compute all expansions using same logic as before
    # B[i][j+1] - 2 B[i][j] + B[i][j-1]
    vsubpd %ymm0, %ymm6, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7

    # B[k+1] - 2 B[k] + B[k-1]
    vsubpd %ymm0, %ymm2, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vaddpd %ymm1, %ymm8, %ymm8

    # B[i+1] - 2 B[i] + B[i-1]
    vsubpd %ymm0, %ymm4, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vaddpd %ymm3, %ymm9, %ymm9

    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vmulpd %ymm6, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r15)

    addq $8, %r14
    addq $8, %r15
    addq $4, %r8
    jmp .Lk2

.Lk2scalar:
.Lk2scalarloop:
    cmpq %r10, %r8
    jg .Lend_k2
    movsd (%r14), %xmm0
    movsd -8(%r14), %xmm1
    movsd 8(%r14), %xmm2
    movsd -8(%r14,%r11,8), %xmm3
    movsd 8(%r14,%r11,8), %xmm4
    movsd -8(%r14,%rsi,8), %xmm5
    movsd 8(%r14,%rsi,8), %xmm6

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm5, %xmm6

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm2
    addsd %xmm1, %xmm2

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    subsd %xmm7, %xmm4
    addsd %xmm3, %xmm4

    addsd %xmm6, %xmm2
    addsd %xmm4, %xmm2
    mulsd %xmm6, %xmm2
    addsd %xmm0, %xmm2

    movsd %xmm2, (%r15)

    addq $8, %r14
    addq $8, %r15
    incq %r8
    jmp .Lk2scalarloop

.Lend_k2:
    incq %r13
    jmp .Lj2

.Lend_j2:
    incq %r12
    jmp .Li2

.Lend_i2:

    decq %r9
    jmp .Ltloop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lone:  .double 1.0
.Lhalf: .double 0.5
.L125:  .double 0.125

    .text
    .size heat3d, .-heat3d

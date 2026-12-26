.globl mvt
.type mvt, @function

mvt:
    pushq %rbx
    pushq %r12

    # R12 = stride = n * 8
    leaq (,%rdi,8), %r12
    # R11 = current row pointer, starts at A
    movq %r9, %r11
    # RBX = outer loop index i = 0
    xorq %rbx, %rbx

# ------------------------------------------------------------
# Loop 1: x1 += A * y_1
# ------------------------------------------------------------
.Louter1:
    # RAX = n_vec = n & -4 (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax

    # Zero vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    # R10 = inner loop index j = 0
    xorq %r10, %r10

# Vectorized inner loop (4 doubles per iteration)
.Lvec1:
    cmpq %rax, %r10
    jge .Lhsum1

    vmovupd (%rcx,%r10,8), %ymm1        # load y_1[j]
    vmovupd (%r11,%r10,8), %ymm2        # load A[i,j]
    vmulpd %ymm2, %ymm1, %ymm1          # ymm1 = y_1 * A_row
    vaddpd %ymm1, %ymm0, %ymm0          # accumulate
    addq $4, %r10
    jmp .Lvec1

# Horizontal reduction of YMM0 -> XMM0 (sum of 4 partial sums)
.Lhsum1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         # total sum in low 64 bits of xmm0

# Scalar remainder loop
.Lscalar1:
    cmpq %rdi, %r10
    jge .Lstore1

    vmovsd (%rcx,%r10,8), %xmm1         # load y_1[j]
    vmovsd (%r11,%r10,8), %xmm2         # load A[i,j]
    vmulsd %xmm2, %xmm1, %xmm1          # multiply
    vaddsd %xmm1, %xmm0, %xmm0          # add to accumulator
    incq %r10
    jmp .Lscalar1

# Add accumulated dot product to x1[i]
.Lstore1:
    vaddsd (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rbx,8)

    # Advance to next row
    addq %r12, %r11
    incq %rbx
    cmpq %rdi, %rbx
    jl .Louter1

# ------------------------------------------------------------
# Loop 2: x2 += A^T * y_2  (implemented as row-wise rank-1 update)
# ------------------------------------------------------------
    # Reset row pointer and outer index
    movq %r9, %r11
    xorq %rbx, %rbx

.Louter2:
    movq %rdi, %rax
    andq $-4, %rax              # n_vec

    # Broadcast y_2[i] to all lanes of YMM0
    vmovsd (%r8,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    xorq %r10, %r10             # j = 0

# Vectorized inner loop: x2[j:j+3] += A[i,j:j+3] * y_2[i]
.Lvec2:
    cmpq %rax, %r10
    jge .Lscalar2

    vmovupd (%r11,%r10,8), %ymm1        # load A[i,j]
    vmulpd %ymm0, %ymm1, %ymm1          # multiply by y_2[i]
    vmovupd (%rdx,%r10,8), %ymm2        # load x2[j]
    vaddpd %ymm1, %ymm2, %ymm2          # accumulate
    vmovupd %ymm2, (%rdx,%r10,8)        # store x2[j]
    addq $4, %r10
    jmp .Lvec2

# Scalar remainder loop
.Lscalar2:
    cmpq %rdi, %r10
    jge .Lnext_row2

    vmovsd (%r11,%r10,8), %xmm1         # load A[i,j]
    vmulsd %xmm0, %xmm1, %xmm1          # multiply by y_2[i]
    vaddsd (%rdx,%r10,8), %xmm1, %xmm1  # add x2[j]
    vmovsd %xmm1, (%rdx,%r10,8)         # store x2[j]
    incq %r10
    jmp .Lscalar2

.Lnext_row2:
    addq %r12, %r11
    incq %rbx
    cmpq %rdi, %rbx
    jl .Louter2

# ------------------------------------------------------------
    popq %r12
    popq %rbx
    ret

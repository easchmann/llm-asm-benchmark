.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   A: n x m row-major, s,p length m, q,r length n
#   Computes:
#     for i=0..m-1: s[i]=0
#     for i=0..n-1:
#       q[i]=0
#       for j=0..m-1:
#         s[j] += r[i]*A[i*m+j]
#         q[i] += A[i*m+j]*p[j]
#
# Uses AVX2 (YMM) for vector 4-double chunks, scalar tail for remainder.

bicg:
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved locations
    movq %rdi, %r12       # m
    movq %rsi, %r13       # n
    movq %rdx, %r14       # A
    movq %rcx, %r15       # s
    # r8 = q, r9 = p remain in their argument registers
    movq 16(%rbp), %rbx   # r

    # -----------------------------------------------------------------
    # Zero the s array (length m)
    # -----------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0       # zero vector
    xorl %ecx, %ecx                  # j = 0

.Lzero_loop:
    cmpq %rcx, %r12                  # compare m and j (m - j)
    jle .Lzero_done                  # if m <= j, done

    leaq 4(%rcx), %rdx
    cmpq %rdx, %r12                  # if m < j+4, handle scalar
    jl .Lzero_scalar

    # vector store 4 zeros
    vmovupd %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_loop

.Lzero_scalar:
    vmovsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp .Lzero_loop

.Lzero_done:
    # -----------------------------------------------------------------
    # Main row loop: i = 0 .. n-1
    # -----------------------------------------------------------------
    xorl %r11d, %r11d                # i = 0

.Lrow_loop:
    cmpq %r11, %r13                  # compare n and i (n - i)
    jle .Ldone                       # if n <= i, done

    # Load r_i and broadcast to all lanes of ymm0
    vmovsd (%rbx,%r11,8), %xmm0      # xmm0 = r[i]
    vbroadcastsd %xmm0, %ymm0        # ymm0 = r[i] replicated (4 doubles)

    # Compute row pointer = A + i*m*8
    movq %r11, %rax
    imulq %r12, %rax                 # rax = i*m
    leaq (%r14,%rax,8), %rsi         # rsi = row_ptr

    # Initialize accumulators
    vxorpd %xmm1, %xmm1, %xmm1       # scalar q accumulator (tail)
    vxorpd %ymm2, %ymm2, %ymm2       # vector q accumulator (4-lane)

    # Inner loop: j = 0 .. m-1
    xorl %ecx, %ecx                  # j = 0

.Linner_loop:
    cmpq %rcx, %r12                  # m - j
    jle .Linner_end                  # if m <= j, exit inner loop

    leaq 4(%rcx), %rdx
    cmpq %rdx, %r12                  # m - (j+4)
    jl .Linner_tail                  # fewer than 4 left, tail

    # Vector chunk of 4 doubles
    vmovupd (%rsi,%rcx,8), %ymm3     # A_row[j]
    vmovupd (%r9,%rcx,8), %ymm4      # p[j]
    vmovupd (%r15,%rcx,8), %ymm5     # s[j]

    vmulpd %ymm3, %ymm4, %ymm6       # ymm6 = A * p
    vaddpd %ymm2, %ymm6, %ymm2       # ymm2 += A * p

    vmulpd %ymm3, %ymm0, %ymm7       # ymm7 = A * r_i
    vaddpd %ymm5, %ymm7, %ymm5       # s[j] += r_i*A
    vmovupd %ymm5, (%r15,%rcx,8)     # store s[j]

    addq $4, %rcx
    jmp .Linner_loop

.Linner_tail:
    # Scalar tail (0..3 elements)
    vmovsd (%rsi,%rcx,8), %xmm3      # a = A_row[j]
    vmovsd (%r9,%rcx,8), %xmm4       # p_j = p[j]
    vmovsd (%r15,%rcx,8), %xmm5      # s_j = s[j]

    vmulsd %xmm3, %xmm4, %xmm6       # xmm6 = a * p_j
    vaddsd %xmm1, %xmm6, %xmm1       # q_acc += a * p_j

    vmulsd %xmm3, %xmm0, %xmm7       # xmm7 = r_i * a
    vaddsd %xmm5, %xmm7, %xmm5       # s_j += r_i * a
    vmovsd %xmm5, (%r15,%rcx,8)      # store s_j

    incq %rcx
    cmpq %r12, %rcx
    jl .Linner_tail

.Linner_end:
    # Reduce ymm2 (4 partial dot products) to a scalar, add to xmm1
    vextractf128 $0, %ymm2, %xmm3    # low 128 bits
    vextractf128 $1, %ymm2, %xmm4    # high 128 bits
    vaddpd %xmm3, %xmm4, %xmm3       # element-wise sum
    vhaddpd %xmm3, %xmm3, %xmm3      # horizontal sum -> low lane
    vaddsd %xmm1, %xmm3, %xmm1       # q[i] = q_acc + reduction

    vmovsd %xmm1, (%r8,%r11,8)       # store q[i]

    incq %r11
    jmp .Lrow_loop

.Ldone:
    vzeroupper                       # clear AVX state for legacy SSE

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits

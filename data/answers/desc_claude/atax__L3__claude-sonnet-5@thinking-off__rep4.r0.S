# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# tmp = A * x        (m elements)
# y   = A^T * tmp     (n elements)
#
# arguments (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

.globl atax
.text
.type atax,@function
atax:
    # Save args into stable registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # x
    movq %r8,  %rbx        # y
    movq %r9,  %rbp        # tmp

    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    push %rbp

    # ---- Step 1: zero y[0..n-1] ----
    xorq %rax, %rax
.zero_y_loop:
    cmpq %r13, %rax
    jge .zero_y_done
    movq $0, (%rbx,%rax,8)
    incq %rax
    jmp .zero_y_loop
.zero_y_done:

    # ---- Step 2: for each row i in [0, m):
    #     tmp[i] = dot(A[i,:], x[:])
    #     y[j] += A[i,j] * tmp[i]  for all j
    xorq %r8, %r8            # r8 = i, row index
.row_loop:
    cmpq %r12, %r8
    jge .row_loop_done

    # row_ptr = A + i*n (elements) -> compute address
    movq %r8, %rax
    imulq %r13, %rax          # rax = i*n
    leaq (%r14,%rax,8), %r9   # r9 = &A[i*n]  (row pointer)

    # --- compute dot product tmp[i] = sum_j A[i,j]*x[j] ---
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq %rcx, %rcx             # j = 0

    movq %r13, %rdx
    andq $-4, %rdx               # rdx = n rounded down to multiple of 4

.dot_vec_loop:
    cmpq %rdx, %rcx
    jge .dot_vec_done
    vmovupd (%r9,%rcx,8), %ymm1      # A[i, j..j+3]
    vmovupd (%r15,%rcx,8), %ymm2     # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $4, %rcx
    jmp .dot_vec_loop
.dot_vec_done:

    # horizontal sum of ymm0 into xmm3 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm3, %xmm3
    vmovapd %xmm0, %xmm3

    # scalar tail
.dot_scalar_loop:
    cmpq %r13, %rcx
    jge .dot_scalar_done
    vmovsd (%r9,%rcx,8), %xmm1
    vmovsd (%r15,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rcx
    jmp .dot_scalar_loop
.dot_scalar_done:

    # store tmp[i]
    vmovsd %xmm3, (%rbp,%r8,8)

    # broadcast tmp[i] into ymm4 for vectorized accumulation into y
    vmovddup %xmm3, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

    # --- accumulate y[j] += A[i,j] * tmp[i] for all j ---
    xorq %rcx, %rcx
.y_vec_loop:
    cmpq %rdx, %rcx
    jge .y_vec_done
    vmovupd (%r9,%rcx,8), %ymm1      # A[i, j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm2     # y[j..j+3]
    vfmadd231pd %ymm4, %ymm1, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp .y_vec_loop
.y_vec_done:

.y_scalar_loop:
    cmpq %r13, %rcx
    jge .y_scalar_done
    vmovsd (%r9,%rcx,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rbx,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbx,%rcx,8)
    incq %rcx
    jmp .y_scalar_loop
.y_scalar_done:

    incq %r8
    jmp .row_loop

.row_loop_done:

    pop %rbp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12

    vzeroupper
    ret

.size atax, . - atax

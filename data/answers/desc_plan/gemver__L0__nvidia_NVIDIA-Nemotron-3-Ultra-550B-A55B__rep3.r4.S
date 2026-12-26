.code64
.text
.globl gemver
.type gemver, @function

gemver:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r15

    # Argument mapping (System V AMD64):
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    # Stack arguments (after pushes: rbp+48 = w, rbp+56 = x, rbp+64 = y, rbp+72 = z)
    movq    %rdi, %r12            # R12 = n (loop bound)
    movq    56(%rbp), %r15        # R15 = x (used in phases 2,3,4)
    leaq    (,%r12,8), %r11       # R11 = n8 = n * 8 (byte stride of a full row)  <-- FIXED
    movq    %r12, %rbx
    andq    $-4, %rbx             # RBX = n_vec = n & ~3 (largest multiple of 4 <= n)
    vmovapd %xmm0, %xmm6          # XMM6 = alpha (saved for phase 4)
    vmovapd %xmm1, %xmm7          # XMM7 = beta  (saved for phase 2)

    # -------------------------------------------------------------------------
    # Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]   (rank-2 update)
    # RSI=A, RDX=u1, RCX=v1, R8=u2, R9=v2
    # R10 = current row of A (A + i*n8)
    # RDI = i, RAX = j
    # -------------------------------------------------------------------------
    xorq    %rdi, %rdi            # i = 0
    movq    %rsi, %r10            # A_row = A
.phase1_outer:
    # Broadcast u1[i] and u2[i] to full YMM registers
    vmovsd  (%rdx,%rdi,8), %xmm2  # u1[i]
    vmovsd  (%r8,%rdi,8), %xmm3   # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    xorq    %rax, %rax            # j = 0
    testq   %rbx, %rbx
    je      .phase1_scalar_loop

.phase1_inner_vec:
    vmovupd (%rcx,%rax,8), %ymm0     # v1[j:j+3]
    vmovupd (%r9,%rax,8), %ymm1      # v2[j:j+3]
    vmulpd  %ymm2, %ymm0, %ymm0      # u1[i]*v1
    vmulpd  %ymm3, %ymm1, %ymm1      # u2[i]*v2
    vaddpd  %ymm1, %ymm0, %ymm0      # u1*v1 + u2*v2
    vmovupd (%r10,%rax,8), %ymm1     # load A[i,j:j+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rax,8)     # store
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .phase1_inner_vec

.phase1_scalar_loop:
    cmpq    %r12, %rax
    jge     .phase1_outer_next
    vmovsd  (%rcx,%rax,8), %xmm0     # v1[j]
    vmovsd  (%r9,%rax,8), %xmm1      # v2[j]
    vmulsd  %xmm2, %xmm0, %xmm0      # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm1, %xmm1      # u2[i]*v2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r10,%rax,8), %xmm1     # A[i,j]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rax,8)
    incq    %rax
    jmp     .phase1_scalar_loop

.phase1_outer_next:
    addq    %r11, %r10            # A_row += n8 (advance to next row)
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .phase1_outer

    # -------------------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j,i] * y[j]   (x += beta * A^T * y)
    # RSI = A, R15 = x, R10 = y (from stack)
    # RDI = j, RAX = i
    # YMM4 = broadcast beta, YMM5 = broadcast(beta * y[j])
    # We'll use R13 for current row of A (A + j*n8)
    # -------------------------------------------------------------------------
    vbroadcastsd %xmm7, %ymm4         # YMM4 = beta (all lanes)
    movq    64(%rbp), %r10            # R10 = y
    xorq    %rdi, %rdi                # j = 0
    movq    %rsi, %r13                # A_row = A
.phase2_outer:
    vmovsd  (%r10,%rdi,8), %xmm0      # y[j]
    vbroadcastsd %xmm0, %ymm5         # broadcast y[j]
    vmulpd  %ymm4, %ymm5, %ymm5       # YMM5 = beta * y[j] (all lanes)

    xorq    %rax, %rax                # i = 0
    testq   %rbx, %rbx
    je      .phase2_scalar_loop

.phase2_inner_vec:
    vmovupd (%r13,%rax,8), %ymm0      # A[j, i:i+3] (contiguous in row j)
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd (%r15,%rax,8), %ymm1      # x[i:i+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .phase2_inner_vec

.phase2_scalar_loop:
    cmpq    %r12, %rax
    jge     .phase2_outer_next
    vmovsd  (%r13,%rax,8), %xmm0      # A[j,i]
    vmulsd  %xmm5, %xmm0, %xmm0       # scale * A[j,i] (xmm5 low = scale)
    vaddsd  (%r15,%rax,8), %xmm0, %xmm1 # x[i] + ...
    vmovsd  %xmm1, (%r15,%rax,8)
    incq    %rax
    jmp     .phase2_scalar_loop

.phase2_outer_next:
    addq    %r11, %r13            # A_row += n8
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .phase2_outer

    # -------------------------------------------------------------------------
    # Phase 3: x[i] += z[i]   (vector addition)
    # R15 = x, R10 = z (from stack)
    # RAX = i
    # -------------------------------------------------------------------------
    movq    72(%rbp), %r10           # R10 = z
    xorq    %rax, %rax
    testq   %rbx, %rbx
    je      .phase3_scalar_loop

.phase3_inner_vec:
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%r10,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .phase3_inner_vec

.phase3_scalar_loop:
    cmpq    %r12, %rax
    jge     .phase3_done
    vmovsd  (%r15,%rax,8), %xmm0
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .phase3_scalar_loop

.phase3_done:

    # -------------------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i,j] * x[j]   (w += alpha * A * x)
    # RSI = A, R15 = x, R10 = w (from stack), XMM6 = alpha
    # RDI = i, RAX = j
    # YMM0 = vector accumulator (4 partial sums), XMM3 = scalar accumulator
    # We'll use R13 for current row of A (A + i*n8)
    # -------------------------------------------------------------------------
    movq    48(%rbp), %r10           # R10 = w
    xorq    %rdi, %rdi                # i = 0
    movq    %rsi, %r13                # A_row = A
.phase4_outer:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar accumulator = 0

    xorq    %rax, %rax                # j = 0
    testq   %rbx, %rbx
    je      .phase4_scalar_loop

.phase4_inner_vec:
    vmovupd (%r13,%rax,8), %ymm1      # A[i, j:j+3]
    vmovupd (%r15,%rax,8), %ymm2      # x[j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .phase4_inner_vec

.phase4_scalar_loop:
    cmpq    %r12, %rax
    jge     .phase4_reduce
    vmovsd  (%r13,%rax,8), %xmm0      # A[i,j]
    vmulsd  (%r15,%rax,8), %xmm0, %xmm0 # * x[j]
    vaddsd  %xmm0, %xmm3, %xmm3
    incq    %rax
    jmp     .phase4_scalar_loop

.phase4_reduce:
    # Horizontal sum of 4 partial sums in YMM0
    vhaddpd %ymm0, %ymm0, %ymm0       # pairwise add in each 128-bit lane -> [s0+s1, s2+s3, s0+s1, s2+s3]
    vhaddpd %xmm0, %xmm0, %xmm0       # add the two doubles in low lane -> [sum, sum]
    vaddsd  %xmm3, %xmm0, %xmm0       # add scalar remainder
    vmulsd  %xmm6, %xmm0, %xmm0       # multiply by alpha
    vaddsd  (%r10,%rdi,8), %xmm0, %xmm0 # w[i] += ...
    vmovsd  %xmm0, (%r10,%rdi,8)

    addq    %r11, %r13            # A_row += n8
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .phase4_outer

    # -------------------------------------------------------------------------
    # Epilogue
    # -------------------------------------------------------------------------
    popq    %r15
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

.size gemver, .-gemver

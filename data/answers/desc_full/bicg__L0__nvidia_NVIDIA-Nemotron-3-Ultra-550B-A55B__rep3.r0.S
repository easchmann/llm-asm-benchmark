.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before any pushes
    movq    8(%rsp), %r10          # r10 = r

    # Save callee-saved registers we will use
    pushq   %rbx                   # rbx will hold stride (m*8)
    pushq   %r12                   # r12 will hold m4 (m rounded down to multiple of 4)

    # Register assignment:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # rbx = stride (m*8)
    # r12 = m4 (m & ~3)
    # r11 = i (outer loop index)
    # rax = row_ptr (current row of A)
    # rdx = j (inner loop index)

    # Compute stride = m * 8
    leaq    (,%rdi,8), %rbx        # rbx = m * 8

    # Compute m4 = m & ~3 (number of elements processed in vector loop)
    movq    %rdi, %r12
    andq    $-4, %r12              # r12 = m4

    # Initialize row_ptr = A
    movq    %rdx, %rax             # rax = A

    # Zero out s array (size m)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    movq    %rcx, %rdx             # rdx = s pointer
    xorq    %r11, %r11             # r11 = 0 (counter for zeroing)
.zero_vec_loop:
    cmpq    %r12, %r11
    jge     .zero_scalar_loop
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $4, %r11
    jmp     .zero_vec_loop
.zero_scalar_loop:
    cmpq    %rdi, %r11
    jge     .zero_done
    movq    $0, (%rdx)
    addq    $8, %rdx
    incq    %r11
    jmp     .zero_scalar_loop
.zero_done:

    # Outer loop over rows i = 0..n-1
    xorq    %r11, %r11             # i = 0
.outer_loop:
    # Initialize q[i] accumulator (ymm0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Load r[i] and broadcast to ymm1
    vmovsd  (%r10, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1      # ymm1 = r[i] replicated

    # Inner vector loop over j = 0..m4-1 step 4
    xorq    %rdx, %rdx             # j = 0
.inner_vec_loop:
    cmpq    %r12, %rdx
    jge     .inner_scalar_loop

    # Load A[i][j:j+3] (4 doubles)
    vmovupd (%rax, %rdx, 8), %ymm2
    # Load p[j:j+3]
    vmovupd (%r9, %rdx, 8), %ymm3

    # q accumulator: ymm0 += A * p
    vmulpd  %ymm2, %ymm3, %ymm4    # ymm4 = A * p
    vaddpd  %ymm4, %ymm0, %ymm0    # ymm0 += ymm4

    # s update: s[j:j+3] += r[i] * A
    vmovupd (%rcx, %rdx, 8), %ymm4 # load s
    vmulpd  %ymm1, %ymm2, %ymm5    # ymm5 = r[i] * A
    vaddpd  %ymm5, %ymm4, %ymm4    # ymm4 += ymm5
    vmovupd %ymm4, (%rcx, %rdx, 8) # store s

    addq    $4, %rdx
    jmp     .inner_vec_loop

.inner_scalar_loop:
    # Scalar remainder for j = m4 .. m-1
    cmpq    %rdi, %rdx
    jge     .inner_done

    vmovsd  (%rax, %rdx, 8), %xmm2     # A[i][j]
    vmovsd  (%r9, %rdx, 8), %xmm3      # p[j]

    # q accumulator (scalar, add to low lane of ymm0)
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    # s update
    vmovsd  (%rcx, %rdx, 8), %xmm4     # s[j]
    vmulsd  %xmm1, %xmm2, %xmm5        # r[i] * A
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx, %rdx, 8)     # store s[j]

    incq    %rdx
    jmp     .inner_scalar_loop

.inner_done:
    # Horizontal sum of ymm0 to get q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8, %r11, 8)      # store q[i]

    # Next row
    incq    %r11
    addq    %rbx, %rax                 # row_ptr += stride
    cmpq    %rsi, %r11
    jl      .outer_loop

    # Restore callee-saved registers and return
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg

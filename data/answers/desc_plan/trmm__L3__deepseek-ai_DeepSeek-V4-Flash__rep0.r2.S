    .text
    .globl trmm
trmm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha in xmm6 (callee-saved SSE register)
    movsd %xmm0, %xmm6

    # Save m, n
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n

    # Outer loop over columns j = 0..n-1
    xorq %r14, %r14          # j = 0
.Lcol_loop:
    cmpq %r13, %r14
    jge .Ldone

    # Inner loop over rows i = m-1 down to 0
    movq %r12, %r8
    decq %r8                 # i = m-1
.Lrow_loop:
    cmpq $0, %r8
    jl .Lnext_col

    # Compute &B[i][j] into rbx
    movq %r8, %rax
    imulq %r13, %rax         # i * n
    addq %r14, %rax          # i * n + j
    leaq (%rcx,%rax,8), %rbx # rbx = &B[i][j]

    # Load original B[i][j] into xmm1 (scalar accumulator)
    movsd (%rbx), %xmm1

    # k = i + 1
    movq %r8, %r9
    incq %r9

    # If k >= m, there are no off-diagonal terms -> just scale
    cmpq %r12, %r9
    jge .Lscale_only

    # Set up pointer for A[k][i] starting at k=i+1:
    # pA = A + ((i+1)*m + i) * 8
    movq %r8, %rax
    incq %rax                # i+1
    imulq %r12, %rax         # (i+1)*m
    addq %r8, %rax           # (i+1)*m + i
    leaq (%rdx,%rax,8), %r10 # r10 = pA

    # Set up pointer for B[k][j] starting at k=i+1:
    # pB = B + ((i+1)*n + j) * 8
    movq %r9, %rax
    imulq %r13, %rax         # (i+1)*n
    addq %r14, %rax          # (i+1)*n + j
    leaq (%rcx,%rax,8), %r11 # r11 = pB

    # Initialize vector accumulator ymm15 = 0
    vxorpd %ymm15, %ymm15, %ymm15

    # remaining = m - k
    movq %r12, %rbp
    subq %r9, %rbp
    cmpq $4, %rbp
    jl .Lscalar_rem

    # AVX vector loop: process 4 doubles at a time
.Lvec_loop:
    vmovupd (%r10), %ymm2    # 4 A[k][i] values
    vmovupd (%r11), %ymm3    # 4 B[k][j] values
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm15, %ymm15

    # Advance pointers
    addq $32, %r10           # pA += 4*8 bytes
    movq %r13, %rax
    shlq $5, %rax            # 32*n bytes
    addq %rax, %r11          # pB += 32*n bytes

    addq $4, %r9
    movq %r12, %rbp
    subq %r9, %rbp
    cmpq $4, %rbp
    jge .Lvec_loop

.Lscalar_rem:
    # Scalar remainder: process remaining 0..3 elements
    cmpq %r12, %r9
    jge .Lreduce

.Lscalar_loop:
    movsd (%r10), %xmm2      # A[k][i]
    movsd (%r11), %xmm3      # B[k][j]
    mulsd %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    incq %r9
    addq $8, %r10
    movq %r13, %rax
    shlq $3, %rax            # 8*n bytes
    addq %rax, %r11
    cmpq %r12, %r9
    jl .Lscalar_loop

.Lreduce:
    # Reduce vector accumulator ymm15 to scalar
    vextractf128 $1, %ymm15, %xmm2
    vaddpd %xmm2, %xmm15, %xmm15
    vhaddpd %xmm15, %xmm15, %xmm15

    # Add vector sum to scalar accumulator
    vaddsd %xmm15, %xmm1, %xmm1

.Lscale_only:
    # Multiply by alpha and store back to B[i][j]
    vmulsd %xmm6, %xmm1, %xmm1
    movsd %xmm1, (%rbx)

    # Next row (decrement)
    decq %r8
    jmp .Lrow_loop

.Lnext_col:
    # Next column
    incq %r14
    jmp .Lcol_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

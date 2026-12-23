    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V x86-64 calling convention:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Save alpha and beta since we'll clobber xmm registers
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp          # space for alpha (16 bytes) + beta (16 bytes)

    movsd %xmm0, -8(%rbp)   # alpha
    movsd %xmm1, -24(%rbp)  # beta

    # Set up registers
    movq %rdi, %r10       # n
    movq %rsi, %r11       # A base pointer
    movq %rdx, %r12       # B base pointer
    movq %rcx, %r13       # tmp
    movq %r8,  %r14       # x
    movq %r9,  %r15       # y

    # Precompute n & -4 for the vector loop bound
    movq %r10, %rax
    andq $-4, %rax
    movq %rax, %r13        # Hmm, I'll use a different register. Let me use r13 for the vec_bound
    # Actually let me restructure to avoid overwriting tmp pointer
    movq %rcx, %r13       # tmp (restore)
    movq %r10, %rax
    andq $-4, %rax
    movq %rax, %r13        # No, r13 is tmp. Let me use a different approach.
    # I'll store vec_bound on stack or use a different register.
    # Let me use %r12 for B_row and %r13 for tmp, and store vec_bound separately.
    # Actually, I'll just recompute or store it. Let me use the stack.
    movq %r10, %rax
    andq $-4, %rax
    movq %rax, -32(%rbp)   # store vec_bound

    # Outer loop over rows
    xorl %ecx, %ecx        # i = 0

.Lrow_loop:
    # For row i, compute row_offset = i * n * 8
    movq %r10, %rax
    imulq %rcx, %rax       # rax = n * i
    leaq (, %rax, 8), %rax # rax = n * i * 8

    leaq (%r11, %rax), %rbx  # rbx = A + row_offset (A row pointer)
    leaq (%r12, %rax), %r12  # r12 = B + row_offset (B row pointer)

    # Clear accumulators
    vpxor %ymm2, %ymm2, %ymm2   # ymm2 = A sum
    vpxor %ymm3, %ymm3, %ymm3   # ymm3 = B sum

    # Vector portion: j from 0 to (n & ~3), step 4
    xorl %r8d, %r8d      # j = 0
    movq -32(%rbp), %rax  # rax = n & ~3

.Lvec_loop:
    cmpq %rax, %r8
    jge .Lvec_done

    # Load x[j..j+3] into ymm4
    vmovupd (%r14, %r8, 8), %ymm4

    # Load A row[j..j+3]
    vmovupd (%rbx, %r8, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Load B row[j..j+3]
    vmovupd (%r12, %r8, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r8
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2

    # Now reduce xmm2: add upper 64 to lower 64
    movhlps %xmm2, %xmm2
    vaddpd %xmm2, %xmm2, %xmm2
    # Now xmm2 low = sum of all 4

    # Reduce ymm3 to scalar sum
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    movhlps %xmm3, %xmm3
    vaddpd %xmm3, %xmm3, %xmm3
    # Now xmm3 low = sum of all 4

    # Scalar portion: j from (n & ~3) to n-1
    movq -32(%rbp), %rax  # rax = n & ~3

.Lscalar_loop:
    cmpq %r10, %rax
    jge .Lscalar_done

    # offset = rax * 8
    leaq (%r14, %rax, 8), %r8    # r8 = x + rax*8
    leaq (%rbx, %rax, 8), %r9    # r9 = A_row + rax*8
    leaq (%r12, %rax, 8), %r10   # r10 = B_row + rax*8

    # A[i][j] * x[j]
    vmovsd (%r9), %xmm4
    vmovsd (%r8), %xmm5
    vmulpd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    # B[i][j] * x[j]
    vmovsd (%r10), %xmm4
    vmovsd (%r8), %xmm5
    vmulpd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    addq $1, %rax
    jmp .Lscalar_loop

.Lscalar_done:
    # xmm2 = A sum, xmm3 = B sum
    # tmp[i] = xmm2
    leaq (%r13, %rcx, 8), %r8
    movsd %xmm2, (%r8)

    # y[i] = alpha * xmm2 + beta * xmm3
    # Load alpha and beta from stack
    movsd -8(%rbp),  %xmm4     # alpha
    movsd -24(%rbp), %xmm5     # beta

    vmulpd %xmm4, %xmm2, %xmm4   # alpha * A_sum
    vmulpd %xmm5, %xmm3, %xmm5   # beta * B_sum
    vaddpd %xmm5, %xmm4, %xmm4   # result

    leaq (%r15, %rcx, 8), %r8
    movsd %xmm4, (%r8)

    # Next row
    incq %rcx
    cmpq %r10, %rcx
    jl .Lrow_loop

    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack, "", @progbits

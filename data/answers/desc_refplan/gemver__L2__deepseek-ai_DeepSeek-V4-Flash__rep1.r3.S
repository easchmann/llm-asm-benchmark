.section .text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save arguments in callee-saved registers
    movq %rdi, %r13       # n
    movq %rsi, %r14       # A
    movq %rdx, %rbx       # u1
    movq %rcx, %rbp       # v1
    movq %r8, %r15        # u2
    movq %r9, %r12        # v2

    # Load stack arguments: after 6 pushes + 8 sub = 56 bytes, so offsets:
    # w at 64(%rsp), x at 72(%rsp), y at 80(%rsp), z at 88(%rsp)
    movq 64(%rsp), %r10   # w
    movq 72(%rsp), %r11   # x
    movq 80(%rsp), %rsi   # y
    movq 88(%rsp), %rdi   # z

    # Save alpha and beta
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %rax, %rax        # row index i
.L1_row:
    cmpq %r13, %rax
    jge .L2               # done with step 1

    # Compute row pointer: A + i*n
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r14,%rcx,8), %r8

    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%rbx,%rax,8), %ymm2   # u1[i]
    vbroadcastsd (%r15,%rax,8), %ymm3   # u2[i]

    # Process columns in blocks of 4
    xorq %rcx, %rcx        # column index j
.L1_inner:
    cmpq %r13, %rcx
    jge .L1_next_row

    # Check if we have at least 4 columns remaining
    movq %r13, %rdx
    subq %rcx, %rdx
    cmpq $4, %rdx
    jl .L1_scalar

    # Vector part: process 4 columns
    vmovupd (%rbp,%rcx,8), %ymm4    # v1[j:j+3]
    vmovupd (%r12,%rcx,8), %ymm5    # v2[j:j+3]
    vmovupd (%r8,%rcx,8), %ymm6     # A[i][j:j+3]
    vmulpd %ymm2, %ymm4, %ymm4      # u1[i]*v1[j:j+3]
    vaddpd %ymm4, %ymm6, %ymm6      # A[i][j:j+3] + u1[i]*v1[j:j+3]
    vmulpd %ymm3, %ymm5, %ymm5      # u2[i]*v2[j:j+3]
    vaddpd %ymm5, %ymm6, %ymm6      # + u2[i]*v2[j:j+3]
    vmovupd %ymm6, (%r8,%rcx,8)     # store back
    addq $4, %rcx
    jmp .L1_inner

.L1_scalar:
    # Scalar tail
    movsd (%rbp,%rcx,8), %xmm0
    mulsd %xmm2, %xmm0
    movsd (%r8,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd (%r12,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jl .L1_scalar

.L1_next_row:
    incq %rax
    jmp .L1_row

    # Step 2: x += beta * A^T * y
.L2:
    xorq %rcx, %rcx        # column index c
.L2_col:
    cmpq %r13, %rcx
    jge .L3               # done with step 2

    xorpd %xmm0, %xmm0    # sum for this column
    xorq %rdx, %rdx        # row index r

.L2_row:
    cmpq %r13, %rdx
    jge .L2_col_done

    # Load y[r]
    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm9, %xmm1    # beta*y[r]

    # Compute A[r][c] = A[r*n + c]
    movq %rdx, %rax
    imulq %r13, %rax
    # Use base+index: A + (r*n + c)*8
    movsd (%r14,%rax,8), %xmm2   # A[r*n] - we need to add c*8 separately
    addq %rcx, %rax
    movsd (%r14,%rax,8), %xmm2   # A[r*n + c]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L2_row

.L2_col_done:
    # x[c] += sum
    movsd (%r11,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rcx,8)
    incq %rcx
    jmp .L2_col

    # Step 3: x += z
.L3:
    xorq %rax, %rax
.L3_loop:
    cmpq %r13, %rax
    jge .L4

    movsd (%rdi,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)
    incq %rax
    jmp .L3_loop

    # Step 4: w += alpha * A * x
.L4:
    xorq %rax, %rax        # row index i
.L4_row:
    cmpq %r13, %rax
    jge .done

    # Compute row pointer: A + i*n
    movq %rax, %rcx
    imulq %r13, %rcx
    leaq (%r14,%rcx,8), %r8

    xorpd %xmm0, %xmm0    # dot product sum
    xorq %rcx, %rcx        # column index j

.L4_inner:
    cmpq %r13, %rcx
    jge .L4_row_done

    movsd (%r8,%rcx,8), %xmm1   # A[i][j]
    movsd (%r11,%rcx,8), %xmm2   # x[j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rcx
    jmp .L4_inner

.L4_row_done:
    # w[i] += alpha * dot
    mulsd %xmm8, %xmm0
    movsd (%r10,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%rax,8)
    incq %rax
    jmp .L4_row

.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver

    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Stack layout after pushes (40 bytes) + return addr:
    # 48(%rsp) = w, 56(%rsp) = x, 64(%rsp) = y, 72(%rsp) = z
    
    # Load pointer arguments from stack
    movq 48(%rsp), %r10       # w
    movq 56(%rsp), %r11       # x
    movq 64(%rsp), %rbx       # y
    movq 72(%rsp), %r12       # z
    
    # Save original argument registers we need later
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # alpha in xmm0, beta in xmm1
    # We need to preserve rdi (n), rsi (A), rdx (u1), r8 (u2), r9 (v2)
    # rcx (v1) we'll move to a safe register
    movq %rcx, %r13           # r13 = v1
    
    # Save alpha and beta in callee-saved XMM? Actually just use them directly
    # Since we can use xmm0 for alpha and xmm1 for beta throughout
    
    # Compute n & -4 for vector loop
    movq %rdi, %r14
    andq $-4, %r14            # r14 = n rounded down to multiple of 4
    
    # === Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===
    xorl %eax, %eax           # i = 0
.L1_row:
    cmpq %rdi, %rax
    jge .L1_done
    
    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%rdx,%rax,8), %ymm2    # ymm2 = u1[i]
    vbroadcastsd (%r8,%rax,8), %ymm3     # ymm3 = u2[i]
    
    # Compute row pointer: A + i*n
    movq %rax, %r15
    imulq %rdi, %r15
    leaq (%rsi,%r15,8), %r15              # r15 = A + i*n*8
    
    # Column loop
    xorl %ecx, %ecx           # j = 0
.L1_col_vec:
    cmpq %r14, %rcx
    jge .L1_col_tail
    
    # Process columns j, j+1, j+2, j+3
    vmovupd (%r13,%rcx,8), %ymm4         # v1[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm5          # v2[j..j+3]
    vmovupd (%r15,%rcx,8), %ymm6         # A[i][j..j+3]
    
    vmulpd %ymm4, %ymm2, %ymm4           # u1[i]*v1[j..]
    vmulpd %ymm5, %ymm3, %ymm5           # u2[i]*v2[j..]
    vaddpd %ymm5, %ymm4, %ymm4           # u1[i]*v1[j..] + u2[i]*v2[j..]
    vaddpd %ymm4, %ymm6, %ymm6           # A[i][j..] + sum
    
    vmovupd %ymm6, (%r15,%rcx,8)         # store back
    
    addq $4, %rcx
    jmp .L1_col_vec
    
.L1_col_tail:
    # Scalar tail for remaining columns
    cmpq %rdi, %rcx
    jge .L1_next_row
.L1_col_tail_loop:
    movsd (%r13,%rcx,8), %xmm4           # v1[j]
    movsd (%r9,%rcx,8), %xmm5            # v2[j]
    movsd (%r15,%rcx,8), %xmm6           # A[i][j]
    
    vfmadd231sd %xmm4, %xmm2, %xmm6      # A[i][j] += u1[i]*v1[j]
    vfmadd231sd %xmm5, %xmm3, %xmm6      # A[i][j] += u2[i]*v2[j]
    
    movsd %xmm6, (%r15,%rcx,8)           # store back
    
    incq %rcx
    cmpq %rdi, %rcx
    jl .L1_col_tail_loop
    
.L1_next_row:
    incq %rax
    jmp .L1_row
    
.L1_done:

    # === Loop 2: x[c] += beta * sum_j A[j][c] * y[j] ===
    # For each row j of A, accumulate: x[c] += beta*y[j] * A[j][c]
    
    # Broadcast beta to ymm9
    vbroadcastsd %xmm1, %ymm9
    
    # Initialize x to zero? No, x has input values, we add to them
    # We'll just accumulate into x directly
    
    xorl %eax, %eax           # j = 0 (row index)
.L2_row:
    cmpq %rdi, %rax
    jge .L2_done
    
    # beta * y[j] broadcast to ymm2
    vbroadcastsd (%rbx,%rax,8), %ymm2
    vmulpd %ymm9, %ymm2, %ymm2           # ymm2 = beta*y[j]
    
    # Row pointer: A + j*n
    movq %rax, %r15
    imulq %rdi, %r15
    leaq (%rsi,%r15,8), %r15
    
    # Update x[0..n-1] += beta*y[j] * A[j][0..n-1]
    xorl %ecx, %ecx           # c = 0
.L2_col_vec:
    cmpq %r14, %rcx
    jge .L2_col_tail
    
    vmovupd (%r15,%rcx,8), %ymm3         # A[j][c..c+3]
    vmovupd (%r11,%rcx,8), %ymm4         # x[c..c+3]
    vmulpd %ymm2, %ymm3, %ymm3           # beta*y[j]*A[j][c..]
    vaddpd %ymm3, %ymm4, %ymm4           # x[c..] + product
    vmovupd %ymm4, (%r11,%rcx,8)         # store back
    
    addq $4, %rcx
    jmp .L2_col_vec
    
.L2_col_tail:
    cmpq %rdi, %rcx
    jge .L2_next_row
.L2_col_tail_loop:
    movsd (%r15,%rcx,8), %xmm3           # A[j][c]
    movsd (%r11,%rcx,8), %xmm4           # x[c]
    vfmadd231sd %xmm3, %xmm2, %xmm4      # x[c] += beta*y[j]*A[j][c]
    movsd %xmm4, (%r11,%rcx,8)           # store back
    incq %rcx
    cmpq %rdi, %rcx
    jl .L2_col_tail_loop
    
.L2_next_row:
    incq %rax
    jmp .L2_row
    
.L2_done:

    # === Loop 3: x[i] += z[i] ===
    xorl %eax, %eax
.L3_vec:
    cmpq %r14, %rax
    jge .L3_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq $4, %rax
    jmp .L3_vec
.L3_tail:
    cmpq %rdi, %rax
    jge .L3_done
.L3_tail_loop:
    movsd (%r11,%rax,8), %xmm2
    movsd (%r12,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .L3_tail_loop
.L3_done:

    # === Loop 4: w[i] += alpha * dot(A[i], x) ===
    vbroadcastsd %xmm0, %ymm8            # alpha broadcast
    
    xorl %eax, %eax           # i = 0
.L4_row:
    cmpq %rdi, %rax
    jge .L4_done
    
    # Row pointer: A + i*n
    movq %rax, %r15
    imulq %rdi, %r15
    leaq (%rsi,%r15,8), %r15
    
    # Compute dot product of row with x (vector part)
    vxorpd %ymm10, %ymm10, %ymm10       # accumulator = 0
    
    xorl %ecx, %ecx           # j = 0
.L4_col_vec:
    cmpq %r14, %rcx
    jge .L4_col_tail
    
    vmovupd (%r15,%rcx,8), %ymm2         # A[i][j..]
    vmovupd (%r11,%rcx,8), %ymm3         # x[j..]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm10, %ymm10         # accumulate
    
    addq $4, %rcx
    jmp .L4_col_vec
    
.L4_col_tail:
    # Handle scalar tail separately
    cmpq %rdi, %rcx
    jge .L4_reduce
    
    vxorpd %xmm9, %xmm9, %xmm9           # scalar sum = 0
.L4_col_tail_loop:
    movsd (%r15,%rcx,8), %xmm2
    movsd (%r11,%rcx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm9, %xmm9           # accumulate scalar tail
    incq %rcx
    cmpq %rdi, %rcx
    jl .L4_col_tail_loop
    
.L4_reduce:
    # Reduce ymm10 to scalar dot product
    vextractf128 $1, %ymm10, %xmm11
    vaddpd %xmm11, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10        # dot product in xmm10[0]
    
    # Add scalar tail to dot product if we had one
    cmpq %rdi, %rcx
    jge .L4_no_tail_add
    vaddsd %xmm9, %xmm10, %xmm10
.L4_no_tail_add:
    
    # w[i] += alpha * dot
    movsd (%r10,%rax,8), %xmm2
    vfmadd231sd %xmm10, %xmm8, %xmm2     # w[i] += alpha*dot
    movsd %xmm2, (%r10,%rax,8)
    
    incq %rax
    jmp .L4_row
    
.L4_done:

    # Cleanup
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemver, .-gemver

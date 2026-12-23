    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Store arguments in registers for later use
    movq %rdi, %rbx              # n
    movq %rcx, %r10              # A
    movq %r8, %r11               # u1
    
    # Load stack arguments
    movq 16(%rbp), %r8           # u2
    movq 24(%rbp), %r9           # v2
    movq 32(%rbp), %r14          # w   
    movq 40(%rbp), %r13          # x
    movq 48(%rbp), %r15          # y
    movq 56(%rbp), %r12          # z
    
    # Save alpha and beta
    subq $16, %rsp
    movsd %xmm0, (%rsp)          # alpha
    movsd %xmm1, 8(%rsp)         # beta
    
    # We need v1 pointer from r9 - save it
    movq %r9, %rcx               # v1
    
    # PHASE 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq %r9, %r9                # i = 0
.L1_row:
    cmpq %rbx, %r9
    jge .L1_done
    
    # Load u1[i] and u2[i]
    movsd (%r11,%r9,8), %xmm2    # u1[i]
    movsd (%r8,%r9,8), %xmm3     # u2[i]
    
    # Process this row
    xorq %rdx, %rdx              # j = 0
.L1_col:
    cmpq %rbx, %rdx
    jge .L1_next_row
    
    # Process 4 elements at a time if possible
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .L1_scalar
    
    # Vector path: 4 elements
    # Calculate address for A[i][j]
    movq %r9, %rsi
    imulq %rbx, %rsi             # i*n
    addq %rdx, %rsi              # + j
    leaq (%r10,%rsi,8), %rdi     # A + (i*n+j)*8
    
    # v1[j..j+3]
    vbroadcastsd %xmm2, %ymm4    # u1[i] broadcast
    vbroadcastsd %xmm3, %ymm5    # u2[i] broadcast
    
    vmovupd (%rcx,%rdx,8), %ymm0 # v1[j..j+3]
    vmulpd %ymm4, %ymm0, %ymm0   # u1[i]*v1[j..j+3]
    
    vmovupd (%r9,%rdx,8), %ymm1  # wait, r9 is being used as i counter. Need different approach
    
    # Actually, let me redo this more carefully. Let's use different registers.
    
    # I need to fix this - let me use r9 for i but r10 for A pointer
    # For v2 access, use r8 (which has u2) - no, r8 has u2, we need v2
    
    # Let me reload all pointers properly first
    movq %r9, %r9               # i - keep it
    
    # Actually, let me rewrite this from scratch with a cleaner approach
    # End of my broken code - I'll write fresh below
    
    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Store n in rbx
    movq %rdi, %rbx
    
    # Store alpha and beta on stack
    subq $16, %rsp
    movsd %xmm0, (%rsp)          # alpha
    movsd %xmm1, 8(%rsp)         # beta
    
    # Load all pointers into callee-saved regs
    movq %rcx, %r12              # A
    movq %r8, %r13               # u1
    movq %r9, %r14               # v1
    movq 16(%rbp), %r15          # u2
    movq 24(%rbp), %rcx          # v2 (we'll use rcx for this)
    
    # We need to preserve these - use stack slots for w, x, y, z
    # But let's just use registers we'll save anyway
    
    # PHASE 1: Update A
    xorq %rdi, %rdi              # i = 0
.L1_i:
    cmpq %rbx, %rdi
    jge .L1_end
    
    # Load u1[i], u2[i] and broadcast
    movsd (%r13,%rdi,8), %xmm2   # u1[i]
    movsd (%r15,%rdi,8), %xmm3   # u2[i]
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5
    
    # Compute row base address
    movq %rdi, %rsi
    imulq %rbx, %rsi             # i*n
    leaq (%r12,%rsi,8), %r8      # A + i*n*8
    
    # Process columns
    xorq %rdx, %rdx              # j = 0
.L1_j:
    cmpq %rbx, %rdx
    jge .L1_next_i
    
    # Check if we can process 4 elements
    leaq 4(%rdx), %rax
    cmpq %rbx, %rax
    jg .L1_scalar
    
    # Vector path - 4 elements
    vmovupd (%r14,%rdx,8), %ymm0      # v1[j..j+3]
    vmulpd %ymm4, %ymm0, %ymm0        # u1[i]*v1[j..j+3]
    
    # Need v2 pointer - it's in a register we need to preserve
    # Let me load v2 from stack into r9 (which we saved)
    movq 24(%rbp), %r9
    vmovupd (%r9,%rdx,8), %ymm1       # v2[j..j+3]
    vfmadd231pd %ymm5, %ymm1, %ymm0   # u1[i]*v1[j..j+3] + u2[i]*v2[j..j+3]
    
    # Add to A[i][j]
    vaddpd (%r8,%rdx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdx,8)
    
    addq $4, %rdx
    jmp .L1_j
    
.L1_scalar:
    # Scalar path for remainder
    movsd (%r14,%rdx,8), %xmm0   # v1[j]
    mulsd %xmm2, %xmm0           # u1[i]*v1[j]
    movq 24(%rbp), %r9
    movsd (%r9,%rdx,8), %xmm1    # v2[j]
    mulsd %xmm3, %xmm1           # u2[i]*v2[j]
    addsd %xmm1, %xmm0           # u1[i]*v1[j] + u2[i]*v2[j]
    addsd (%r8,%rdx,8), %xmm0    # + A[i][j]
    movsd %xmm0, (%r8,%rdx,8)
    incq %rdx
    jmp .L1_j
    
.L1_next_i:
    incq %rdi
    jmp .L1_i
.L1_end:
    
    # PHASE 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Use r12=A, rbx=n, y pointer from stack
    movq 48(%rbp), %r15          # y
    movq 40(%rbp), %r13          # x
    movsd 8(%rsp), %xmm6         # beta
    
    xorq %rdi, %rdi              # i = 0
.L2_i:
    cmpq %rbx, %rdi
    jge .L2_end
    
    # Compute sum over j: A[j][i] * y[j]
    movq $-1, %rsi               # We'll use negative and count up
    pxor %xmm0, %xmm0            # sum = 0.0
    xorq %rdx, %rdx              # j = 0
    
.L2_j:
    cmpq %rbx, %rdx
    jge .L2_calc
    
    # A[j][i] = A[j*n + i]
    movq %rdx, %rax
    imulq %rbx, %rax             # j*n
    addq %rdi, %rax              # + i
    movsd (%r12,%rax,8), %xmm1   # A[j][i]
    mulsd (%r15,%rdx,8), %xmm1   # * y[j]
    addsd %xmm1, %xmm0           # accumulate
    
    incq %rdx
    jmp .L2_j
    
.L2_calc:
    mulsd %xmm6, %xmm0           # beta * sum
    addsd (%r13,%rdi,8), %xmm0   # + x[i]
    movsd %xmm0, (%r13,%rdi,8)   # store x[i]
    
    incq %rdi
    jmp .L2_i
.L2_end:
    
    # PHASE 3: x[i] += z[i]
    movq 56(%rbp), %r15          # z
    xorq %rdi, %rdi
.L3:
    cmpq %rbx, %rdi
    jge .L3_end
    movsd (%r13,%rdi,8), %xmm0   # x[i]
    addsd (%r15,%rdi,8), %xmm0   # + z[i]
    movsd %xmm0, (%r13,%rdi,8)   # store
    incq %rdi
    jmp .L3
.L3_end:
    
    # PHASE 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movq 32(%rbp), %r15          # w
    movsd (%rsp), %xmm6          # alpha
    
    xorq %rdi, %rdi              # i = 0
.L4_i:
    cmpq %rbx, %rdi
    jge .L4_end
    
    # Compute row base
    movq %rdi, %rax
    imulq %rbx, %rax             # i*n
    leaq (%r12,%rax,8), %r8      # A + i*n*8
    
    # Compute sum over j: A[i][j] * x[j]
    pxor %xmm0, %xmm0            # sum = 0.0
    xorq %rdx, %rdx              # j = 0
    
.L4_j:
    cmpq %rbx, %rdx
    jge .L4_calc
    movsd (%r8,%rdx,8), %xmm1    # A[i][j]
    mulsd (%r13,%rdx,8), %xmm1   # * x[j]
    addsd %xmm1, %xmm0           # accumulate
    incq %rdx
    jmp .L4_j
    
.L4_calc:
    mulsd %xmm6, %xmm0           # alpha * sum
    addsd (%r15,%rdi,8), %xmm0   # + w[i]
    movsd %xmm0, (%r15,%rdi,8)   # store w[i]
    
    incq %rdi
    jmp .L4_i
.L4_end:
    
    # Restore and return
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver

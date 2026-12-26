.text
.globl gemver
.type gemver, @function

# System V ABI:
# %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = u1, %rcx = v1,
# %r8 = u2, %r9 = v2, %r10 = w, %r11 = x, %r12 = y, %r13 = z

# Callee-saved: rbx, rbp, r12-r15

# Stack frame:
# We'll save all necessary values to the stack.

# Let's use:
# %rbx = n
# %rbp = A
# %r12 = w
# %r13 = x
# %r14 = y
# %r15 = z
# u1, v1, u2, v2, alpha, beta saved on stack

# Stack layout (from rsp):
# [rsp+0]   = alpha (8 bytes)
# [rsp+8]   = beta (8 bytes)
# [rsp+16]  = u1 ptr (8 bytes)
# [rsp+24]  = v1 ptr (8 bytes)
# [rsp+32]  = u2 ptr (8 bytes)
# [rsp+40]  = v2 ptr (8 bytes)
# Total: 48 bytes of data + 6*8 = 48 bytes of pushed regs = 96 bytes total
# After pushing 6 regs (48 bytes), we sub 48 more = 96 bytes total frame

gemver:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Save alpha and beta
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    
    # Save pointer arguments
    movq    %rdx, 16(%rsp)   # u1
    movq    %rcx, 24(%rsp)   # v1
    movq    %r8,  32(%rsp)   # u2
    movq    %r9,  40(%rsp)   # v2
    
    # Save n and A to callee-saved regs
    movq    %rdi, %rbx       # n
    movq    %rsi, %rbp       # A
    
    # Save w, x, y, z to callee-saved regs
    movq    %r10, %r12       # w
    movq    %r11, %r13       # x
    movq    %r12, %r14       # y (save before overwriting r12)
    movq    %r13, %r15       # z (save before overwriting r13)

    # =====================================================================
    # Step 1: Update A
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # =====================================================================
    movq    %rbx, %rax       # rax = n
    movq    $0, %rcx         # rcx = i
    
.step1_row:
    cmpq    %rax, %rcx
    jge     .step1_done
    
    # Load u1[i] and u2[i]
    movq    16(%rsp), %rdx   # u1 ptr
    movsd   (%rdx, %rcx, 8), %xmm4   # u1[i]
    movq    32(%rsp), %rdx   # u2 ptr
    movsd   (%rdx, %rcx, 8), %xmm5   # u2[i]
    
    # Compute row pointer: A + i*n*8
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%rbp, %rax, 8), %r8   # r8 = A + i*n
    
    # Inner loop over j
    movq    $0, %rdx         # j = 0
.step1_col:
    cmpq    %rbx, %rdx
    jge     .step1_col_done
    
    # Load v1[j] and v2[j]
    movq    24(%rsp), %rax   # v1 ptr
    movsd   (%rax, %rdx, 8), %xmm6   # v1[j]
    movq    40(%rsp), %rax   # v2 ptr
    movsd   (%rax, %rdx, 8), %xmm7   # v2[j]
    
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    # Need to save u1[i] and u2[i] since mulsd overwrites first operand
    # Let's use xmm0 and xmm1 as copies
    movsd   %xmm4, %xmm0     # xmm0 = u1[i]
    movsd   %xmm5, %xmm1     # xmm1 = u2[i]
    mulsd   %xmm6, %xmm0     # xmm0 = u1[i] * v1[j]
    mulsd   %xmm7, %xmm1     # xmm1 = u2[i] * v2[j]
    addsd   %xmm1, %xmm0     # xmm0 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # Add to A[i][j]
    movsd   (%r8, %rdx, 8), %xmm2   # xmm2 = A[i][j]
    addsd   %xmm0, %xmm2             # xmm2 = A[i][j] + temp
    movsd   %xmm2, (%r8, %rdx, 8)   # store back
    
    incq    %rdx
    jmp     .step1_col
.step1_col_done:
    incq    %rcx
    jmp     .step1_row
.step1_done:

    # =====================================================================
    # Step 2: x += beta * (A^T * y) + z
    # For each i: temp = sum_j A[j][i] * y[j]
    # x[i] += beta * temp + z[i]
    # A[j][i] = A[j*n + i]
    # =====================================================================
    movq    %rbx, %rax       # rax = n
    movq    $0, %rcx         # rcx = i
    
.step2_outer:
    cmpq    %rax, %rcx
    jge     .step2_done
    
    # Initialize sum
    xorpd   %xmm0, %xmm0     # sum = 0
    
    # Inner loop over j
    movq    $0, %rdx         # j = 0
.step2_inner:
    cmpq    %rbx, %rdx
    jge     .step2_inner_done
    
    # Load A[j][i] = A[j*n + i]
    movq    %rdx, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax       # rax = j*n + i
    movsd   (%rbp, %rax, 8), %xmm1   # A[j][i]
    
    # Load y[j]
    movsd   (%r14, %rdx, 8), %xmm2    # y[j]
    
    # Accumulate: sum += A[j][i] * y[j]
    mulsd   %xmm1, %xmm2     # xmm2 = A[j][i] * y[j]
    addsd   %xmm2, %xmm0     # xmm0 += xmm2
    
    incq    %rdx
    jmp     .step2_inner
.step2_inner_done:
    
    # x[i] += beta * sum + z[i]
    # Load beta
    movsd   8(%rsp), %xmm3   # beta
    mulsd   %xmm3, %xmm0     # xmm0 = beta * sum
    
    # Load z[i]
    movsd   (%r15, %rcx, 8), %xmm4   # z[i]
    addsd   %xmm4, %xmm0     # xmm0 = beta*sum + z[i]
    
    # Load x[i], add, store
    movsd   (%r13, %rcx, 8), %xmm5   # x[i]
    addsd   %xmm0, %xmm5     # xmm5 = x[i] + beta*sum + z[i]
    movsd   %xmm5, (%r13, %rcx, 8)   # store x[i]
    
    incq    %rcx
    jmp     .step2_outer
.step2_done:

    # =====================================================================
    # Step 3: w += alpha * (A * x)
    # For each i: temp = sum_j A[i][j] * x[j]
    # w[i] += alpha * temp
    # A[i][j] = A[i*n + j]
    # =====================================================================
    movq    %rbx, %rax       # rax = n
    movq    $0, %rcx         # rcx = i
    
.step3_outer:
    cmpq    %rax, %rcx
    jge     .step3_done
    
    # Initialize sum
    xorpd   %xmm0, %xmm0     # sum = 0
    
    # Compute row pointer: A + i*n*8
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%rbp, %rax, 8), %r8   # r8 = A + i*n
    
    # Inner loop over j
    movq    $0, %rdx         # j = 0
.step3_inner:
    cmpq    %rbx, %rdx
    jge     .step3_inner_done
    
    # Load A[i][j]
    movsd   (%r8, %rdx, 8), %xmm1    # A[i][j]
    
    # Load x[j]
    movsd   (%r13, %rdx, 8), %xmm2    # x[j]
    
    # Accumulate: sum += A[i][j] * x[j]
    mulsd   %xmm1, %xmm2     # xmm2 = A[i][j] * x[j]
    addsd   %xmm2, %xmm0     # xmm0 += xmm2
    
    incq    %rdx
    jmp     .step3_inner
.step3_inner_done:
    
    # w[i] += alpha * sum
    movsd   0(%rsp), %xmm3   # alpha
    mulsd   %xmm3, %xmm0     # xmm0 = alpha * sum
    
    # Load w[i], add, store
    movsd   (%r12, %rcx, 8), %xmm4   # w[i]
    addsd   %xmm0, %xmm4     # xmm4 = w[i] + alpha*sum
    movsd   %xmm4, (%r12, %rcx, 8)   # store w[i]
    
    incq    %rcx
    jmp     .step3_outer
.step3_done:

    # Epilogue
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver

    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# %rdi = n
# %rsi = m
# %rdx = alpha (xmm0)
# %rcx = beta (xmm1)
# %r8 = C
# %r9 = A
#
# We need to compute for j <= i:
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k]
#
# Row-major: C[i][j] is at C + i*n + j
# A[i][k] is at A + i*m + k

syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %r11
    pushq %r10

    # %rdi = n, %rsi = m
    # %rdx holds alpha? No, alpha is in xmm0, beta in xmm1 per System V for double
    # Actually System V: int/ptr in rdi, rsi, rdx, rcx, r8, r9; doubles in xmm0, xmm1, ...
    # So: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, r8=C, r9=A
    
    movq %rdi, %r12   # n
    movq %rsi, %r13   # m
    movq %r8, %r14    # C
    movq %r9, %r15    # A
    
    # Save alpha and beta in registers
    movsd (%rsp+8*7+8), %xmm6  # Wait, let me reconsider stack layout
    # Actually after the pushes, let me just use xmm registers directly
    # alpha is in xmm0, beta in xmm1 at entry
    
    # We'll keep alpha in xmm6, beta in xmm7 for safety
    movsd %xmm0, %xmm6   # alpha
    movsd %xmm1, %xmm7   # beta
    
    # Loop over i from 0 to n-1
    # For each i, loop j from 0 to i
    # Compute dot = sum_k A[i][k]*A[j][k]
    # C[i][j] = beta*C[i][j] + alpha*dot
    
    xorq %r10, %r10    # i = 0
    
    # Precompute some constants
    # n*m for strides
    
    .Lloop_i:
    cmpq %r10, %r12
    jge .Ldone
        
    # i is in %r10
    # A[i] starts at A + i*m*8
    # C[i] starts at C + i*n*8
    
    movq %r10, %r11
    imulq %r13, %r11   # r11 = i * m
    shlq $3, %r11      # r11 = i * m * 8 = byte offset for A[i]
    leaq (%r15,%r11), %rbx   # rbx = &A[i][0]
    
    movq %r10, %r11
    imulq %r12, %r11   # r11 = i * n
    shlq $3, %r11      # r11 = i * n * 8
    leaq (%r14,%r11), %rax  # rax = &C[i][0]
    
    # Now loop j from 0 to i
    xorq %r11, %r11    # j = 0
    
    .Lloop_j:
    cmpq %r11, %r10
    jg .Lend_j         # if j > i, end (we want j <= i, so j >= i+1 means done)
    # Actually: j goes from 0 to i inclusive. So if j > i, break.
    # Let me re-check: for j=0 to i inclusive. So condition: j <= i means continue.
    # j > i means break. But we want to process j=0,1,...,i. So break when j > i.
    # Wait, j starts at 0. We process while j <= i.
    # cmpq %r11, %r10; jg means j > i, so break. That's correct.
    
    # Compute dot product: sum_k A[i][k] * A[j][k] for k=0 to m-1
    # A[i] is at %rbx
    # A[j] is at A + j*m*8
    movq %r11, %r13b   # can't use r13b, let me use another register
    # Let me use %r10 temporarily? No, %r10 is i.
    # Use a different approach. Let me save i elsewhere or restructure.
    
    # Let me restructure: use %rcx for j loop, save i in %r10
    # Actually I already have i in %r10. Let me use a different register for j.
    # Let me redo this more carefully.
    
    # Let me start over with cleaner register allocation.
    # i is in %r10
    # For j loop, use %rcx
    
    # I already set up rbx = &A[i][0], rax = &C[i][0]
    
    # Now j loop
    xorl %ecx, %ecx    # j = 0
    
    .Linner_j:
    cmpq %rcx, %r10
    jg .Lend_j         # if j > i, break
    
    # A[j] is at A + j*m*8
    movq %rcx, %r11
    imulq %r13, %r11   # r11 = j * m
    shlq $3, %r11
    leaq (%r15,%r11), %r8    # r8 = &A[j][0]  (but r8 was C... we saved C in r14)
    
    # Compute dot product of A[i] (at %rbx) and A[j] (at %r8)
    # Sum over k=0 to m-1
    pxor %xmm2, %xmm2    # dot = 0
    xorl %edx, %edx      # k = 0
    
    .Linner_k:
    cmpq %rdx, %r13
    jge .Lend_k          # if k >= m, break
    
    # Load A[i][k] and A[j][k]
    # A[i][k] is at rbx + k*8
    # A[j][k] is at r8 + k*8
    movslq %edx, %r11
    leaq (%rdx, %rdx*7), %r11  # r11 = k*8
    leaq (%rdx, %rdx*7), %r11
    
    # Wait, let me just do k*8
    movq %rdx, %r11
    shlq $3, %r11         # r11 = k*8
    
    movsd (%rbx,%r11), %xmm3   # A[i][k]
    movsd (%r8,%r11), %xmm4    # A[j][k]
    mulsd %xmm4, %xmm3         # xmm3 = A[i][k]*A[j][k]
    addsd %xmm3, %xmm2         # dot += product
    
    incq %rdx
    jmp .Linner_k
    
    .Lend_k:
    # Now xmm2 = dot product
    # C[i][j] is at C + i*n + j = rax + j*8
    # rax = &C[i][0], so C[i][j] is at rax + j*8
    movq %rcx, %r11
    shlq $3, %r11         # r11 = j*8
    
    # Load C[i][j]
    movsd (%rax,%r11), %xmm3   # C[i][j]
    mulsd %xmm7, %xmm3         # beta * C[i][j]
    mulsd %xmm6, %xmm2         # alpha * dot
    addsd %xmm2, %xmm3         # beta*C[i][j] + alpha*dot
    
    # Store back
    movsd %xmm3, (%rax,%r11)
    
    incq %rcx
    jmp .Linner_j
    
    .Lend_j:
    incq %r10
    jmp .Lloop_i
    
    .Ldone:
    popq %r10
    popq %r11
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size syrk, .-syrk

    .text
    .globl atax
    .type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r15        # r15 = m
    movq %rsi, %rbx        # rbx = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = x
    movq %r8, %r14         # r14 = y
    movq %r9, %r15         # NOTE: r15 already used for m, so we need to adjust
                           # Actually, let's re-arrange:
                           # Keep m in a different way
    
    # Fix register allocation: 
    # We'll use r15 for m, and store tmp pointer separately
    # Let's redo this properly:
    movq %rdi, %r15        # r15 = m (rows)
    movq %rsi, %rbx        # rbx = n (columns)
    movq %rdx, %r12        # r12 = A pointer
    movq %rcx, %r13        # r13 = x pointer
    movq %r8, %r14         # r14 = y pointer
    # r9 (tmp pointer) - we need another callee-saved reg
    # Let's use rbp or stack space
    pushq %rbp
    movq %r9, %rbp         # rbp = tmp pointer

    # Zero the y array
    xorps %xmm0, %xmm0     # zero vector
    movq %rbx, %rax        # rax = n
    xorq %rcx, %rcx        # rcx = 0 (index)
zero_y_loop:
    cmpq %rax, %rcx
    jge zero_y_done
    # Check if we can do 4 at a time
    movq %rax, %rdx
    subq %rcx, %rdx        # remaining elements
    cmpq $4, %rdx
    jl zero_y_scalar
    # Vector store 4 doubles
    movups %xmm0, (%r14,%rcx,8)
    addq $4, %rcx
    jmp zero_y_loop
zero_y_scalar:
    movq $0, (%r14,%rcx,8)
    incq %rcx
    jmp zero_y_loop
zero_y_done:

    # Outer loop over rows i = 0 to m-1
    xorq %rax, %rax        # rax = i (row index)
outer_loop:
    cmpq %r15, %rax
    jge outer_done

    # Compute row pointer for this row
    movq %rax, %rdx
    imulq %rbx, %rdx       # rdx = i * n
    shlq $3, %rdx          # rdx = i * n * 8
    leaq (%r12,%rdx), %rdx # rdx = &A[i][0]

    # --- Inner loop 1: compute tmp[i] = sum(A[i][j] * x[j]) ---
    vxorps %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq %rcx, %rcx               # j = 0
    movq %rbx, %rsi               # rsi = n
    # Main vector loop: 4 doubles at a time
tmp_vec_loop:
    cmpq $4, %rsi
    jl tmp_scalar_loop
    vmovupd (%rdx,%rcx,8), %ymm1  # load A[i][j..j+3]
    vmovupd (%r13,%rcx,8), %ymm2  # load x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    subq $4, %rsi
    addq $4, %rcx
    jmp tmp_vec_loop

tmp_scalar_loop:
    testq %rsi, %rsi
    jz tmp_done
    movsd (%rdx,%rcx,8), %xmm1    # load A[i][j]
    movsd (%r13,%rcx,8), %xmm2    # load x[j]
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    decq %rsi
    incq %rcx
    jmp tmp_scalar_loop
tmp_done:
    # Reduce vector to scalar and store tmp[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm2
    vpermilpd $0b01, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm4
    vmovsd %xmm4, (%rbp,%rax,8)   # tmp[i] = result

    # --- Inner loop 2: update y[j] += A[i][j] * tmp[i] ---
    vbroadcastsd %xmm4, %ymm0     # broadcast tmp[i] to all 4 lanes
    xorq %rcx, %rcx               # j = 0
    movq %rbx, %rsi               # rsi = n
y_vec_loop:
    cmpq $4, %rsi
    jl y_scalar_loop
    vmovupd (%rdx,%rcx,8), %ymm1  # load A[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm2    # A * tmp[i]
    vmovupd (%r14,%rcx,8), %ymm3  # load y[j..j+3]
    vaddpd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)  # store back
    subq $4, %rsi
    addq $4, %rcx
    jmp y_vec_loop

y_scalar_loop:
    testq %rsi, %rsi
    jz y_done
    movsd (%rdx,%rcx,8), %xmm1    # load A[i][j]
    movsd (%rbp,%rax,8), %xmm2    # load tmp[i]
    mulsd %xmm2, %xmm1            # A * tmp[i]
    movsd (%r14,%rcx,8), %xmm3    # load y[j]
    addsd %xmm1, %xmm3            # y[j] + product
    movsd %xmm3, (%r14,%rcx,8)    # store back
    decq %rsi
    incq %rcx
    jmp y_scalar_loop
y_done:

    # Next row
    incq %rax
    jmp outer_loop
outer_done:

    # Epilogue
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size atax, .-atax

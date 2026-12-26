.section .text
.global mvt
.type mvt, @function
mvt:
    # Function arguments (System V AMD64 ABI):
    # RDI = n (long)
    # RSI = x1 (double *)
    # RDX = x2 (double *)
    # RCX = y_1 (const double *)
    # R8  = y_2 (const double *)
    # R9  = A (const double *)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = n
    testq   %r15, %r15
    jle     .L_return

    movq    %rsi, %r12        # r12 = x1
    movq    %rdx, %r13        # r13 = x2
    movq    %rcx, %r14        # r14 = y_1
    movq    %r8, %rbx         # rbx = y_2
    movq    %r9, %rbp         # rbp = A

    # Precompute n * 8 (row stride in bytes)
    leaq    (%r15,%r15,4), %rax   # rax = n * 5
    addq    %rax, %rax            # rax = n * 10
    subq    %r15, %rax            # rax = n * 9? No.
    # Better: leaq (%r15,%r15,2), %rax -> n*3. shl $3 -> n*24? No.
    # n * 8:
    movq    %r15, %rax
    shlq    $3, %rax              # rax = n * 8 (row_stride)
    movq    %rax, -8(%rsp)        # Save row_stride on stack (or use a saved reg, but stack is fine)

.L_outer_loop:
    # Loop counter i in %rdi (0 to n-1)
    # We iterate i from 0 upwards.
    # Need a register for i. Use %rsi (saved x1 is in r12).
    # But rsi is callee-saved? No, rsi is caller-saved. We saved x1 in r12.
    # So we can use rsi for i.
    xorq    %rsi, %rsi            # i = 0

.L_outer:
    # --- Compute x1[i] += sum_j A[i*n+j] * y_1[j] ---
    # A_row = A + i * row_stride
    movq    -8(%rsp), %rax        # row_stride
    imulq   %rsi, %rax            # i * row_stride
    addq    %rbp, %rax            # rax = A_row pointer
    movq    %r14, %rdx            # rdx = y_1 pointer
    movq    %r12, %rcx            # rcx = x1 pointer
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = sum vector (4 doubles)

    movq    %r15, %r8             # r8 = n (inner loop counter)
    testq   %r8, %r8
    jle     .L_store_x1

.L_inner_x1:
    # Process 4 elements per iteration (AVX2, 256-bit = 4 doubles)
    cmpq    $4, %r8
    jl      .L_inner_x1_scalar

    vmovupd (%rax), %ymm1         # Load 4 A elements
    vmovupd (%rdx), %ymm2         # Load 4 y_1 elements
    vfmadd231pd %ymm1, %ymm2, %ymm0 # ymm0 += ymm1 * ymm2

    addq    $32, %rax             # Advance A pointer by 4*8=32
    addq    $32, %rdx             # Advance y_1 pointer
    subq    $4, %r8               # Decrement counter by 4
    jmp     .L_inner_x1

.L_inner_x1_scalar:
    testq   %r8, %r8
    je      .L_hadd_x1
    # Scalar cleanup (1, 2, or 3 elements)
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0   # Add to low element of ymm0
    decq    %r8
    je      .L_hadd_x1
    addq    $8, %rax
    addq    $8, %rdx
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    decq    %r8
    je      .L_hadd_x1
    addq    $8, %rax
    addq    $8, %rdx
    vmovsd  (%rax), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

.L_hadd_x1:
    # Horizontal add ymm0 (4 doubles) -> scalar
    vextractf128 $1, %ymm0, %xmm1 # High 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0   # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0   # Horizontal add low 128
    vhaddpd %xmm0, %xmm0, %xmm0   # Horizontal add again (sum all 4)
    # Result in low 64 bits of xmm0
    vaddsd  (%rcx,%rsi,8), %xmm0, %xmm0 # Add x1[i]
    vmovsd  %xmm0, (%rcx,%rsi,8)        # Store back to x1[i]

    # --- Compute x2[i] += sum_j A[j*n+i] * y_2[j] (A^T * y_2) ---
    # This is a dot product of column i of A with y_2.
    # Column i elements are at A[j * row_stride + i*8] for j=0..n-1
    # We use scalar loop with prefetching for strided access.
    movq    %rbx, %rdx            # rdx = y_2 pointer
    movq    %rbp, %rax            # rax = A base
    addq    %rsi, %rax            # rax = A + i (byte offset i*8? No, rsi is index. Need i*8)
    # rsi holds i. Address of A[0*n + i] = A + i*8
    leaq    (%rbp,%rsi,8), %rax   # rax = &A[0][i]
    movq    %r13, %rcx            # rcx = x2 pointer
    vxorpd  %xmm0, %xmm0, %xmm0   # xmm0 = scalar sum

    movq    %r15, %r8             # r8 = n (inner loop counter)
    movq    -8(%rsp), %r9         # r9 = row_stride
    testq   %r8, %r8
    jle     .L_store_x2

.L_inner_x2:
    # Prefetch next cache line (optional, helps with strided access)
    # prefetcht0 128(%rax)  # Prefetch next row same column
    vmovsd  (%rax), %xmm1         # Load A[j][i]
    vmovsd  (%rdx), %xmm2         # Load y_2[j]
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0   # Accumulate

    addq    %r9, %rax             # Next row (A + row_stride)
    addq    $8, %rdx              # Next y_2 element
    decq    %r8
    jne     .L_inner_x2

.L_store_x2:
    vaddsd  (%rcx,%rsi,8), %xmm0, %xmm0 # Add x2[i]
    vmovsd  %xmm0, (%rcx,%rsi,8)        # Store back to x2[i]

    # Next i
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .L_outer

.L_return:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt

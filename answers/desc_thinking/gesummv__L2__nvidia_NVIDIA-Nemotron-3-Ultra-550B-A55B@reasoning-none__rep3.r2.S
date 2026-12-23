.text
.balign 16
.global gesummv
.type gesummv, @function

gesummv:
    # Prologue: Save callee-saved registers used in this function
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment (System V AMD64 ABI):
    # RDI = n, XMM1 = alpha, XMM2 = beta, RCX = A, R8 = B, R9 = tmp
    # Stack: [RSP+48] = x, [RSP+56] = y

    movq    %rdi, %rbp        # %rbp = n
    movq    %rcx, %r12        # %r12 = A
    movq    %r8, %r13         # %r13 = B
    movq    %r9, %r14         # %r14 = tmp
    movq    48(%rsp), %r15    # %r15 = x
    movq    56(%rsp), %rbx    # %rbx = y

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm1, %ymm1 # ymm1 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm2, %ymm2 # ymm2 = [beta, beta, beta, beta]

    # Initialize tmp = alpha * (A * x)
    # We use ymm0 for the accumulator
    xorq    %rax, %rax        # row index i = 0
    xorq    %rdx, %rdx        # column index j (inner loop)

.loop_i:
    # Check if i >= n
    cmpq    %rbp, %rax
    jge     .done_init_tmp

    # Initialize accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx        # j = 0

.loop_j:
    # Check if j >= n (process 4 elements per iteration)
    leaq    (%rdx,%rbp), %rdi
    cmpq    %rbp, %rdi
    jle     .vector_loop_j

    # Remainder loop for j
    cmpq    %rbp, %rdx
    jge     .store_tmp
    
    # Scalar multiply-accumulate for remainder
    vmovsd  (%r12,%rdx,8), %xmm3       # A[i][j]
    vmovsd  (%r15,%rdx,8), %xmm4       # x[j]
    vmulsd  %xmm4, %xmm3, %xmm3        # A[i][j] * x[j]
    vaddsd  %xmm3, %xmm0, %xmm0        # acc += ...
    
    incq    %rdx
    jmp     .loop_j

.vector_loop_j:
    # Load 4 elements of A[i, j:j+4]
    vmovupd (%r12,%rdx,8), %ymm3       # A[i][j..j+3]
    # Load 4 elements of x[j:j+4]
    vmovupd (%r15,%rdx,8), %ymm4       # x[j..j+3]
    # Multiply and accumulate
    vfmadd231pd %ymm3, %ymm4, %ymm0    # ymm0 += ymm3 * ymm4

    addq    $4, %rdx
    jmp     .loop_j

.store_tmp:
    # Horizontal sum of ymm0 (4 doubles)
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm3
    # Add low and high 128 bits
    vaddpd  %xmm3, %xmm0, %xmm0
    # Horizontal add adjacent pairs
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] contains the sum
    # Multiply by alpha
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)       # tmp[i] = alpha * (A[i] * x)

    incq    %rax
    leaq    (%r12,%rbp,8), %r12        # Advance A pointer by n*8 bytes (next row)
    jmp     .loop_i

.done_init_tmp:
    # Now compute y = tmp + beta * (B * x)
    # tmp is in r14, B in r13, x in r15, y in rbx

    xorq    %rax, %rax        # i = 0
    xorq    %rdx, %rdx

.loop_i2:
    cmpq    %rbp, %rax
    jge     .done

    # Load tmp[i] (which is alpha*A[i]*x)
    vmovsd  (%r14,%rax,8), %xmm0
    # Accumulator for B[i] * x in ymm3
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rdx, %rdx

.loop_j2:
    leaq    (%rdx,%rbp), %rdi
    cmpq    %rbp, %rdi
    jle     .vector_loop_j2

    # Remainder loop for j
    cmpq    %rbp, %rdx
    jge     .store_y
    
    # Scalar multiply-accumulate for remainder
    vmovsd  (%r13,%rdx,8), %xmm4       # B[i][j]
    vmovsd  (%r15,%rdx,8), %xmm5       # x[j]
    vmulsd  %xmm5, %xmm4, %xmm4        # B[i][j] * x[j]
    vaddsd  %xmm4, %xmm3, %xmm3        # acc += ...
    
    incq    %rdx
    jmp     .loop_j2

.vector_loop_j2:
    # Load 4 elements of B[i, j:j+4]
    vmovupd (%r13,%rdx,8), %ymm4       # B[i][j..j+3]
    # Load 4 elements of x[j:j+4]
    vmovupd (%r15,%rdx,8), %ymm5       # x[j..j+3]
    # Multiply and accumulate
    vfmadd231pd %ymm4, %ymm5, %ymm3    # ymm3 += ymm4 * ymm5

    addq    $4, %rdx
    jmp     .loop_j2

.store_y:
    # Horizontal sum of ymm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    # xmm3[0] = sum(B[i] * x)

    # Multiply by beta
    vmulsd  %xmm2, %xmm3, %xmm3        # xmm3 = beta * sum

    # Add tmp[i] (alpha * A[i] * x) which is in xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

    # Store to y[i]
    vmovsd  %xmm3, (%rbx,%rax,8)

    incq    %rax
    leaq    (%r13,%rbp,8), %r13        # Advance B pointer by n*8 bytes
    jmp     .loop_i2

.done:
    # Epilogue: Restore callee-saved registers
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv

    .text
    .globl mvt
    .p2align 4

mvt:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    mov    %rdi, %r10        # r10 = n
    mov    %rsi, %r12        # r12 = x1
    mov    %rdx, %r13        # r13 = x2
    mov    %rcx, %r14        # r14 = y_1
    mov    %r8,  %r15        # r15 = y_2
    mov    %r9,  %rbx        # rbx = A

    test   %r10, %r10
    jle    .Lmvt_done

    # Part 1: x1 += A * y_1
    # x1[i] += sum_{j=0}^{n-1} A[i][j] * y_1[j]
    xor    %r11d, %r11d        # r11 = i (row index)

.Lmvt_p1_outer:
    cmp    %r10, %r11
    jge    .Lmvt_p1_done

    # Initialize accumulator for dot product
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop over j
    xor    %edx, %edx          # edx = j

.Lmvt_p1_inner:
    cmp    %r10, %rdx
    jge    .Lmvt_p1_reduce

    # Check if 4 elements remain
    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lmvt_p1_scalar

    # Vectorized: process 4 elements
    # Address for A[i][j] = A + (i*n + j) * 8
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r14, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    add    $4, %edx
    jmp    .Lmvt_p1_inner

.Lmvt_p1_scalar:
    # Handle remaining 1-3 elements
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    movsd  (%r14, %rdx, 8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc    %edx
    jmp    .Lmvt_p1_inner

.Lmvt_p1_reduce:
    # Reduce ymm0 to scalar sum
    # ymm0 = [a0, a1, a2, a3] where a0 is least significant
    # Extract low and high halves
    vextractf128 %xmm1, %ymm0, 1
    # xmm0 = [a0, a1]
    # xmm1 = [a2, a3]
    
    # Sum pairs: (a0 + a2) and (a1 + a3)
    # First, add a2 to a0, a3 to a1
    addsd  %xmm1, %xmm0        # xmm0 = [a0+a2, a1]
    # Now we need to add a1 to the result, but a1 is still in xmm0[1]
    # Let's do it more carefully:
    # Actually, addsd adds low doubles. So:
    # After addsd xmm0, xmm1: xmm0 = [a0 + a2, a1]
    # We need a0 + a2 + a1 + a3
    # We lost a3. Let's redo.
    
    # Correct approach:
    # xmm0 = [a0, a1], xmm1 = [a2, a3]
    # Step 1: addsd xmm0, xmm1 -> xmm0 = [a0+a2, a1]
    # Step 2: We need to get a1+a3. 
    # Let's use a different method:
    # Store ymm0 to stack and add 4 scalars. It's simpler and less error-prone.
    
    vmovupd %ymm0, 0(%rsp)
    movsd  0(%rsp),  %xmm0
    movsd  8(%rsp),  %xmm1
    addsd  %xmm1, %xmm0       # a0 + a1
    movsd  16(%rsp), %xmm1
    addsd  %xmm1, %xmm0       # a0 + a1 + a2
    movsd  24(%rsp), %xmm1
    addsd  %xmm1, %xmm0       # a0 + a1 + a2 + a3

    addsd  (%r12, %r11, 8), %xmm0
    movsd  %xmm0, (%r12, %r11, 8)

    inc    %r11
    jmp    .Lmvt_p1_outer

.Lmvt_p1_done:
    # Part 2: x2 += A^T * y_2
    # x2[i] += sum_{j=0}^{n-1} A[j][i] * y_2[j]
    # Equivalently: for each j, x2[i] += A[j][i] * y_2[j] for all i
    # Vectorize over i (columns) for each j (row)
    
    xor    %r11d, %r11d        # r11 = j (row index of A)

.Lmvt_p2_outer:
    cmp    %r10, %r11
    jge    .Lmvt_p2_done

    # Load and broadcast y_2[j]
    vmovsd (%r15, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Inner loop over i
    xor    %edx, %edx          # edx = i

.Lmvt_p2_inner:
    cmp    %r10, %rdx
    jge    .Lmvt_p2_next_row

    # Check if 4 elements remain
    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lmvt_p2_scalar

    # Vectorized: process 4 elements
    # Address for A[j][i] = A + (j*n + i) * 8
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r13, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    add    $4, %edx
    jmp    .Lmvt_p2_inner

.Lmvt_p2_scalar:
    # Handle remaining 1-3 elements
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd  (%r13, %rdx, 8), %xmm1
    movsd  %xmm1, (%r13, %rdx, 8)

    inc    %edx
    jmp    .Lmvt_p2_inner

.Lmvt_p2_next_row:
    inc    %r11
    jmp    .Lmvt_p2_outer

.Lmvt_p2_done:
.Lmvt_done:
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

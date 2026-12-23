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
    sub    $16, %rsp          # align stack to 16 bytes: 7 pushes (56) + ret addr (8) = 64 from S, so rsp=S-72, 72%16=8, subtract 8? 
                              # Wait: S-8 (ret) - 56 (7 pushes) = S-64. 64 is 16-aligned. So no sub needed? 
                              # Let me recalculate carefully:
                              # At function entry, rsp = S - 8 where S is 16-aligned (caller ensured 16-alignment before call).
                              # push %rbx: rsp = S - 16
                              # push %r12: rsp = S - 24
                              # push %r13: rsp = S - 32
                              # push %r14: rsp = S - 40
                              # push %r15: rsp = S - 48
                              # push %r10: rsp = S - 56
                              # push %r11: rsp = S - 64
                              # S is 16-aligned, so S-64 is 16-aligned. No extra alignment needed.
                              # But the previous code had sub $16. Let's keep it for safety or remove it.
                              # Actually, removing it is cleaner. But if I keep it, I need to add $16 at end.
                              # Let's remove the sub $16 to keep it simple, since alignment is already correct.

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
    # Address for A[i][j] = A + i*n + j, each element is 8 bytes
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
    # ymm0 contains [a0, a1, a2, a3]
    # Use horizontal add or sequential add
    vextractf128 %xmm1, %ymm0, 1
    # xmm0 = [a0, a1], xmm1 = [a2, a3]
    addsd  %xmm1, %xmm0        # addsd adds low double: xmm0 = a0 + a2 (but we need all four!)
    # This is wrong. Let's do it properly.
    # Redo reduction:
    vextractf128 %xmm1, %ymm0, 1
    # xmm0 = [a0, a1], xmm1 = [a2, a3]
    # We need sum = a0 + a1 + a2 + a3
    # Store to stack and add sequentially, or use addsd properly
    # Let's use addsd on the two halves
    # Actually, addsd xmm0, xmm1 adds the low double of xmm1 to the low double of xmm0
    # So: addsd xmm0, xmm1 => xmm0 = a0 + a2
    # Then we need to add a1 + a3
    # This is getting messy. Let's just do it with four addsd from memory.
    
    # Simpler approach: store ymm0 to stack, then add the four scalars
    # But that's slow. Let's use haddpd
    vextractf128 %xmm1, %ymm0, 1
    # xmm0 = [a0, a1], xmm1 = [a2, a3]
    # Use shuffles and adds
    # Alternative: 
    #   movhpd from ymm0 to get [a2,a3] in xmm
    #   movlpd to get [a0,a1]
    #   addsd to add pairs
    
    # Let's just do sequential addsd from the ymm register using different extraction
    # Actually, the simplest correct way:
    # xmm0 = low 128 of ymm0 = [a0, a1]
    # xmm1 = high 128 of ymm0 = [a2, a3]
    # addsd xmm0, xmm1 -> xmm0 = a0 + a2 (low doubles)
    # But we need a0+a1+a2+a3
    
    # Correct reduction:
    vextractf128 %xmm1, %ymm0, 1
    # xmm0 = [a0, a1]
    # xmm1 = [a2, a3]
    # We can use addsd twice:
    # First, add the low doubles: addsd xmm0, xmm1 -> a0 + a2
    # But this loses a1 and a3
    
    # Let's use a different approach:
    # Use movhpd and movlpd to get the pairs, then add
    # Or just use scalar adds from the register
    # For simplicity and correctness, let's store to stack temporarily
    movaps %xmm0, 0(%rsp)
    movaps %xmm1, 16(%rsp)
    # Now stack has [a0, a1, a2, a3] as two xmm values
    # Actually, movaps xmm0, 0(%rsp) stores [a0, a1] at rsp
    # movaps xmm1, 16(%rsp) stores [a2, a3] at rsp+16
    # But this is not contiguous. Let me use vmovupd to store ymm0 directly
    vmovupd %ymm0, 0(%rsp)
    # Now at rsp: [a0, a1, a2, a3] as 4 doubles
    movsd  0(%rsp),  %xmm0    # a0
    movsd  8(%rsp),  %xmm1    # a1
    addsd  %xmm1, %xmm0       # a0+a1
    movsd  16(%rsp), %xmm1    # a2
    addsd  %xmm1, %xmm0       # a0+a1+a2
    movsd  24(%rsp), %xmm1    # a3
    addsd  %xmm1, %xmm0       # a0+a1+a2+a3

    addsd  (%r12, %r11, 8), %xmm0
    movsd  %xmm0, (%r12, %r11, 8)

    inc    %r11
    jmp    .Lmvt_p1_outer

.Lmvt_p1_done:
    # Part 2: x2 += A^T * y_2
    # x2[i] += sum_{j=0}^{n-1} A[j][i] * y_2[j]
    # Equivalently: for each j, x2[i] += A[j][i] * y_2[j] for all i
    # This is: for each j, x2 += y_2[j] * row_j(A)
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
    # Address for A[j][i] = A + j*n + i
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
    add    $16, %rsp
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-8, %rbx
    shrq    $3, %rbx        # rbx = m & -4 (number of elements in vector part)

    # rdx = C, rcx = A, rdi = n, rsi = m
    # xmm0 = alpha, xmm1 = beta

    # r9 will point to current row of C
    movq    %rdx, %r9

.L_outer:
    # i = rdx (starting at 0, but we use rdx as row index)
    # Actually, let's use rdx as i
    movq    %rdx, %r11      # r11 = i (but we need i for outer loop)
    # Wait, let me restructure. Let's use:
    # rdx = i (row index)
    # r9 = pointer to row i of C
    # r8 = pointer to row i of A
    # r10 = pointer to row j of A
    # r11 = j

    # At entry to outer loop, rdx = 0, r9 = C, r8 = A
    # r8 = A + i*m*8

    # Check i < n
    cmpq    %rdi, %rdx
    jge     .L_done

    # r8 = A + i * m * 8
    # We need to compute r8. Let's maintain r8 across iterations.
    # Initially r8 = A (rcx)
    movq    %rcx, %r8       # r8 = A + i*m*8, starts at A for i=0

.L_inner:
    # j = r11, starts at 0
    xorq    %r11, %r11
    # r10 = A (row 0 of A)

.L_j_loop:
    cmpq    %rdx, %r11
    jg      .L_next_i

    # Compute dot product of row i (r8) and row j (r10) of A
    # d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r8 points to A[i][0], r10 points to A[j][0]

    # Vector part: k from 0 to rbx-1, step 4
    # rbx is the number of elements (m & -4)
    xorq    %r12, %r12      # r12 = vector k index
    vpxor   %ymm2, %ymm2, %ymm2

.L_vec_dot:
    cmpq    %rbx, %r12
    jge     .L_scalar_dot

    # Load 4 doubles from r8 + r12*8 and r10 + r12*8
    # r8 + r12*8
    leaq    (%r8, %r12, 8), %rax
    vmovupd (%rax), %ymm3
    # r10 + r12*8
    leaq    (%r10, %r12, 8), %rax
    vmulpd  (%rax), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %r12
    jmp     .L_vec_dot

.L_scalar_dot:
    # Reduce ymm2 to scalar: sum 4 lanes
    # ymm2 contains [d0, d1, d2, d3]
    # We need to sum all 4

    # Extract lower 128 bits
    vmovhlps %ymm2, %xmm2, %xmm3   # xmm3 = upper 64 bits? No, vmovhlps works differently
    # Let's do it properly:
    # ymm2 = [d0, d1, d2, d3] where d0 is lowest address
    # We want d0 + d1 + d2 + d3

    # Use vpermilps or just extract
    # Let's use vextractf128
    vextractf128 $1, %ymm2, %xmm3  # xmm3 = [d2, d3]
    vmovsd      (%xmm2), %xmm0_tmp # Can't do this easily

    # Better approach:
    # ymm2 = [d0, d1, d2, d3]
    # vextractf128 $1, %ymm2, %xmm3  -> xmm3 = [d2, d3]
    # vaddpd %xmm3, %xmm2, %xmm2     -> xmm2 = [d0+d2, d1+d3]
    # Now shuffle to get d0+d2+d1+d3
    # vshufps $1, %xmm2, %xmm2, %xmm2 -> [d1+d3, d0+d2, d1+d3, d0+d2]
    # vaddpd %xmm2, %xmm2, %xmm2     -> [d1+d3+d0+d2, d0+d2+d1+d3, ...]
    # Use lower double

    vextractf128 $1, %ymm2, %xmm3
    vaddpd     %xmm3, %xmm2, %xmm2
    vshufps    $1, %xmm2, %xmm2, %xmm2
    vaddpd     %xmm2, %xmm2, %xmm2
    # xmm2 now has [sum, sum, sum, sum] in the lower double (well, actually in both)
    # Actually after vaddpd %xmm2, %xmm2, %xmm2:
    # If xmm2 = [a, b] where a=d0+d2, b=d1+d3
    # vshufps $1 -> [b, a, b, a]
    # vaddpd -> [b+a, a+b, b+a, a+b]
    # So lower double = a+b = total sum
    vmovsd     %xmm2, %xmm4   # Save dot product in xmm4? But xmm0=alpha, xmm1=beta
    # Let's use a different approach. We'll compute in xmm2 and use it directly.

    # Scalar tail: k from rbx to m-1
    movq    %rbx, %rax        # rax = scalar k start
.L_scalar_tail:
    cmpq    %rsi, %rax
    jge     .L_c_update

    # d += A[i][k] * A[j][k]
    leaq    (%r8, %rax, 8), %rax
    vmulsd  (%r8, %rax, 8), (%r10, %rax, 8), %xmm2  # This is wrong, can't multiply two memory operands
    # Fix:
    # vmulsd (%r10, %rax, 8), (%r8, %rax, 8), %xmm2  # Still wrong
    # Need to load one, multiply by other
    vmulsd  (%r10, %rax, 8), (%r8, %rax, 8), %xmm2  # Invalid: two memory sources
    # Correct:
    # vloadsd (%r8, %rax, 8), %xmm5
    # vmulsd  (%r10, %rax, 8), %xmm5, %xmm5
    # vaddsd  %xmm5, %xmm2, %xmm2

    # Let me redo this. The leaq is wrong too. Let me fix:
.L_scalar_tail_fixed:
    cmpq    %rsi, %rax
    jge     .L_c_update

    # Load A[i][rax] and A[j][rax], multiply, add to xmm2
    vmulsd  (%r10, %rax, 8), (%r8, %rax, 8), %xmm5  # Still invalid!
    # x86 can't do two memory operands. Must load one.
    vloadsd_not_exist
    # OK let me just write it properly:

    # I'll use xmm5 as temp
    vloadsd (%r8, %rax, 8), %xmm5      # Pseudo, use vloadss? No, double.
    # Use: vloadsd isn't a thing. Use: vloadsd doesn't exist.
    # For double: use vloadsd? No. Use: vloadsd is not valid.
    # Use: vmovsd (%r8, %rax, 8), %xmm5
    vmovsd  (%r8, %rax, 8), %xmm5
    vmulsd  (%r10, %rax, 8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    $1, %rax
    jmp     .L_scalar_tail_fixed

.L_c_update:
    # C[i][j] = beta * C[i][j] + alpha * d
    # d is in xmm2 (lower double)
    # C[i][j] is at r9 + j*8
    leaq    (%r9, %r11, 8), %rax
    vmulsd  (%rax), %xmm1, %xmm2       # xmm2 = beta * C[i][j] + alpha * d? No
    # Actually: result = beta * C[i][j] + alpha * d
    # We have alpha in xmm0, beta in xmm1, d in xmm2
    # temp = alpha * d
    vmulsd  %xmm2, %xmm0, %xmm5        # xmm5 = alpha * d
    # result = beta * C[i][j] + alpha * d
    vmulsd  (%rax), %xmm1, %xmm2       # xmm2 = beta * C[i][j]
    vaddsd  %xmm5, %xmm2, %xmm2       # xmm2 = beta*C[i][j] + alpha*d
    vmovsd  %xmm2, (%rax)

    # Advance r10 to next row j+1
    leaq    (%r10, %rsi, 8), %r10
    addq    $1, %r11
    jmp     .L_j_loop

.L_next_i:
    # Advance to next i
    addq    $1, %rdx
    # Advance r9 (C row pointer) by n*8
    leaq    (%r9, %rdi, 8), %r9
    # Advance r8 (A row pointer) by m*8
    leaq    (%r8, %rsi, 8), %r8

    jmp     .L_outer

.L_done:
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk

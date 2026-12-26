.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Register assignment:
    # %rdi = n (input)
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8  = x
    # %r9  = y

    movq    %rdi, %rbx          # %rbx = n
    leaq    (%rbx,%rbx,8), %r12 # %r12 = n*8 (stride in bytes) -> actually n*8? Wait: each double is 8 bytes, so row stride = n*8.
    # Correct: stride = n * 8
    leaq    (%rbx,%rbx,8), %r12 # This is n*9? No: (%rbx,%rbx,8) = rbx + 8*rbx = 9*rbx. Wrong.
    # Let's do: leaq (,%rbx,8), %r12
    leaq    (,%rbx,8), %r12     # %r12 = n * 8

    movq    %rsi, %r13          # %r13 = A_row (current row of A)
    movq    %rdx, %r14          # %r14 = B_row (current row of B)

    xorq    %rax, %rax          # %rax = i (outer loop index)

.L_outer_loop:
    cmpq    %rax, %rbx
    jge     .L_outer_done

    # Initialize accumulators for A and B dot products
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = accumulator for A
    vxorpd  %ymm3, %ymm3, %ymm3   # ymm3 = accumulator for B

    xorq    %rdx, %rdx          # %rdx = j (inner loop index)

.L_inner_vector:
    cmpq    %rdx, %rbx
    jge     .L_inner_done

    # Check if at least 4 elements remain
    leaq    4(%rdx), %rsi
    cmpq    %rsi, %rbx
    jl      .L_inner_remainder  # less than 4 elements left

    # Load 4 doubles from A_row, B_row, x
    vmovupd (%r13,%rdx,8), %ymm4    # A_row[j:j+3]
    vmovupd (%r14,%rdx,8), %ymm5    # B_row[j:j+3]
    vmovupd (%r8,%rdx,8), %ymm6     # x[j:j+3]

    # FMA: accum += A_frag * x_frag, accum += B_frag * x_frag
    vfmadd231pd %ymm4, %ymm6, %ymm2   # %ymm2 = %ymm2 + %ymm6 * %ymm4
    vfmadd231pd %ymm5, %ymm6, %ymm3   # %ymm3 = %ymm3 + %ymm6 * %ymm5

    addq    $4, %rdx
    jmp     .L_inner_vector

.L_inner_remainder:
    # Scalar remainder loop
    cmpq    %rdx, %rbx
    jge     .L_inner_done

    vmovsd  (%r13,%rdx,8), %xmm4    # A_row[j]
    vmovsd  (%r14,%rdx,8), %xmm5    # B_row[j]
    vmovsd  (%r8,%rdx,8), %xmm6     # x[j]

    # Accumulate into low element of ymm2/ymm3 (lane 0)
    vfmadd231sd %xmm4, %xmm6, %xmm2   # %xmm2[0] += %xmm4 * %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm3   # %xmm3[0] += %xmm5 * %xmm6

    incq    %rdx
    jmp     .L_inner_remainder

.L_inner_done:
    # Horizontal sum of ymm2 (A dot) and ymm3 (B dot)
    # Sum ymm2 -> xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    # Now xmm2[0] = tmp[i]

    # Sum ymm3 -> xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm4, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    # Now xmm3[0] = y[i] (before alpha/beta)

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd  %xmm0, %xmm2, %xmm4     # %xmm4 = alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm5     # %xmm5 = beta * y[i]
    vaddsd  %xmm4, %xmm5, %xmm5     # %xmm5 = alpha*tmp[i] + beta*y[i]

    # Store results
    vmovsd  %xmm2, (%rcx,%rax,8)    # tmp[i] = tmp_i
    vmovsd  %xmm5, (%r9,%rax,8)     # y[i] = y_i

    # Advance row pointers
    addq    %r12, %r13              # A_row += stride
    addq    %r12, %r14              # B_row += stride

    incq    %rax
    jmp     .L_outer_loop

.L_outer_done:
    # Clean up
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv

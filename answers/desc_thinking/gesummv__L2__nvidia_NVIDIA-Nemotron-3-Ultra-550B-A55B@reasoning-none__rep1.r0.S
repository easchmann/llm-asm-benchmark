.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # System V AMD64 ABI register usage:
    # rdi = n (long)
    # rsi = alpha (double)
    # rdx = beta (double)
    # rcx = A (const double*)
    # r8  = B (const double*)
    # r9  = tmp (double*)
    # stack: x at 8(%rsp), y at 16(%rsp)

    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r12          # r12 = n
    movq 8(%rsp), %r14       # r14 = x (from stack)
    movq 16(%rsp), %r15      # r15 = y (from stack)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm1, %ymm3    # ymm3 = alpha
    vbroadcastsd %xmm2, %ymm4    # ymm4 = beta

    # Pointers
    movq %rcx, %rdi          # rdi = A
    movq %r8, %rsi           # rsi = B
    movq %r9, %rdx           # rdx = tmp

    # Loop over rows i = 0 to n-1
    xorq %rax, %rax          # rax = i = 0

.row_loop:
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = sum (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1    # ymm1 = sum (next 4 doubles)
    xorq %rbx, %rbx               # rbx = j = 0

.inner_a:
    cmpq %r12, %rbx
    jge .inner_a_done

    # Load 4 elements from A row i: A[i*n + j]
    vmovupd (%rdi, %rbx, 8), %ymm5
    # Load 4 elements from x: x[j]
    vmovupd (%r14, %rbx, 8), %ymm6
    # Multiply and accumulate
    vfmadd231pd %ymm6, %ymm3, %ymm5   # ymm5 = alpha * A_ij * x_j? Wait: vfmadd231pd a, b, c -> a = a*b + c
    # Actually we want sum += A_ij * x_j, then later multiply by alpha.
    # Better: accumulate A*x in ymm0, then multiply by alpha.
    # Let's redo: vfmadd231pd %ymm6, %ymm5, %ymm0  -> ymm0 = ymm5*ymm6 + ymm0
    # But we already did vfmadd231pd %ymm6, %ymm3, %ymm5 which is wrong.
    # Let's restart the inner loop logic.

    # We'll do a clean version below. For now, jump to corrected label.
    jmp .inner_a_corrected

.inner_a_corrected:
    # Re-initialize
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rbx, %rbx

.inner_a_loop:
    cmpq %r12, %rbx
    jge .inner_a_done

    # Check if at least 4 elements remain
    leaq 4(%rbx), %r10
    cmpq %r12, %r10
    jg .inner_a_tail

    # Vectorized: 4 doubles
    vmovupd (%rdi, %rbx, 8), %ymm5        # A[i*n + j .. j+3]
    vmovupd (%r14, %rbx, 8), %ymm6        # x[j .. j+3]
    vfmadd231pd %ymm6, %ymm5, %ymm0       # ymm0 += ymm5 * ymm6
    addq $4, %rbx
    jmp .inner_a_loop

.inner_a_tail:
    # Scalar tail
    vmovsd (%rdi, %rbx, 8), %xmm5
    vmovsd (%r14, %rbx, 8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    incq %rbx
    jmp .inner_a_loop

.inner_a_done:
    # Horizontal sum of ymm0 (4 doubles) + ymm1 (4 doubles) but we only used ymm0.
    # Actually we only used ymm0 for 4 elements at a time. But we need to sum all 4 lanes.
    # Extract and sum the 4 lanes of ymm0.
    vextractf128 $1, %ymm0, %xmm5         # high 128 bits
    vaddpd %xmm5, %xmm0, %xmm0            # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0           # horizontal add: xmm0[0]+=xmm0[1]
    vmovsd %xmm0, (%rdx, %rax, 8)         # tmp[i] = sum

    # Now compute y[i] = alpha * tmp[i] + beta * (B[i] * x)
    # We have tmp[i] in memory, but we can keep in register.
    # Load tmp[i] (which is sum_Ax)
    vmovsd (%rdx, %rax, 8), %xmm5         # xmm5 = tmp[i]
    vmulsd %xmm3, %xmm5, %xmm5            # xmm5 = alpha * tmp[i]  (xmm3 has alpha broadcast? Actually ymm3 has alpha, but xmm3 is low 64 bits)

    # Compute beta * (B[i] * x)
    vxorpd %ymm6, %ymm6, %ymm6            # ymm6 = sum_Bx (4 lanes)
    xorq %rbx, %rbx

.inner_b_loop:
    cmpq %r12, %rbx
    jge .inner_b_done

    leaq 4(%rbx), %r10
    cmpq %r12, %r10
    jg .inner_b_tail

    vmovupd (%rsi, %rbx, 8), %ymm7        # B[i*n + j .. j+3]
    vmovupd (%r14, %rbx, 8), %ymm8        # x[j .. j+3]
    vfmadd231pd %ymm8, %ymm7, %ymm6       # ymm6 += ymm7 * ymm8
    addq $4, %rbx
    jmp .inner_b_loop

.inner_b_tail:
    vmovsd (%rsi, %rbx, 8), %xmm7
    vmovsd (%r14, %rbx, 8), %xmm8
    vmulsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    incq %rbx
    jmp .inner_b_loop

.inner_b_done:
    # Horizontal sum of ymm6
    vextractf128 $1, %ymm6, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    # Now xmm6[0] = sum_Bx
    vmulsd %xmm4, %xmm6, %xmm6            # beta * sum_Bx (xmm4 has beta)
    vaddsd %xmm6, %xmm5, %xmm5            # alpha*tmp[i] + beta*sum_Bx
    vmovsd %xmm5, (%r15, %rax, 8)         # y[i] = result

    # Next row
    incq %rax
    addq %r12, %rdi       # A += n*8 (next row)
    addq %r12, %rsi       # B += n*8
    cmpq %r12, %rax
    jl .row_loop

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv


.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r10          # r10 = n
    vmovq   %xmm0, %xmm2        # xmm2 = alpha (scalar)
    vmovq   %xmm1, %xmm3        # xmm3 = beta  (scalar)

    movq    %rsi, %r12          # r12 = A_row (current row of A)
    movq    %rdx, %r13          # r13 = B_row (current row of B)
    movq    %r8,  %r14          # r14 = x_ptr (base of x)
    movq    %rcx, %r15          # r15 = tmp_ptr (base of tmp)
    # r9 = y_ptr (base of y) stays in r9

    # Precompute row stride in bytes (n * 8) and vector loop count
    movq    %r10, %rax
    shlq    $3, %rax            # rax = row_stride = n * 8
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = n_vec (largest multiple of 4 <= n)
    movq    %r10, %r8
    subq    %r11, %r8           # r8 = n_rem (n % 4, constant for all rows)

    xorq    %rbx, %rbx          # rbx = i (outer loop index)

.outer_loop:
    # Zero vector accumulators for A*x and B*x
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = acc_A (tmp_i)
    vxorpd  %ymm1, %ymm1, %ymm1     # ymm1 = acc_B (y_i)

    xorq    %rcx, %rcx          # rcx = j (inner loop index)

.inner_vec_loop:
    # Load 4 doubles from x, A_row, B_row (unaligned)
    vmovupd (%r14,%rcx,8), %ymm4        # x[j:j+3]
    vmovupd (%r12,%rcx,8), %ymm5        # A[i, j:j+3]
    vmovupd (%r13,%rcx,8), %ymm6        # B[i, j:j+3]

    # FMA: acc_A += A * x, acc_B += B * x
    vfmadd231pd %ymm5, %ymm4, %ymm0
    vfmadd231pd %ymm6, %ymm4, %ymm1

    addq    $4, %rcx
    cmpq    %r11, %rcx
    jne     .inner_vec_loop

    # Horizontal sum of ymm0 (acc_A) -> xmm0 (scalar tmp_i)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0[0] = sum of 4 elements

    # Horizontal sum of ymm1 (acc_B) -> xmm1 (scalar y_i)
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1        # xmm1[0] = sum of 4 elements

    # Remainder loop (scalar)
    testq   %r8, %r8
    jz      .remainder_done

    movq    %r8, %rdx           # rdx = remainder counter (per row)

.remainder_loop:
    vmovsd  (%r14,%rcx,8), %xmm4       # x[j]
    vmovsd  (%r12,%rcx,8), %xmm5       # A[i,j]
    vmovsd  (%r13,%rcx,8), %xmm6       # B[i,j]

    vfmadd231sd %xmm5, %xmm4, %xmm0    # tmp_i += A[i,j] * x[j]
    vfmadd231sd %xmm6, %xmm4, %xmm1    # y_i   += B[i,j] * x[j]

    incq    %rcx
    decq    %rdx
    jnz     .remainder_loop

.remainder_done:
    # xmm0 = tmp_i, xmm1 = y_i
    # Compute y[i] = alpha * tmp_i + beta * y_i
    vmovq   %xmm0, %xmm4               # save tmp_i in xmm4
    vmulsd  %xmm2, %xmm0, %xmm0        # alpha * tmp_i
    vmulsd  %xmm3, %xmm1, %xmm1        # beta * y_i
    vaddsd  %xmm1, %xmm0, %xmm0        # y_i = alpha*tmp_i + beta*y_i

    # Store results
    vmovq   %xmm0, (%r9,%rbx,8)        # y[i]
    vmovq   %xmm4, (%r15,%rbx,8)       # tmp[i]

    # Advance to next row
    addq    %rax, %r12                 # A_row += row_stride
    addq    %rax, %r13                 # B_row += row_stride

    incq    %rbx
    cmpq    %r10, %rbx
    jne     .outer_loop

    # Clean up AVX state
    vzeroupper

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size gesummv, .-gesummv

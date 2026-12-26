.text
.globl trmm
.align 16
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          # m
    movq %rsi, %r14          # n
    movsd %xmm0, -8(%rsp)    # alpha (spill to stack)
    movq %rdx, %r12          # A base
    movq %rcx, %r13          # B base

    # Precompute strides in bytes
    imulq $8, %r15, %r8      # stride_A = m * 8
    imulq $8, %r14, %r9      # stride_B = n * 8

    xorq %rbp, %rbp          # i = 0

.outer_loop:
    cmpq %r15, %rbp
    jge .outer_done

    # B_i_ptr = B + i * stride_B
    imulq %r9, %rbp, %rbx
    addq %r13, %rbx          # rbx = B_i_ptr (base of row i of B)

    # A_k_ptr for k = i+1: A + (i+1)*stride_A + i*8
    leaq (%r12,%rbp,8), %rsi     # A + i*8
    addq %r8, %rsi               # A + i*8 + stride_A = A[(i+1)*m + i]

    # B_k_ptr for k = i+1: B + (i+1)*stride_B
    leaq (%rbx,%r9), %r11        # B_i_ptr + stride_B

    # k_count = m - i - 1
    movq %r15, %r10
    subq %rbp, %r10
    subq $1, %r10
    jle .no_k_loop

    # n_vec = n / 4, n_rem = n % 4
    movq %r14, %rcx
    shrq $2, %rcx                # rcx = n_vec (number of 4-element vectors)
    movq %r14, %rdx
    andq $3, %rdx                # rdx = n_rem (remaining elements 0..3)

.k_loop:
    # Load A[k*m + i] (scalar) and broadcast to ymm4
    vmovsd (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4    # ymm4 = [aik, aik, aik, aik]

    # Vectorized loop over j (4 doubles per iteration)
    xorq %rax, %rax              # rax = byte offset into row (0, 32, 64, ...)
    testq %rcx, %rcx
    jz .scalar_j_loop

.j_vec_loop:
    vmovupd (%rbx,%rax,8), %ymm0     # Load B[i, j:j+4]
    vmovupd (%r11,%rax,8), %ymm1     # Load B[k, j:j+4]
    vmulpd %ymm4, %ymm1, %ymm1       # ymm1 = aik * B[k, j:j+4]
    vaddpd %ymm1, %ymm0, %ymm0       # ymm0 = B[i, j:j+4] + aik * B[k, j:j+4]
    vmovupd %ymm0, (%rbx,%rax,8)     # Store B[i, j:j+4]
    addq $32, %rax                   # Advance by 4*8 bytes
    decq %rcx
    jne .j_vec_loop

.scalar_j_loop:
    testq %rdx, %rdx
    jz .j_done
    # rax is byte offset (multiple of 32). Convert to element index.
    movq %rax, %rdi
    shrq $3, %rdi                # rdi = element index (multiple of 4)
    movq %rdx, %rcx              # rcx = n_rem (reuse rcx as counter)

.scalar_loop:
    vmovsd (%rbx,%rdi,8), %xmm0      # Load B[i, j]
    vmovsd (%r11,%rdi,8), %xmm1      # Load B[k, j]
    vmulsd %xmm4, %xmm1, %xmm1       # aik * B[k, j]
    vaddsd %xmm1, %xmm0, %xmm0       # B[i, j] + ...
    vmovsd %xmm0, (%rbx,%rdi,8)      # Store B[i, j]
    incq %rdi
    decq %rcx
    jne .scalar_loop

.j_done:
    addq %r8, %rsi               # Next row of A (k++)
    addq %r9, %r11               # Next row of B (k++)
    decq %r10
    jne .k_loop

    # Restore n_vec, n_rem for alpha scaling
    movq %r14, %rcx
    shrq $2, %rcx
    movq %r14, %rdx
    andq $3, %rdx
    jmp .alpha_scale

.no_k_loop:
    # No inner loop (m-i-1 <= 0), just scale by alpha
    movq %r14, %rcx
    shrq $2, %rcx
    movq %r14, %rdx
    andq $3, %rdx

.alpha_scale:
    # Multiply row i by alpha
    movsd -8(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5    # ymm5 = [alpha, alpha, alpha, alpha]

    xorq %rax, %rax              # rax = byte offset
    testq %rcx, %rcx
    jz .alpha_scalar

.alpha_vec_loop:
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $32, %rax
    decq %rcx
    jne .alpha_vec_loop

.alpha_scalar:
    testq %rdx, %rdx
    jz .alpha_done
    movq %rax, %rdi
    shrq $3, %rdi                # rdi = element index
    movq %rdx, %rcx              # rcx = n_rem

.alpha_scalar_loop:
    vmovsd (%rbx,%rdi,8), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rdi,8)
    incq %rdi
    decq %rcx
    jne .alpha_scalar_loop

.alpha_done:
    incq %rbp                    # i++
    jmp .outer_loop

.outer_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

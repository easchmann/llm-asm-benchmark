.section .text
.globl bicg
.type bicg, @function
.align 16
bicg:
    # System V AMD64 ABI calling convention:
    # RDI = m (long)
    # RSI = n (long)
    # RDX = A (const double*)
    # RCX = s (double*)
    # R8  = q (double*)
    # R9  = p (const double*)
    # [RSP+8] = r (const double*)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r10       # m
    movq %rsi, %r11       # n
    movq %rdx, %r12       # A
    movq %rcx, %r13       # s
    movq %r8, %r14        # q
    movq %r9, %r15        # p
    movq 16(%rbp), %r8    # r (from stack)

    # Zero initialize s (size m) and q (size n)
    # Use AVX 32-byte stores (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0

    # Zero s
    movq %r10, %rax
    testq %rax, %rax
    jz .L_zero_q
    movq %r13, %rdi
.L_zero_s_loop:
    cmpq $4, %rax
    jb .L_zero_s_rem
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rax
    jmp .L_zero_s_loop
.L_zero_s_rem:
    testq %rax, %rax
    jz .L_zero_q
    vmovsd %xmm0, (%rdi)
    decq %rax
    jz .L_zero_q
    vmovsd %xmm0, 8(%rdi)
    decq %rax
    jz .L_zero_q
    vmovsd %xmm0, 16(%rdi)

.L_zero_q:
    movq %r11, %rax
    testq %rax, %rax
    jz .L_compute_start
    movq %r14, %rdi
.L_zero_q_loop:
    cmpq $4, %rax
    jb .L_zero_q_rem
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rax
    jmp .L_zero_q_loop
.L_zero_q_rem:
    testq %rax, %rax
    jz .L_compute_start
    vmovsd %xmm0, (%rdi)
    decq %rax
    jz .L_compute_start
    vmovsd %xmm0, 8(%rdi)
    decq %rax
    jz .L_compute_start
    vmovsd %xmm0, 16(%rdi)

.L_compute_start:
    # Compute q = A * p  (q size n, A n x m, p size m)
    # Compute s = A^T * r (s size m, A^T m x n, r size n)
    # We interleave the computation: for each row i of A:
    #   Load p elements, compute dot with A[i], store to q[i]
    #   Multiply A[i] by r[i], accumulate into s

    testq %r11, %r11
    jz .L_done

    xorq %rax, %rax               # row index i
    movq %r10, %rcx               # m (cols)
    movq %r12, %rdx               # A base
    movq %r15, %rsi               # p base
    movq %r8, %rdi                # r base
    movq %r13, %r9                # s base
    movq %r14, %r10               # q base

.L_row_loop:
    # Check if m >= 4 for vectorized loop
    cmpq $4, %rcx
    jb .L_row_scalar

    # Vectorized inner loop (process 4 columns at a time)
    vxorpd %ymm1, %ymm1, %ymm1    # accumulator for q[i]
    vxorpd %ymm2, %ymm2, %ymm2    # not used, but keep
    xorq %rbx, %rbx               # col index j

.L_vec_inner:
    vmovupd (%rdx), %ymm3         # A[i][j:j+3]
    vmovupd (%rsi), %ymm4         # p[j:j+3]
    vmulpd %ymm4, %ymm3, %ymm3    # A * p
    vaddpd %ymm3, %ymm1, %ymm1    # accumulate q[i]

    # Load r[i] broadcast
    vbroadcastsd (%rdi), %ymm5    # r[i] in all lanes
    vmulpd %ymm5, %ymm3, %ymm3    # A * r[i]
    vaddpd %ymm3, (%r9), %ymm3    # accumulate s[j:j+3]
    vmovupd %ymm3, (%r9)

    addq $32, %rdx                # A += 4*8
    addq $32, %rsi                # p += 4*8
    addq $32, %r9                 # s += 4*8
    subq $4, %rcx
    jnb .L_vec_inner

    # Horizontal sum of ymm1 for q[i]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)          # store q[i]

    jmp .L_row_next

.L_row_scalar:
    # Scalar remainder for m % 4 != 0
    vxorpd %xmm1, %xmm1, %xmm1    # accumulator for q[i]
    xorq %rbx, %rbx
.L_scalar_inner:
    testq %rcx, %rcx
    jz .L_scalar_done
    vmovsd (%rdx), %xmm3          # A[i][j]
    vmovsd (%rsi), %xmm4          # p[j]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1    # q[i] accum

    vmovsd (%rdi), %xmm5          # r[i]
    vmulsd %xmm5, %xmm3, %xmm3    # A * r[i]
    vaddsd %xmm3, (%r9), %xmm3    # s[j] accum
    vmovsd %xmm3, (%r9)

    addq $8, %rdx
    addq $8, %rsi
    addq $8, %r9
    decq %rcx
    jmp .L_scalar_inner

.L_scalar_done:
    vmovsd %xmm1, (%r10)          # store q[i]

.L_row_next:
    addq $8, %rdi                 # r += 1
    addq $8, %r10                 # q += 1
    incq %rax
    cmpq %r11, %rax
    jne .L_row_loop_restart
    jmp .L_done

.L_row_loop_restart:
    # Reset pointers for next row
    movq %r10, %rcx               # m
    movq %r12, %rdx
    leaq (%rdx,%rax,8), %rdx      # A + i*m*8 (but rdx was advanced, so recalc)
    # Actually, better to keep A_base and compute offset
    movq %r12, %rdx               # A base
    leaq (%rdx,%rax,8), %rdx      # A + i*8? No, row-major: row i starts at A + i*m*8
    # We need to multiply i by m. Use imul.
    movq %rax, %rbx
    imulq %r10, %rbx              # i * m
    leaq (%r12,%rbx,8), %rdx      # A + i*m*8
    movq %r15, %rsi               # p base
    movq %r13, %r9                # s base
    movq %r8, %rdi                # r base
    addq %rax, %rdi               # r + i
    movq %r14, %r10               # q base
    addq %rax, %r10               # q + i
    jmp .L_row_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg

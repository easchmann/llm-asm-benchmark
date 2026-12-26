.section .text
.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Function arguments:
    # %rdi = m (long)
    # %rsi = n (long)
    # %rdx = A (const double*)
    # %rcx = s (double*)
    # %r8  = q (double*)
    # %r9  = p (const double*)
    # 8(%rbp) = r (const double*)

    movq %rdi, %r10       # %r10 = m
    movq %rsi, %r12       # %r12 = n
    movq %rdx, %r13       # %r13 = A
    movq %rcx, %r14       # %r14 = s
    movq %r8, %r15        # %r15 = q
    movq %r9, %rbx        # %rbx = p
    movq 8(%rbp), %r11    # %r11 = r

    # --- Phase 1: Initialize s[0..m-1] = 0.0 ---
    testq %r10, %r10
    jle .L_init_done      # m >= 1 per spec, but safe check
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r10, %rcx       # counter = m
    movq %r14, %rdi       # dest = s

.L_init_vec:
    cmpq $4, %rcx
    jl .L_init_scalar
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .L_init_vec

.L_init_scalar:
    testq %rcx, %rcx
    je .L_init_done
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jne .L_init_scalar

.L_init_done:
    # --- Phase 2: Main computation ---
    # q[i] = sum_j A[i][j] * p[j]
    # s[j] += r[i] * A[i][j]
    testq %r12, %r12
    jle .L_end_function   # n >= 1 per spec

    xorq %rax, %rax       # row index i = 0
    movq %r10, %r8        # save m to %r8 (non-volatile in loop)

.L_outer_loop:
    # Load r[i]
    vmovsd (%r11,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3  # %ymm3 = [r[i], r[i], r[i], r[i]]

    # Initialize q[i] accumulator
    vxorpd %ymm4, %ymm4, %ymm4  # %ymm4 = q_acc (4 doubles)

    xorq %rdx, %rdx       # column index j = 0
    movq %r13, %rsi       # A_row_base = A + i*m (updated per row)
    addq %rax, %rsi       # %rsi = A + i (temp)
    imulq %r10, %rsi      # %rsi = A + i*m
    movq %rbx, %rdi       # p_base = p
    movq %r14, %rcx       # s_base = s

.L_inner_loop:
    # Remaining columns
    movq %r8, %r9
    subq %rdx, %r9        # rem = m - j
    cmpq $4, %r9
    jl .L_inner_tail

    # Vectorized body (4 doubles)
    vmovupd (%rsi,%rdx,8), %ymm0     # A_ij
    vmovupd (%rdi,%rdx,8), %ymm1     # p_j
    vfmadd231pd %ymm1, %ymm0, %ymm4  # q_acc += A_ij * p_j
    vfmadd231pd %ymm3, %ymm0, (%rcx,%rdx,8) # s[j] += r[i] * A_ij
    addq $4, %rdx
    jmp .L_inner_loop

.L_inner_tail:
    testq %r9, %r9
    je .L_row_done

    # Scalar tail (1, 2, or 3 elements)
    vmovsd (%rsi,%rdx,8), %xmm0      # A_ij
    vmovsd (%rdi,%rdx,8), %xmm1      # p_j
    vfmadd231sd %xmm1, %xmm0, %xmm4  # q_acc[0] += ...
    vfmadd231sd %xmm3, %xmm0, (%rcx,%rdx,8) # s[j] += ...
    incq %rdx
    decq %r9
    jne .L_inner_tail

.L_row_done:
    # Horizontal sum of %ymm4 (q_acc) -> scalar for q[i]
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%r15,%rax,8)      # q[i] = sum

    incq %rax
    cmpq %r12, %rax
    jne .L_outer_loop

.L_end_function:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg

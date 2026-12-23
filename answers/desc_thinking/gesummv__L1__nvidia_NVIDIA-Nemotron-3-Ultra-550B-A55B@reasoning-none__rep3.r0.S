.section .text
.global gesummv
.type gesummv, @function
gesummv:
    # Register usage (System V ABI):
    # RDI = n (long)
    # RSI = alpha (double) - passed in XMM1
    # RDX = beta (double)  - passed in XMM2
    # RCX = A (const double*)
    # R8  = B (const double*)
    # R9  = tmp (double*)
    # Stack: x (const double*) at 8(%rsp), y (double*) at 16(%rsp)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %r13        # r13 = n
    movq    %rcx, %r14        # r14 = A
    movq    %r8,  %r15        # r15 = B
    movq    %r9,  %r12        # r12 = tmp
    movq    8(%rsp), %r10     # r10 = x (accounting for 6 pushes * 8 = 48 bytes, so 8+48=56? Wait)
    # Stack layout after pushes:
    # 0(%rsp) = r15
    # 8(%rsp) = r14
    # 16(%rsp) = r13
    # 24(%rsp) = r12
    # 32(%rsp) = rbx
    # 40(%rsp) = rbp
    # Return address at 48(%rsp)
    # 1st stack arg (x) at 56(%rsp)
    # 2nd stack arg (y) at 64(%rsp)
    movq    56(%rsp), %r10    # r10 = x
    movq    64(%rsp), %r11    # r11 = y

    # Broadcast alpha and beta to YMM registers
    vmovsd  %xmm1, %xmm3      # xmm3 = alpha
    vbroadcastsd %xmm3, %ymm3 # ymm3 = [alpha, alpha, alpha, alpha]
    vmovsd  %xmm2, %xmm4      # xmm4 = beta
    vbroadcastsd %xmm4, %ymm4 # ymm4 = [beta, beta, beta, beta]

    # Main loop over rows i
    xorq    %rax, %rax        # i = 0
.L_outer_loop:
    cmpq    %r13, %rax
    jge     .L_done

    # Initialize accumulators for A*x and B*x
    vxorpd  %ymm0, %ymm0, %ymm0   # sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # sumB = 0

    # Inner loop over j (vectorized by 4)
    xorq    %rcx, %rcx        # j = 0
.L_inner_loop:
    cmpq    %r13, %rcx
    jge     .L_inner_done

    # Load 4 elements of x
    vmovupd (%r10, %rcx, 8), %ymm5   # x[j:j+3]

    # Load 4 elements of A[i][j:j+3]
    # A[i] starts at r14 + i*n*8. Index = i*n*8 + j*8 = (r14 + rax*r13*8) + rcx*8
    leaq    (%r14, %rax, 8), %rdx    # rdx = A + i*8 (wrong, need i*n*8)
    # Better: compute row base once outside inner loop.
    # Let's restructure: compute rowA = A + i*n, rowB = B + i*n before inner loop.

    # We'll move row base calculation outside. For now, assume we fix it.
    # Let's restart inner loop logic with row pointers.

    jmp     .L_restart_inner

.L_restart_inner:
    # This label is just to allow jumping back after fixing registers.
    # Actually, let's rewrite the loop structure cleanly.

    # We need to compute row pointers for A and B.
    # rowA = A + i * n
    # rowB = B + i * n
    # Since n is in r13, i in rax.
    # We can compute byte offset: i * n * 8.
    # Use lea with scaling? No, n is variable. Use imul.
    # But imul is slow. We can maintain running row pointers.
    # rowA starts at A, increments by n*8 each outer iteration.
    # rowB starts at B, increments by n*8 each outer iteration.

    # Let's use rbp for rowA, rbx for rowB.
    # Initialize before outer loop.
    jmp .L_setup_done

.L_outer_loop_restart:
    # Outer loop body starts here
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rcx, %rcx
.L_inner_loop_vec:
    cmpq    %r13, %rcx
    jge     .L_inner_loop_vec_done

    # Load x[j..j+3]
    vmovupd (%r10, %rcx, 8), %ymm5

    # Load A[rowA + j]
    vmovupd (%rbp, %rcx, 8), %ymm6
    # Load B[rowB + j]
    vmovupd (%rbx, %rcx, 8), %ymm7

    # sumA += A * x
    vfmadd231pd %ymm5, %ymm6, %ymm0
    # sumB += B * x
    vfmadd231pd %ymm5, %ymm7, %ymm1

    addq    $4, %rcx
    jmp     .L_inner_loop_vec

.L_inner_loop_vec_done:
    # Horizontal sum of ymm0 (sumA) and ymm1 (sumB)
    # sumA
    vhaddpd %ymm0, %ymm0, %ymm0       # [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm5  # swap halves -> [a2+a3, a0+a1, ...]
    vaddpd  %ymm5, %ymm0, %ymm0       # [sumA, sumA, sumA, sumA]
    vmovsd  %xmm0, (%r12, %rax, 8)    # tmp[i] = sumA

    # sumB
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    # Now ymm1 has [sumB, sumB, sumB, sumB] in low 128
    # Compute y[i] = alpha * tmp[i] + beta * sumB
    # alpha is in ymm3 (broadcast), beta in ymm4
    # tmp[i] is in xmm0 (low 64 of ymm0). Broadcast it?
    vbroadcastsd %xmm0, %ymm5         # ymm5 = [tmp[i], ...]
    # ymm3 = alpha, ymm4 = beta
    # y = alpha * tmp + beta * sumB
    vmulpd  %ymm3, %ymm5, %ymm5       # alpha * tmp
    vfmadd231pd %ymm4, %ymm1, %ymm5   # + beta * sumB
    vmovsd  %xmm5, (%r11, %rax, 8)    # y[i] = result

    # Increment row pointers for next row
    leaq    (%rbp, %r13, 8), %rbp     # rowA += n*8
    leaq    (%rbx, %r13, 8), %rbx     # rowB += n*8

    incq    %rax
    cmpq    %r13, %rax
    jl      .L_outer_loop_restart

    jmp     .L_done

.L_setup_done:
    # Setup row pointers
    movq    %r14, %rbp        # rowA = A
    movq    %r15, %rbx        # rowB = B
    xorq    %rax, %rax        # i = 0
    jmp     .L_outer_loop_restart

.L_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv

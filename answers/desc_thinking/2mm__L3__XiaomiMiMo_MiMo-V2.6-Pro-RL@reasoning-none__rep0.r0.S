    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Save callee-saved registers.
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $120, %rsp               # scratch space
    vmovsd %xmm2, 16(%rsp)        # save alpha
    vmovsd %xmm3, 8(%rsp)         # save beta
    movq %rdi, (%rsp)             # save ni
    movq %rsi, 24(%rsp)           # save nj
    movq %rdx, 32(%rsp)           # save nk
    movq %rcx, 40(%rsp)           # save nl

    # D_i = beta * D_i for all i
    vbroadcastsd 8(%rsp), %ymm8
    movq (%rsp), %rdi             # ni
    movq 40(%rsp), %rsi           # nl
    movq %rdi, %rax
    imulq %rsi, %rax              # total count
    movq 72(%rsp), %r8            # D
    xorq %rcx, %rcx
LBL_SCALE_D:
    vmovups (%r8, %rcx, 8), %ymm0
    vmulpd %ymm8, %ymm0, %ymm1
    vmovups %ymm1, (%r8, %rcx, 8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jle LBL_SCALE_D
    vxorpd %ymm0, %ymm0, %ymm0

    # Copy loop (D -> tmp / C / B)
    movq $3, %rbp                 # index of source (D, C, B)
LBL_COPY:
    movq %rbp, %rbx
    negq %rbx                     # -index
    addq $6, %rbx                 # 6 - index (destination scope)
    
    # Compute destination pointer
    movq %rbx, %rax
    addq %rbx, %rax               # 2 * (6 - index)
    movq 56(%rsp, %rax, 8), %rbx  # destination pointer
    
    # Compute source pointer (D, C, B)
    movq %rbp, %rax
    addq %rbp, %rax
    movq 64(%rsp, %rax, 8), %rdi  # source pointer
    
    # Compute total copy count based on mat_scope
    # index 3: ni * nl, index 4: nj * nl, index 5: nk * nj
    movq $1, %r9                  # initialized mat_scope_by
    movq %rbp, %rcx
    subq $3, %rcx                 # raw scope
    testq %rcx, %rcx
    js LBL_COPY_GO
    # Evaluate scope manually to avoid conditional shifts
    movq $2, %r9
    testq %rcx, %rcx
    cmovzq %r9, %r9
    cmpq $1, %rcx
    cmovgq %r9, %r9
    # Actual manual computation:
    movq $1, %rax
    cmpq $1, %rcx
    jl LBL_SCOPE_DONE
    je LBL_SCOPE_1
    movq $5, %rax
    jmp LBL_SCOPE_DONE
LBL_SCOPE_1:
    movq $2, %rax
LBL_SCOPE_DONE:
    # Compute total = mat_dim * (target_dim * mat_scope_by)
    # mat_dim for index 3 is ni, 4 is nj, 5 is nk
    movq %rbp, %rdx
    subq $3, %rdx
    movq (%rsp), %rsi             # ni
    testq %rdx, %rdx
    cmovnzq 24(%rsp), %rsi        # if (index != 3) use nj
    movq %rdx, %rcx
    cmpq $1, %rcx
    cmovgq 32(%rsp), %rsi         # if (index > 3) use nk
    
    # target_dim: index 3 -> nl, 4 -> nl, 5 -> nj
    movq 40(%rsp), %r13           # nl
    cmpq $3, %rbp
    cmovgq 24(%rsp), %r13         # if (index > 3) use nj
    
    movq %r13, %r12
    imulq %rax, %r12              # target_dim * mat_scope_by (loop bound)
    imulq %rsi, %r12              # total = total_base * loop_bound
    
    xorq %rcx, %rcx
LBL_COPY_GO:
    movq %r12, %r10
    subq $4, %r10
    js LBL_COPY_TAIL
LBL_COPY_VEC:
    vmovups (%rdi, %rcx, 8), %ymm0
    vmovups %ymm0, (%rbx, %rcx, 8)
    addq $4, %rcx
    cmpq %r10, %rcx
    jle LBL_COPY_VEC
    addq $4, %r10
    cmpq %r10, %rcx
    jge LBL_NEXT_COPY
    subq $4, %rcx
LBL_COPY_TAIL:
    addq $4, %rcx
    cmpq %r12, %rcx
    jge LBL_NEXT_COPY
LBL_COPY_SCLR:
    vmovsd (%rdi, %rcx, 8), %xmm0
    vmovsd %xmm0, (%rbx, %rcx, 8)
    addq $1, %rcx
    cmpq %r12, %rcx
    jl LBL_COPY_SCLR
LBL_NEXT_COPY:
    subq $1, %rbp
    cmpq $2, %rbp
    jge LBL_COPY

    # MAIN LOOP: tmp = alpha * A * B
    movq (%rsp), %r15             # i
    imulq 24(%rsp), %r15          # ni * nj
    xorq %r8, %r8                 # k
    vbroadcastsd 16(%rsp), %ymm10 # alpha
LBL_K:
    xorq %rcx, %rcx               # rcx = i * nj (counter)
LBL_I:
    movq %rcx, %rax
    xorq %rdx, %rdx
    divq 24(%rsp)                 # rdx = j
    # A_ptr = A + (nhvp * nk + k) * 8
    movq %rax, %rdi
    imulq 32(%rsp), %rdi
    addq %r8, %rdi
    addq 48(%rsp), %rdi
    vmovsd (%rdi), %xmm0
    vmulpd %ymm10, %ymm0, %ymm0

    # B_ptr = B + (k * nj + j) * 8
    movq 24(%rsp), %rdi
    imulq %r8, %rdi
    addq %rdx, %rdi
    addq 56(%rsp), %rdi
    vmovupd (%rdi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    
    # tmp_ptr = tmp + (i * nj + j) * 8
    addq 40(%rsp), %rcx
    vmovupd 48(%rsp, %rcx), %ymm2
    vaddpd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, 48(%rsp, %rcx)
    
    addq $4, %rcx
    cmpq %r15, %rcx
    jl LBL_I
    
    addq $1, %r8
    cmpq 32(%rsp), %r8
    jl LBL_K

    # MAIN LOOP 2: D += tmp * C
    movq (%rsp), %r15             # i
    imulq 40(%rsp), %r15          # ni * nl
    xorq %r8, %r8                 # k
LBL_K2:
    xorq %rcx, %rcx               # rcx = i * nl (counter)
    movq 24(%rsp), %r14           # nj
    imulq %r8, %r14               # k * nj
LBL_I2:
    movq %rcx, %rax
    xorq %rdx, %rdx
    divq 40(%rsp)                 # rdx = l
    
    # tmp_ptr = tmp + (nhvp * nj + k) * 8
    movq %rax, %rdi
    imulq 24(%rsp), %rdi
    addq %r8, %rdi
    addq 40(%rsp), %rdi
    vmovsd (%rdi), %xmm0
    
    # C_ptr = C + (k * nl + l) * 8
    movq %rdx, %rdi
    addq %r14, %rdi
    addq 64(%rsp), %rdi
    vmovupd (%rdi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    
    # D_ptr = D + (i * nl + l) * 8
    addq 72(%rsp), %rcx
    vmovupd (%rcx), %ymm2
    vaddpd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%rcx)
    
    addq $4, %rcx
    cmpq %r15, %rcx
    jl LBL_I2
    
    addq $1, %r8
    cmpq 32(%rsp), %r8
    jl LBL_K2

    # Clean up and return
    vxorpd %ymm8, %ymm8, %ymm8
    addq $120, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

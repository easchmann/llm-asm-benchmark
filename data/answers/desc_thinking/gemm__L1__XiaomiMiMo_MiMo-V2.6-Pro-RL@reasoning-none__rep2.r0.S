        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        # System V Calling Convention:
        # rdi = ni, rsi = nj, rdx = nk
        # xmm0 = alpha, xmm1 = beta
        # rcx = C, r8 = A, r9 = B

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp              # Space for saved arguments

        # Save arguments to stack (Args 7+ are passed on stack, but prompt implies 
        # we have everything up to r9. Actually C, A, B are 6, 7, 8 args.
        # C -> rcx, A -> r8, B -> r9.
        # We will spill these to memory because we run out of registers.

        vmovsd  %xmm0, 0(%rsp)          # Save alpha
        vmovsd  %xmm1, 8(%rsp)          # Save beta
        movq    %rcx, 16(%rsp)          # Save C
        movq    %r8, 24(%rsp)           # Save A
        movq    %r9, 32(%rsp)           # Save B
        movq    %rdi, 40(%rsp)          # Save ni
        movq    %rsi, 48(%rsp)          # Save nj
        movq    %rdx, 56(%rsp)          # Save nk

        # We will use a block-based approach if we want high performance,
        # but the prompt defines the algorithm loops specifically:
        #   for i: apply beta, then for k: for j: C[i][j] += ...
        # The prompt does not ask to change the algorithm, just implement it.
        # However, to make it linear for the CPU:
        # 1. Scale row i: C[i][j] *= beta
        # 2. Loop k over 0..nk-1
        # 3. Loop j over 0..nj-1

        xor     %r12, %r12              # r12 = i = 0
.L_i_loop:
        # Check i < ni
        cmpq    40(%rsp), %r12
        jge     .L_end

        # r13 = &C[i][0] = C + i * nj * 8
        movq    %r12, %rax
        imulq   48(%rsp), %rax          # rax = i * nj
        leaq    (%rax, %rax, 2), %rax   # Unused scaling logic (safe cleanup below)
        # Actually simpler: C + (i * nj) * 8
        movq    %r12, %rax
        imulq   48(%rsp), %rax          # rax = i * nj
        shlq    $3, %rax                # rax = i * nj * 8
        addq    16(%rsp), %rax          # rax = &C[i][0]
        movq    %rax, %r15              # r15 = PTR_Ci

        # Scaling loop: C[i][j] = beta * C[i][j]
        # Load beta into ymm0
        vbroadcastsd 8(%rsp), %ymm0

        movq    48(%rsp), %rcx          # rcx = nj
        movq    %r15, %rdi              # rdi = Ptr
        xor     %rdx, %rdx              # j = 0

        # Vectorized Scaling Loop
        cmpq    $4, %rcx
        jl      .L_scale_scalar

.L_scale_vec:
        vmovupd (%rdi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        addq    $32, %rdi
        addq    $4, %rdx
        # Check remaining
        movq    %rcx, %rbx
        subq    %rdx, %rbx
        cmpq    $4, %rbx
        jge     .L_scale_vec

.L_scale_scalar:
        cmpq    %rcx, %rdx
        jge     .L_scaling_done
        
        # Remainder
        movq    8(%rsp), %xmm2          # Load beta (scalar)
.L_scale_rem:
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        addq    $8, %rdi
        inc     %rdx
        cmpq    %rcx, %rdx
        jl      .L_scale_rem

.L_scaling_done:
        # Matrix Multiply Loops
        # A base = r8 + i * nk * 8
        movq    24(%rsp), %r14          # r14 = A base
        movq    %r12, %rax
        imulq   56(%rsp), %rax          # rax = i * nk
        shlq    $3, %rax
        addq    %rax, %r14              # r14 = A[i][0]

        movq    56(%rsp), %r10          # r10 = nk (k loop counter)

        # Load B Base and nj into registers for inner loop
        movq    32(%rsp), %r11          # r11 = B base
        movq    48(%rsp), %r13          # r13 = nj

.L_k_loop:
        testq   %r10, %r10
        jle     .L_next_i

        # Fetch A[i][k]
        vmovsd  (%r14), %ymm1           # Scalar broadcast of value
        vmulsd  0(%rsp), %ymm1, %ymm1   # Multiply by alpha -> ymm1 contains alpha*A[i][k]
        vbroadcastsd %xmm1, %ymm3       # ymm3 = scale factor

        # B Row Start: B[k][0] = B + k * nj * 8
        # We can track B pointer incrementally
        # But k is not tracked in a register creating B ptr.
        # Let's keep a running pointer for B, r11.
        
        movq    %r15, %rdi              # rdi = ptr C[i][j]
        movq    %r11, %rbx              # rbx = ptr B[k][j]
        movq    %r13, %rcx              # rcx = nj
        xor     %rdx, %rdx              # j = 0

        # Vectorized Inner Loop
        cmpq    $4, %rcx
        jl      .L_inner_scalar

.L_inner_vec:
        vmovupd (%rdi), %ymm0           # C values
        vmovupd (%rbx), %ymm2           # B values
        vmulpd  %ymm3, %ymm2, %ymm2     # scaled = scale * B
        vaddpd  %ymm2, %ymm0, %ymm0     # C += scaled
        vmovupd %ymm0, (%rdi)

        addq    $32, %rdi
        addq    $32, %rbx
        addq    $4, %rdx

        movq    %rcx, %rbp
        subq    %rdx, %rbp
        cmpq    $4, %rbp
        jge     .L_inner_vec

.L_inner_scalar:
        cmpq    %rcx, %rdx
        jge     .L_inner_done

.L_inner_rem:
        vmovsd  (%rdi), %ymm0
        vmovsd  (%rbx), %ymm2
        vmulsd  %ymm3, %ymm2, %ymm2
        vaddsd  %ymm2, %ymm0, %ymm0
        vmovsd  %ymm0, (%rdi)

        addq    $8, %rdi
        addq    $8, %rbx
        inc     %rdx
        cmpq    %rcx, %rdx
        jl      .L_inner_rem

.L_inner_done:
        # Update pointers for next k
        addq    $8, %r14                # A pointer += 8
        movq    %r13, %rax              # nj
        shlq    $3, %rax                # nj * 8
        addq    %rax, %r11              # B pointer += nj * 8

        dec     %r10
        jmp     .L_k_loop

.L_next_i:
        inc     %r12
        jmp     .L_i_loop

.L_end:
        vxorpd  %ymm0, %ymm0, %ymm0     # Clean up ymm status (optional)
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

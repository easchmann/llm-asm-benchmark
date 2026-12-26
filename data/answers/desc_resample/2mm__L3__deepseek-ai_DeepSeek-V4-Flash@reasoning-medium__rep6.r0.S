    .text
    .globl mm2

mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp               # allocate 4 local slots

    # Save integer arguments in callee-saved registers
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r15, -8(%rbp)          # save nl

    # Load pointer arguments from stack
    movq    16(%rbp), %rbx          # tmp
    movq    24(%rbp), %rsi          # A
    movq    32(%rbp), %r8           # B
    movq    40(%rbp), %r9           # C
    movq    48(%rbp), %r10          # D

    # Save C and D in local slots so we can reuse r9/r10 as scratch
    movq    %r9, -16(%rbp)
    movq    %r10, -24(%rbp)

    # Save floating-point scalars
    vmovsd  %xmm0, %xmm8            # alpha
    vmovsd  %xmm1, %xmm9            # beta

    # ------------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B   (ni x nj)
    # ------------------------------------------------------------------
    xorq    %rax, %rax              # i = 0
.L1_i_loop:
    cmpq    %r12, %rax
    jge     .L1_i_done

    # Compute pointers for row i
    movq    %rax, %rdx
    imulq   %r13, %rdx              # i*nj
    leaq    (%rbx,%rdx,8), %rdi     # rdi = &tmp[i][0]
    movq    %rax, %rdx
    imulq   %r14, %rdx              # i*nk
    leaq    (%rsi,%rdx,8), %r11     # r11 = &A[i][0]

    # Zero out tmp[i][0..nj-1]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx              # j = 0
.L1_zero_loop:
    cmpq    %r13, %rcx
    jge     .L1_zero_done
    movq    %r13, %r9
    subq    %rcx, %r9
    cmpq    $4, %r9
    jl      .L1_zero_scalar
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_zero_loop
.L1_zero_scalar:
    movq    $0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L1_zero_loop
.L1_zero_done:

    # k loop over nk
    xorq    %rcx, %rcx              # k = 0
.L1_k_loop:
    cmpq    %r14, %rcx
    jge     .L1_k_done

    # Compute B_k = &B[k][0]
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    leaq    (%r8,%rdx,8), %rdx      # rdx = &B[k][0]

    # a = alpha * A[i][k]
    vmovsd  (%r11,%rcx,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = (a,a,a,a)

    # j loop over nj
    xorq    %r15, %r15              # j = 0
.L1_j_loop:
    cmpq    %r13, %r15
    jge     .L1_j_done

    # Check for 4 vectorizable elements
    movq    %r13, %r9
    subq    %r15, %r9
    cmpq    $4, %r9
    jl      .L1_j_scalar

    vmovupd (%rdi,%r15,8), %ymm1    # tmp[i][j..j+3]
    vmovupd (%rdx,%r15,8), %ymm2    # B[k][j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdi,%r15,8)
    addq    $4, %r15
    jmp     .L1_j_loop

.L1_j_scalar:
    vmovsd  (%rdx,%r15,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi,%r15,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdi,%r15,8)
    incq    %r15
    jmp     .L1_j_loop
.L1_j_done:

    incq    %rcx                    # k++
    jmp     .L1_k_loop
.L1_k_done:

    incq    %rax                    # i++
    jmp     .L1_i_loop
.L1_i_done:

    # ------------------------------------------------------------------
    # Second multiplication: D = beta*D + tmp * C   (ni x nl)
    # tmp already contains alpha * (A*B)
    # ------------------------------------------------------------------
    movq    -8(%rbp), %r14          # nl
    movq    -16(%rbp), %r9          # C
    movq    -24(%rbp), %r10         # D

    xorq    %rax, %rax              # i = 0
.L2_i_loop:
    cmpq    %r12, %rax
    jge     .L2_i_done

    # Compute pointers for row i
    movq    %rax, %rdx
    imulq   %r14, %rdx              # i*nl
    leaq    (%r10,%rdx,8), %rdi     # rdi = &D[i][0]
    movq    %rax, %rdx
    imulq   %r13, %rdx              # i*nj
    leaq    (%rbx,%rdx,8), %rsi     # rsi = &tmp[i][0]

    # Scale D[i][0..nl-1] by beta
    vbroadcastsd %xmm9, %ymm0
    xorq    %rcx, %rcx              # j = 0
.L2_scale_loop:
    cmpq    %r14, %rcx
    jge     .L2_scale_done
    movq    %r14, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jl      .L2_scale_scalar
    vmovupd (%rdi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L2_scale_loop
.L2_scale_scalar:
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L2_scale_loop
.L2_scale_done:

    # k loop over nj
    xorq    %rcx, %rcx              # k = 0
.L2_k_loop:
    cmpq    %r13, %rcx
    jge     .L2_k_done

    # Compute C_k = &C[k][0]
    movq    %rcx, %rdx
    imulq   %r14, %rdx
    leaq    (%r9,%rdx,8), %rdx      # rdx = &C[k][0]

    # t = tmp[i][k]
    vmovsd  (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = (t,t,t,t)

    # j loop over nl
    xorq    %r15, %r15              # j = 0
.L2_j_loop:
    cmpq    %r14, %r15
    jge     .L2_j_done

    movq    %r14, %r8
    subq    %r15, %r8
    cmpq    $4, %r8
    jl      .L2_j_scalar

    vmovupd (%rdi,%r15,8), %ymm1    # D[i][j..j+3]
    vmovupd (%rdx,%r15,8), %ymm2    # C[k][j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdi,%r15,8)
    addq    $4, %r15
    jmp     .L2_j_loop

.L2_j_scalar:
    vmovsd  (%rdx,%r15,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdi,%r15,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdi,%r15,8)
    incq    %r15
    jmp     .L2_j_loop
.L2_j_done:

    incq    %rcx                    # k++
    jmp     .L2_k_loop
.L2_k_done:

    incq    %rax                    # i++
    jmp     .L2_i_loop
.L2_i_done:

    # Epilogue: restore saved registers and return
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

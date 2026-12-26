.section .text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    # RDI=m, RSI=n, RDX=A, RCX=x, R8=y, R9=tmp
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8,  %rbx          # y
    movq    %r9,  %rbp          # tmp

    # Precompute row stride in bytes: n * 8
    movq    %r13, %r8
    shlq    $3, %r8             # r8 = n * 8

    # =========================================================
    # Step 1: tmp = A * x
    # tmp (size m) at %rbp, A (m x n) at %r14, x (size n) at %r15
    # =========================================================
    movq    %r14, %rsi          # rsi = current row pointer (starts at A)
    xorq    %rax, %rax          # i = 0

.L_step1_outer:
    cmpq    %r12, %rax
    jge     .L_step1_outer_end

    # Dot product of row %rsi (length n) with vector x
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator (4 doubles)
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar remainder accumulator
    xorq    %rdx, %rdx              # j = 0
    movq    %r13, %rcx              # rcx = n

.L_step1_inner_vec:
    cmpq    %rcx, %rdx
    jge     .L_step1_inner_vec_end
    leaq    4(%rdx), %r9
    cmpq    %rcx, %r9
    jg      .L_step1_inner_vec_end

    vmovupd (%rsi,%rdx,8), %ymm1    # load A[i, j:j+4]
    vmovupd (%r15,%rdx,8), %ymm2    # load x[j:j+4]
    vmulpd  %ymm1, %ymm2, %ymm3     # ymm3 = A * x
    vaddpd  %ymm3, %ymm0, %ymm0     # acc += ymm3
    addq    $4, %rdx
    jmp     .L_step1_inner_vec

.L_step1_inner_vec_end:
    # Scalar remainder loop: accumulate into xmm5
    cmpq    %rcx, %rdx
    jge     .L_step1_inner_end
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   (%r15,%rdx,8), %xmm1
    addsd   %xmm1, %xmm5
    incq    %rdx
    jmp     .L_step1_inner_vec_end

.L_step1_inner_end:
    # Add scalar remainder to lane 0 of vector accumulator
    vaddsd  %xmm5, %xmm0, %xmm0

    # Horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)    # tmp[i] = sum

    addq    %r8, %rsi               # advance to next row (rsi += n*8)
    incq    %rax
    jmp     .L_step1_outer

.L_step1_outer_end:

    # =========================================================
    # Step 2: y = A^T * tmp
    # y (size n) at %rbx, tmp (size m) at %rbp, A (m x n) at %r14
    # =========================================================
    # Initialize y to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx              # j = 0
    movq    %r13, %rcx              # n

.L_init_y_vec:
    leaq    4(%rdx), %r9
    cmpq    %rcx, %r9
    jg      .L_init_y_scalar
    vmovupd %ymm0, (%rbx,%rdx,8)
    addq    $4, %rdx
    jmp     .L_init_y_vec

.L_init_y_scalar:
    cmpq    %rcx, %rdx
    jge     .L_init_y_done
    vmovq   %xmm0, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .L_init_y_scalar

.L_init_y_done:

    # Outer loop over rows i
    movq    %r14, %rsi              # rsi = current row pointer (A)
    xorq    %rax, %rax              # i = 0

.L_step2_outer:
    cmpq    %r12, %rax
    jge     .L_step2_outer_end

    # Broadcast tmp[i] to all lanes of ymm1
    vmovsd  (%rbp,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    xorq    %rdx, %rdx              # j = 0
    movq    %r13, %rcx              # n

.L_step2_inner_vec:
    cmpq    %rcx, %rdx
    jge     .L_step2_inner_vec_end
    leaq    4(%rdx), %r9
    cmpq    %rcx, %r9
    jg      .L_step2_inner_vec_end

    vmovupd (%rsi,%rdx,8), %ymm2    # load A[i, j:j+4]
    vmovupd (%rbx,%rdx,8), %ymm3    # load y[j:j+4]
    vfmadd231pd %ymm1, %ymm2, %ymm3 # ymm3 = ymm3 + ymm1 * ymm2
    vmovupd %ymm3, (%rbx,%rdx,8)    # store y[j:j+4]

    addq    $4, %rdx
    jmp     .L_step2_inner_vec

.L_step2_inner_vec_end:
    # Scalar remainder loop
    cmpq    %rcx, %rdx
    jge     .L_step2_inner_end
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm0, %xmm2            # xmm0 still holds tmp[i]
    addsd   (%rbx,%rdx,8), %xmm2
    movsd   %xmm2, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .L_step2_inner_vec_end

.L_step2_inner_end:
    addq    %r8, %rsi               # advance to next row
    incq    %rax
    jmp     .L_step2_outer

.L_step2_outer_end:

    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.file "atax.S"
.text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8,  %rbx          # y
    movq    %r9,  %rbp          # tmp

    # Compute row stride in bytes: stride = n * 8
    leaq    0(,%r13,8), %r10

    # ------------------------------------------------------------
    # Step 1: tmp = A * x
    # ------------------------------------------------------------
    movq    %r12, %rdi          # outer loop counter = m
    movq    %r14, %rax          # current row pointer (A_row)
    movq    %rbp, %r9           # current tmp pointer

.L_step1_outer:
    testq   %rdi, %rdi
    jz      .L_step1_done

    movq    %r13, %rcx          # inner loop counter = n
    xorq    %r11, %r11          # byte offset within row
    vxorpd  %ymm2, %ymm2, %ymm2 # accumulator = 0

.L_step1_vec:
    cmpq    $4, %rcx
    jl      .L_step1_hsum

    vmovupd (%rax,%r11), %ymm0      # load A[i, j:j+3]
    vmovupd (%r15,%r11), %ymm1      # load x[j:j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # acc += x * A

    addq    $32, %r11
    subq    $4,  %rcx
    jmp     .L_step1_vec

.L_step1_hsum:
    # Horizontal sum of ymm2 -> xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2

.L_step1_scalar:
    testq   %rcx, %rcx
    jz      .L_step1_store

    vmovsd  (%rax,%r11), %xmm3      # A[i, j]
    vmovsd  (%r15,%r11), %xmm4      # x[j]
    vmulsd  %xmm4, %xmm3, %xmm3     # A * x
    vaddsd  %xmm3, %xmm2, %xmm2     # accumulate
    addq    $8, %r11
    decq    %rcx
    jmp     .L_step1_scalar

.L_step1_store:
    vmovsd  %xmm2, (%r9)            # store tmp[i]
    addq    $8, %r9                 # advance tmp pointer
    addq    %r10, %rax              # advance to next row
    decq    %rdi
    jmp     .L_step1_outer

.L_step1_done:

    # ------------------------------------------------------------
    # Step 2: y = A^T * tmp
    # ------------------------------------------------------------
    # Zero y vector
    movq    %r13, %rdi          # n
    movq    %rbx, %rax          # y pointer
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector

.L_zero_vec:
    cmpq    $4, %rdi
    jl      .L_zero_scalar
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4,  %rdi
    jmp     .L_zero_vec

.L_zero_scalar:
    testq   %rdi, %rdi
    jz      .L_zero_done
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rdi
    jmp     .L_zero_scalar

.L_zero_done:

    # Outer loop over rows
    movq    %r12, %rdi          # m
    movq    %r14, %rax          # A_row
    movq    %rbp, %r9           # tmp pointer

.L_step2_outer:
    testq   %rdi, %rdi
    jz      .L_step2_done

    vmovsd        (%r9), %xmm3          # load tmp[i] into xmm3 (preserved for scalar loop)
    vpbroadcastq  %xmm3, %ymm3          # broadcast to ymm3 for vector loop

    movq    %r13, %rcx          # n
    xorq    %r11, %r11          # byte offset

.L_step2_vec:
    cmpq    $4, %rcx
    jl      .L_step2_scalar

    vmovupd      (%rax,%r11), %ymm0     # load A[i, j:j+3]
    vmovupd      (%rbx,%r11), %ymm1     # load y[j:j+3]
    vfmadd231pd  %ymm0, %ymm3, %ymm1    # y += tmp[i] * A
    vmovupd      %ymm1, (%rbx,%r11)     # store y

    addq    $32, %r11
    subq    $4,  %rcx
    jmp     .L_step2_vec

.L_step2_scalar:
    testq   %rcx, %rcx
    jz      .L_step2_next_row

    vmovsd  (%rax,%r11), %xmm1      # A[i, j]
    vmovsd  (%rbx,%r11), %xmm2      # y[j]
    vmulsd  %xmm3, %xmm1, %xmm1     # tmp[i] * A[i,j]  (xmm3 holds tmp[i])
    vaddsd  %xmm1, %xmm2, %xmm2     # accumulate
    vmovsd  %xmm2, (%rbx,%r11)      # store y[j]
    addq    $8, %r11
    decq    %rcx
    jmp     .L_step2_scalar

.L_step2_next_row:
    addq    $8, %r9                 # advance tmp pointer
    addq    %r10, %rax              # advance to next row
    decq    %rdi
    jmp     .L_step2_outer

.L_step2_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax

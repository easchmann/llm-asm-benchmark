    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    # Keep n in r13
    movq    %rdi, %r13

    # stride_row = n*8
    movq    %rdi, %r14
    shlq    $3, %r14               # r14 = n*8

    # Save original pointers in callee-saved regs (except r9, which is already callee-saved? no, r9 is caller-saved)
    # We need to be careful: r9 is caller-saved, but we don't call any function, so it's fine.
    # rsi, rdx, rcx, r8 are also caller-saved, but we don't call anything, so we can use them freely.
    # However, we need to save them because we'll overwrite them. Let's move them to callee-saved regs we saved.
    movq    %rsi, %r15             # x1
    movq    %rdx, %r12             # x2
    movq    %rcx, %rbx             # y_1
    movq    %r8, %rbp              # y_2
    # A stays in r9

    # ============ Loop 1: x1 = x1 + A * y_1 ============
    xorl    %r10d, %r10d           # i = 0
.L1_outer:
    cmpq    %r13, %r10
    jge     .L1_done

    # row_ptr = A + i*stride_row
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax), %r11       # r11 = row_ptr (address of A[i*n + 0])

    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0 (vector accumulator)

    # Vector inner loop for j in steps of 4
    xorl    %edi, %edi             # j = 0
    movq    %r13, %rcx
    subq    $4, %rcx               # rcx = n-4 (last j for vector loop) - but we need to be careful
    cmpq    %r13, %rcx
    jl      .L1_scalar             # if n < 4, skip vector loop

.L1_vec_loop:
    vmovupd (%r11,%rdi,8), %ymm1   # A[i*n + j..j+3]
    vmovupd (%rbx,%rdi,8), %ymm2   # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdi
    cmpq    %rdi, %rcx
    jge     .L1_vec_loop           # loop while j <= n-4

.L1_scalar:
    # Handle remaining elements (0 to 3)
    cmpq    %r13, %rdi
    jge     .L1_acc

.L1_scalar_loop:
    movsd   (%r11,%rdi,8), %xmm1   # A[i*n + j]
    mulsd   (%rbx,%rdi,8), %xmm1   # * y_1[j]
    addsd   %xmm1, %xmm0           # accumulate in low double of xmm0 (but we need vector sum later)
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .L1_scalar_loop

.L1_acc:
    # Horizontal sum ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [a1+a3, a1+a3]
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 = (a0+a2) + (a1+a3)
    # Now xmm0 has scalar sum in low double

    # x1[i] += acc
    movq    %r15, %rax
    vaddsd  (%rax,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r10,8)

    incq    %r10
    jmp     .L1_outer

.L1_done:

    # ============ Loop 2: x2 = x2 + A^T * y_2 ============
    # r9 = A, rbp = y_2, r12 = x2
    xorl    %r10d, %r10d           # i = 0
.L2_outer:
    cmpq    %r13, %r10
    jge     .L2_done

    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0 (vector accumulator)

    # Vector inner loop for j in steps of 4
    xorl    %edi, %edi             # j = 0
    movq    %r13, %rcx
    subq    $4, %rcx
    cmpq    %r13, %rcx
    jl      .L2_scalar

.L2_vec_loop:
    # For k = 0..3: address = A + ((j+k)*n + i)*8
    # We'll compute address manually using multiplication.
    # For speed, we'll use a running pointer, but let's just compute addresses.

    # Load y_2[j..j+3] into ymm2
    vmovupd (%rbp,%rdi,8), %ymm2

    # Load A values at (j,i), (j+1,i), (j+2,i), (j+3,i)
    # address for A[(j+k)*n + i] = A + ((j+k)*n + i)*8
    # We'll compute base address for j: A + (j*n + i)*8, then increment by n*8 for each next.
    movq    %rdi, %rax
    imulq   %r14, %rax             # j*n*8
    addq    %r10, %rax             # + i
    leaq    (%r9,%rax,8), %rsi     # rsi = address of A[j*n + i]

    # Load 4 doubles from consecutive rows (stride = r14 bytes between them)
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rsi,%r14), %xmm3
    vmovsd  (%rsi,%r14,2), %xmm4
    vmovsd  (%rsi,%r14,3), %xmm5

    # Pack into ymm1: [xmm1, xmm3, xmm4, xmm5] - but we need to be careful.
    # Better: use vinsertf128 and vperm2f128 to combine.
    vunpcklpd %xmm3, %xmm1, %xmm6   # xmm6 = [xmm1[0], xmm3[0]]  (pack two)
    vunpcklpd %xmm5, %xmm4, %xmm7   # xmm7 = [xmm4[0], xmm5[0]]
    vinsertf128 $1, %xmm7, %ymm6, %ymm1  # ymm1 = [xmm6(0,1), xmm7(0,1)]

    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdi
    cmpq    %rdi, %rcx
    jge     .L2_vec_loop

.L2_scalar:
    # Handle remaining elements
    cmpq    %r13, %rdi
    jge     .L2_acc

.L2_scalar_loop:
    # address = A + (j*n + i)*8
    movq    %rdi, %rax
    imulq   %r14, %rax             # j*stride_row
    addq    %r10, %rax             # + i
    leaq    (%r9,%rax,8), %rsi     # address

    movsd   (%rsi), %xmm1          # A[j*n + i]
    mulsd   (%rbp,%rdi,8), %xmm1   # * y_2[j]
    addsd   %xmm1, %xmm0           # accumulate in low double

    incq    %rdi
    cmpq    %r13, %rdi
    jl      .L2_scalar_loop

.L2_acc:
    # Horizontal sum ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # x2[i] += acc
    movq    %r12, %rax
    vaddsd  (%rax,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r10,8)

    incq    %r10
    jmp     .L2_outer

.L2_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt

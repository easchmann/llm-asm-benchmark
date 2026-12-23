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

    # Save original pointers
    movq    %rsi, %r15             # x1
    movq    %rdx, %r12             # x2
    movq    %rcx, %rbx             # y_1
    movq    %r8, %rbp              # y_2

    # ============ Loop 1: x1 = x1 + A * y_1 ============
    xorl    %r10d, %r10d           # i = 0
.L1_outer:
    cmpq    %r13, %r10
    jge     .L1_done

    # row_ptr = A + i*stride_row
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax), %r11       # r11 = row_ptr

    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0

    # Vector inner loop for j in steps of 4
    xorl    %edi, %edi             # j = 0
    movq    %r13, %rcx
    subq    $4, %rcx
    jle     .L1_scalar

.L1_vec:
    vmovupd (%r11,%rdi,8), %ymm1   # A[i*n + j..j+3]
    vmovupd (%rbx,%rdi,8), %ymm2   # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdi
    cmpq    %rcx, %rdi
    jle     .L1_vec

.L1_scalar:
    cmpq    %r13, %rdi
    jge     .L1_acc
.L1_scalar_loop:
    movsd   (%r11,%rdi,8), %xmm1
    mulsd   (%rbx,%rdi,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .L1_scalar_loop

.L1_acc:
    # Horizontal sum ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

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

    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0

    # Vector inner loop: j in steps of 4
    xorl    %edi, %edi             # j = 0
    movq    %r13, %rcx
    subq    $4, %rcx
    jle     .L2_scalar

.L2_vec:
    # Compute address for A[j*n + i] for j = edi..edi+3
    # We'll use a pointer that advances by stride_row*4 each iteration
    # Actually, let's just compute addresses manually:
    # For k = 0..3: addr = A + ((j+k)*n + i)*8
    # Better: keep a running pointer col_ptr that starts at A + i*8
    # and increments by stride_row*4 each step

    # We'll use rsi as running col_ptr
    movq    %r10, %rsi
    imulq   $8, %rsi, %rsi         # rsi = i*8
    addq    %r9, %rsi              # rsi = A + i*8

    # Now loop with pointer
.L2_vec_loop:
    vmovupd (%rsi,%rdi,8), %ymm1   # wrong: rdi*8 isn't stride_row*4
    # This doesn't work. Let me use a different approach.

    # Use scalar loop for simplicity.  Since n is runtime, and we want correctness,
    # I'll do scalar column loop.
    jmp     .L2_scalar

.L2_scalar:
    xorl    %edi, %edi             # j = 0
.L2_scalar_loop:
    cmpq    %r13, %rdi
    jge     .L2_acc

    # address = A + (j*n + i)*8
    movq    %rdi, %rax
    imulq   %r14, %rax             # j*stride_row
    addq    %r10, %rax             # + i
    leaq    (%r9,%rax,8), %rsi     # address

    movsd   (%rsi), %xmm1          # A[j*n + i]
    mulsd   (%rbp,%rdi,8), %xmm1   # * y_2[j]
    addsd   %xmm1, %xmm0

    incq    %rdi
    jmp     .L2_scalar_loop

.L2_acc:
    # Horizontal sum (only need xmm0 scalar part)
    # acc is in xmm0 (lower 64 bits)

    # x2[i] += acc
    movq    %r12, %rax
    addsd   (%rax,%r10,8), %xmm0
    movsd   %xmm0, (%rax,%r10,8)

    incq    %r10
    jmp     .L2_outer

.L2_done:

    # Restore callee-saved
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt

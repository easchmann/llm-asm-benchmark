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

    # Save pointers in callee-saved regs
    movq    %rsi, %r15             # x1
    movq    %rdx, %rbx             # x2
    movq    %rcx, %rbp             # y_1
    movq    %r8, %r12              # y_2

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
    subq    $4, %rcx               # rcx = n-4
    cmpq    %r13, %rcx
    jl      .L1_scalar             # if n < 4, skip

.L1_vec_loop:
    vmovupd (%r11,%rdi,8), %ymm1   # A[i*n + j..j+3]
    vmovupd (%rbp,%rdi,8), %ymm2   # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdi
    cmpq    %r13, %rdi
    jl      .L1_vec_loop

.L1_scalar:
    cmpq    %r13, %rdi
    jge     .L1_acc

.L1_scalar_loop:
    movsd   (%r11,%rdi,8), %xmm1   # A[i*n + j]
    mulsd   (%rbp,%rdi,8), %xmm1   # * y_1[j]
    addsd   %xmm1, %xmm0           # accumulate in low double
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .L1_scalar_loop

.L1_acc:
    # Horizontal sum ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [a1+a3, a1+a3]
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0 = (a0+a2) + (a1+a3)

    # x1[i] += acc
    movq    %r15, %rax
    vaddsd  (%rax,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r10,8)

    incq    %r10
    jmp     .L1_outer

.L1_done:

    # ============ Loop 2: x2 = x2 + A^T * y_2 ============
    xorl    %r10d, %r10d           # i = 0
.L2_outer:
    cmpq    %r13, %r10
    jge     .L2_done

    vxorpd  %ymm0, %ymm0, %ymm0    # acc = 0

    # Vector inner loop for j in steps of 4
    xorl    %edi, %edi             # j = 0
    movq    %r13, %rcx
    subq    $4, %rcx
    cmpq    %r13, %rcx
    jl      .L2_scalar

.L2_vec_loop:
    # Load y_2[j..j+3] into ymm2
    vmovupd (%r12,%rdi,8), %ymm2

    # Compute addresses for A[j*n + i], A[(j+1)*n + i], A[(j+2)*n + i], A[(j+3)*n + i]
    # Address = A + (j*n + i)*8
    movq    %rdi, %rax
    imulq   %r14, %rax             # j*n*8
    addq    %r10, %rax             # + i
    shlq    $3, %rax               # *8
    addq    %r9, %rax              # + A base

    # Load 4 elements from consecutive rows (stride = r14 bytes)
    vmovsd  (%rax), %xmm1
    vmovsd  (%rax,%r14), %xmm3
    movq    %r14, %rsi
    shlq    $1, %rsi               # 2*stride
    vmovsd  (%rax,%rsi), %xmm4
    addq    %r14, %rsi             # 3*stride
    vmovsd  (%rax,%rsi), %xmm5

    # Pack into ymm1: [A[j*n+i], A[(j+1)*n+i], A[(j+2)*n+i], A[(j+3)*n+i]]
    vunpcklpd %xmm3, %xmm1, %xmm6  # xmm6 = [A[j*n+i], A[(j+1)*n+i]]
    vunpcklpd %xmm5, %xmm4, %xmm7  # xmm7 = [A[(j+2)*n+i], A[(j+3)*n+i]]
    vinsertf128 $1, %xmm7, %ymm6, %ymm1

    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdi
    cmpq    %r13, %rdi
    jl      .L2_vec_loop

.L2_scalar:
    cmpq    %r13, %rdi
    jge     .L2_acc

.L2_scalar_loop:
    # address of A[j*n + i]
    movq    %rdi, %rax
    imulq   %r14, %rax             # j*n*8
    addq    %r10, %rax             # + i
    leaq    (%r9,%rax,8), %rsi     # address in bytes

    movsd   (%rsi), %xmm1          # A[j*n + i]
    mulsd   (%r12,%rdi,8), %xmm1   # * y_2[j]
    addsd   %xmm1, %xmm0
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .L2_scalar_loop

.L2_acc:
    # Horizontal sum ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # x2[i] += acc
    movq    %rbx, %rax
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

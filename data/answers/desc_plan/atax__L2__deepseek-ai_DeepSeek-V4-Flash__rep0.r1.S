    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx      # m
    movq    %rsi, %rbp      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # x
    movq    %r8,  %r14      # y
    movq    %r9,  %r15      # tmp

    # ------------------------------------------------------------
    # Phase 1: tmp[i] = sum_j A[i][j] * x[j]   (i = 0 .. m-1)
    # ------------------------------------------------------------
    xorl    %eax, %eax              # i = 0
.Louter1:
    cmpq    %rbx, %rax              # i < m ?
    jae     .Lend_outer1

    # Accumulators: use xmm0 for scalar sum, ymm0 for vector
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator

    # Pointer to row start: A + i*n
    movq    %rbp, %r10              # n
    imulq   %rax, %r10              # i*n
    leaq    (%r12,%r10,8), %rsi     # row_ptr = A + i*n*8
    movq    %r13, %rdi              # x_ptr = x

    # Vector loop: j = 0 .. n-8 step 8
    xorl    %ecx, %ecx              # j = 0
    movq    %rbp, %r11
    subq    $8, %r11                # n-8
    cmpq    %r11, %rcx
    ja      .Ltail1                 # if j > n-8 skip vector loop

.Lvec1:
    vmovupd (%rsi,%rcx,8), %ymm1    # load 8 A[i][j]
    vmovupd (%rdi,%rcx,8), %ymm2    # load 8 x[j]
    vfmadd231pd %ymm2, %ymm1, %ymm0 # acc += A*x
    addq    $8, %rcx
    cmpq    %r11, %rcx
    jbe     .Lvec1

.Ltail1:
    # Scalar tail: j = j .. n-1 (if any)
    cmpq    %rbp, %rcx
    jae     .Lstore1

.Lscalar1:
    movsd   (%rsi,%rcx,8), %xmm1    # A[i][j]
    movsd   (%rdi,%rcx,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # scalar part of acc
    incq    %rcx
    cmpq    %rbp, %rcx
    jb      .Lscalar1

.Lstore1:
    # Reduce vector accumulator to scalar and add scalar part
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # combine 128-bit halves
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add
    vmovsd  %xmm0, (%r15,%rax,8)    # tmp[i] = acc (vector part)

    incq    %rax                    # i++
    jmp     .Louter1
.Lend_outer1:

    # ------------------------------------------------------------
    # Phase 2: y[j] = sum_i A[i][j] * tmp[i]   (j = 0 .. n-1)
    # ------------------------------------------------------------
    xorl    %eax, %eax              # j = 0
.Louter2:
    cmpq    %rbp, %rax              # j < n ?
    jae     .Lend_outer2

    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0

    # Inner loop over i
    xorl    %ecx, %ecx              # i = 0
.Linner2:
    cmpq    %rbx, %rcx              # i < m ?
    jae     .Lstore2

    # Compute address A[i][j] = A + (i*n + j)
    movq    %rbp, %r10              # n
    imulq   %rcx, %r10              # i*n
    addq    %rax, %r10              # i*n + j
    leaq    (%r12,%r10,8), %rsi     # &A[i][j]

    movsd   (%rsi), %xmm1           # A[i][j]
    movsd   (%r15,%rcx,8), %xmm2    # tmp[i]
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += A*tmp

    incq    %rcx                    # i++
    jmp     .Linner2
.Lstore2:
    vmovsd  %xmm0, (%r14,%rax,8)    # y[j] = acc

    incq    %rax                    # j++
    jmp     .Louter2
.Lend_outer2:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size atax, .-atax

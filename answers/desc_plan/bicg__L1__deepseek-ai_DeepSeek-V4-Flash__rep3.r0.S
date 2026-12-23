    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load r pointer from stack
    movq    16(%rbp), %r10          # r10 = r

    # Save m, n
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %r12              # r12 = n (used as outer loop counter)

    # Save pointers
    movq    %rcx, %r13              # r13 = s
    movq    %r8,  %r14              # r14 = q
    movq    %r9,  %r15              # r15 = p

    # Compute row stride = m*8
    leaq    (, %r11, 8), %r9        # r9 = m*8

    # Zero s
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     .Lzero_vec

.Lzero_tail:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_done

.Lzero_scalar:
    movq    $0, (%r13,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lzero_scalar

.Lzero_done:

    # Outer loop over rows
    xorl    %ebx, %ebx              # i = 0
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Load r[i]
    movsd   (%r10,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm5

    # Row pointer for A
    movq    %rdx, %rax
    movq    %rbx, %rcx
    imulq   %r9, %rcx
    addq    %rcx, %rax
    movq    %rax, %r12              # r12 = current row

    # Initialize q accumulator
    vxorpd  %ymm6, %ymm6, %ymm6

    # Vector columns
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_tail

    xorl    %edi, %edi
.Lcol_vec:
    vmovupd (%r12,%rdi,8), %ymm1
    vmovupd (%r15,%rdi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm1, %ymm4
    vmovupd (%r13,%rdi,8), %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rdi,8)
    addq    $4, %rdi
    decq    %rcx
    jnz     .Lcol_vec

.Lrow_tail:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_finish

.Lcol_scalar:
    movsd   (%r12,%rdi,8), %xmm1
    movsd   (%r15,%rdi,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm6

    movsd   (%r13,%rdi,8), %xmm3
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r13,%rdi,8)

    incq    %rdi
    decq    %rcx
    jnz     .Lcol_scalar

.Lrow_finish:
    # Reduce q
    vextractf128 $1, %ymm6, %xmm1
    vaddpd  %xmm1, %xmm6, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r14,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg

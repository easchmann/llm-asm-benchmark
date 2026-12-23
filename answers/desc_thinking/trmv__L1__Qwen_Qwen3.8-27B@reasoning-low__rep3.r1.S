    .text
    .globl trmv

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8         # n
    movq    %rsi, %r9         # L
    movq    %rdx, %r10        # x
    movq    %rcx, %r11        # y
    xorl    %r12d, %r12d      # i = 0

.Lrow_loop:
    # r13 = &L[i*n]
    movq    %r12, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    leaq    (%r9, %rax), %r13

    # count = i + 1
    leaq    1(%r12), %rcx

    # full = count / 4, rem = count % 4
    movq    %rcx, %r15
    shrq    $2, %r15
    andq    $3, %rcx

    # r14 = pointer into x (starts at x[0] each row)
    movq    %r10, %r14

    # Zero accumulator
    xorpd   %xmm0, %xmm0

    # SIMD loop: process 4 doubles at a time
.Lsimd_loop:
    testq   %r15, %r15
    je      .Lsimd_done
    movupd  (%r13), %xmm2
    movupd  (%r14), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $32, %r13
    addq    $32, %r14
    decq    %r15
    jmp     .Lsimd_loop

.Lsimd_done:
    # Horizontal sum of 4 doubles in xmm0
    # xmm0 = [s0, s1, s2, s3]
    movhlps %xmm0, %xmm1          # xmm1 = [s2, s3, s0, s1]
    addpd   %xmm1, %xmm0          # xmm0 = [s0+s2, s1+s3, s0+s2, s1+s3]
    shufpd  $1, %xmm0, %xmm1      # xmm1 = [s1+s3, s0+s2, ...]
    addsd   %xmm1, %xmm0          # xmm0[0] = (s0+s2)+(s1+s3) = total

    # Tail: process remaining 0-3 elements scalar
.Ltail_loop:
    testq   %rcx, %rcx
    je      .Ltail_done
    movsd   (%r13), %xmm1
    addq    $8, %r13
    movsd   (%r14), %xmm2
    addq    $8, %r14
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    decq    %rcx
    jmp     .Ltail_loop

.Ltail_done:
    # Store y[i]
    movsd   %xmm0, (%r11, %r12, 8)

    # Next row
    incq    %r12
    cmpq    %r8, %r12
    jl      .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .section .note.GNU-stack,"",@progbits

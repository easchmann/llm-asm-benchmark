.text
.globl mvt
.type mvt, @function
.align 16
mvt:
    # RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A

    # --- Save callee-saved registers ---
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- First loop: x1 += A * y_1 ---
    # RSI = x1, RCX = y_1, R9 = A
    testq   %rdi, %rdi
    jle     .L_end_first_loop

    movq    %rsi, %r12        # Save x1 base
    movq    %rcx, %r13        # Save y_1 base
    movq    %r9,  %r14        # Save A base
    movq    %rdi, %r15        # Save n
    xorq    %rbx, %rbx        # i = 0

.L_outer1:
    # r12 = x1 base, r15 = n, rbx = i
    leaq    (%r14,%rbx,8), %rax      # A + i (row start in elements, *8 for bytes)
    leaq    (%r12,%rbx,8), %r10      # &x1[i]
    leaq    (%r13), %r11             # y_1 base
    vxorpd  %ymm0, %ymm0, %ymm0      # sum = 0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rbp, %rbp               # j = 0

.L_inner1_vec:
    cmpq    %r15, %rbp
    jae     .L_inner1_hadd

    # Load 4 elements from A row (i, j..j+3)
    vmovupd (%rax,%rbp,8), %ymm4
    # Load 4 elements from y_1 (j..j+3)
    vmovupd (%r11,%rbp,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0

    vmovupd 32(%rax,%rbp,8), %ymm6
    vmovupd 32(%r11,%rbp,8), %ymm7
    vfmadd231pd %ymm7, %ymm6, %ymm1

    vmovupd 64(%rax,%rbp,8), %ymm8
    vmovupd 64(%r11,%rbp,8), %ymm9
    vfmadd231pd %ymm9, %ymm8, %ymm2

    vmovupd 96(%rax,%rbp,8), %ymm10
    vmovupd 96(%r11,%rbp,8), %ymm11
    vfmadd231pd %ymm11, %ymm10, %ymm3

    addq    $16, %rbp
    jmp     .L_inner1_vec

.L_inner1_hadd:
    # Horizontal add of ymm0..ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    # Remainder loop
    cmpq    %r15, %rbp
    jge     .L_next_i1
    subq    $16, %rbp               # rewind to last vector start
.L_rem1:
    cmpq    %r15, %rbp
    jge     .L_next_i1
    vmovsd  (%rax,%rbp,8), %xmm4
    vmovsd  (%r11,%rbp,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%r10), %xmm4, %xmm0
    vmovsd  %xmm0, (%r10)
    incq    %rbp
    jmp     .L_rem1

.L_next_i1:
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L_outer1

.L_end_first_loop:

    # --- Second loop: x2 += A^T * y_2 ---
    # RDX = x2, R8 = y_2, R9 = A
    movq    %rdx, %r12        # x2 base
    movq    %r8,  %r13        # y_2 base
    # r14 = A base, r15 = n
    xorq    %rbx, %rbx        # i = 0

.L_outer2:
    # r12 = x2 base, r15 = n, rbx = i
    leaq    (%r12,%rbx,8), %r10      # &x2[i]
    vxorpd  %xmm0, %xmm0, %xmm0      # sum = 0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    xorq    %rbp, %rbp               # j = 0

.L_inner2_vec:
    cmpq    %r15, %rbp
    jae     .L_inner2_hadd

    # j*4 elements, stride n
    # Load A[j*n + i], A[(j+1)*n + i] ...
    # Use scalar loads with vinsert or gather? Since no AVX2 gather for double, use scalar inserts.
    # j=rbp, i=rbx
    movq    %rbp, %rax
    imulq   %r15, %rax               # j*n
    addq    %rbx, %rax               # j*n + i
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  (%r13,%rbp,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0      # accumulate in xmm0

    # j+1
    addq    %r15, %rax
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  8(%r13,%rbp,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    # j+2
    addq    %r15, %rax
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  16(%r13,%rbp,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # j+3
    addq    %r15, %rax
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  24(%r13,%rbp,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    addq    $4, %rbp
    jmp     .L_inner2_vec

.L_inner2_hadd:
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%r10), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    # Remainder
    cmpq    %r15, %rbp
    jge     .L_next_i2
    subq    $4, %rbp
.L_rem2:
    cmpq    %r15, %rbp
    jge     .L_next_i2
    movq    %rbp, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  (%r13,%rbp,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  (%r10), %xmm4, %xmm0
    vmovsd  %xmm0, (%r10)
    incq    %rbp
    jmp     .L_rem2

.L_next_i2:
    incq    %rbx
    cmpq    %r15, %rbx
    jl      .L_outer2

    # --- Restore and return ---
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt

    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # s
    movq    %r8,  %r15          # q
    movq    %r9,  %rbp          # p
    movq    8(%rsp), %r10       # r (after 6 pushes, rsp+8 is the 7th arg)
    # Note: modern stack: after 6 pushes, rsp points to return addr.
    # Original 7th arg is at 8(%rsp) because we pushed 6*8 = 48 bytes.

    # Zero out s[0..m-1]
    movq    %rbx, %rax           # m in rax
    testq   %rax, %rax
    jle     .Lzero_done
    xorl    %ecx, %ecx           # j = 0
    movsd   .Lzero, %xmm0        # 0.0 constant
.Lzero_loop:
    movsd   %xmm0, (%r14,%rcx,8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lzero_loop
.Lzero_done:

    # Outer loop over rows i = 0 .. n-1
    xorl    %r11d, %r11d          # i = 0
    jmp     .Lrow_check

.Lrow_loop:
    # Compute row pointer: A + i*m*8
    movq    %r11, %rax            # i
    imulq   %rbx, %rax            # i*m
    shlq    $3, %rax              # i*m*8
    leaq    (%r13,%rax), %r8      # row_base = A + i*m*8

    # Load scalar r[i]
    movsd   (%r10,%r11,8), %xmm7  # r_i

    # Initialize q accumulator (vector) to zero
    vxorpd  %ymm0, %ymm0, %ymm0   # q_acc vector (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # extra accumulator for possible 8-wide (optional)

    # Initialize q scalar (for horizontal sum) - we'll use xmm0 as vector and reduce later

    # Inner main loop: j = 0 .. m-4 (step 4)
    xorl    %ecx, %ecx            # j = 0
    movq    %rbx, %rax
    andq    $-4, %rax             # m rounded down to multiple of 4
    cmpq    %rax, %rcx
    jge     .Ltail_begin          # if m < 4, skip vector loop

.Lmain_loop:
    # Load A[i,j..j+3] unaligned
    vmovupd (%r8,%rcx,8), %ymm2   # A_vec
    # Load p[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm3   # p_vec

    # q accumulation: q_vec = A_vec * p_vec, accumulate in ymm0
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # s update: s[j..j+3] += r_i * A_vec
    # broadcast r_i to ymm5
    vbroadcastsd %xmm7, %ymm5
    vmulpd  %ymm2, %ymm5, %ymm6   # r_i * A_vec
    # load s[j..j+3]
    vmovupd (%r14,%rcx,8), %ymm7  # s_old
    vaddpd  %ymm6, %ymm7, %ymm7   # s_new
    vmovupd %ymm7, (%r14,%rcx,8)  # store back

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lmain_loop

.Ltail_begin:
    # Scalar tail: j = main_end .. m-1
.Ltail_loop:
    cmpq    %rbx, %rcx
    jge     .Lstore_q
    # a = A[i*m + j]
    movsd   (%r8,%rcx,8), %xmm1   # a
    # q[i] += a * p[j]
    movsd   (%rbp,%rcx,8), %xmm2  # p[j]
    mulsd   %xmm1, %xmm2          # a*p[j]
    vaddsd  %xmm2, %xmm0, %xmm0   # accumulate in scalar part (low of xmm0)
    # s[j] += r_i * a
    mulsd   %xmm7, %xmm1          # r_i * a
    movsd   (%r14,%rcx,8), %xmm3  # s[j]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Ltail_loop

.Lstore_q:
    # Horizontal sum of ymm0 → scalar q[i]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # high 128 bits to low
    vaddpd  %ymm1, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, (%r15,%r11,8)   # store q[i]

    incq    %r11
.Lrow_check:
    cmpq    %r12, %r11
    jl      .Lrow_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Lzero:
    .double 0.0
    .size bicg, .-bicg

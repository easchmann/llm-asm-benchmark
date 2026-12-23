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
    movq    8(%rsp), %r10       # r (7th arg, after 6 pushes)

    # Zero out s[0..m-1]
    xorl    %eax, %eax           # j = 0
    xorpd   %xmm0, %xmm0         # 0.0
.Lzero_loop:
    cmpq    %rbx, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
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

    # Load scalar r[i] into xmm7 (keep it safe throughout row)
    movsd   (%r10,%r11,8), %xmm7  # r_i

    # Initialize q accumulator vector to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # Inner main loop: j = 0 .. m-4 (step 4)
    xorl    %ecx, %ecx            # j = 0
    movq    %rbx, %rax
    andq    $-4, %rax             # m rounded down to multiple of 4
    cmpq    %rax, %rcx
    jge     .Ltail_begin

.Lmain_loop:
    # Load A[i,j..j+3]
    vmovupd (%r8,%rcx,8), %ymm2   # A_vec
    # Load p[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm3   # p_vec

    # q accumulation: q_vec = A_vec * p_vec
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # s update: s[j..j+3] += r_i * A_vec
    vbroadcastsd %xmm7, %ymm5     # broadcast r_i
    vmulpd  %ymm2, %ymm5, %ymm6   # r_i * A_vec
    vmovupd (%r14,%rcx,8), %ymm7  # load s[j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r14,%rcx,8)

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
    vaddsd  %xmm2, %xmm0, %xmm0   # accumulate in low scalar part of ymm0
    # s[j] += r_i * a
    mulsd   %xmm7, %xmm1          # r_i * a (xmm7 still holds r_i scalar)
    movsd   (%r14,%rcx,8), %xmm3  # s[j]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Ltail_loop

.Lstore_q:
    # Horizontal sum of ymm0 -> scalar q[i]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # high 128 bits to low
    vaddpd  %ymm1, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovsd  %xmm0, (%r15,%r11,8)   # store q[i]

    incq    %r11
.Lrow_check:
    cmpq    %r12, %r11
    jl      .Lrow_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg

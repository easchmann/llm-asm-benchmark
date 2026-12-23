    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments from registers
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # s
    movq    %r8,  %r15          # q
    movq    %r9,  %rbp          # p
    movq    56(%rsp), %r10      # r (7th arg, after 6 pushes: 6*8=48 offset from saved RSP + 8 for return addr = 56)

    # Zero out s[0..m-1]
    xorq    %rax, %rax          # j = 0
    xorpd   %xmm0, %xmm0        # 0.0
.Lzero_loop:
    cmpq    %rbx, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Outer loop over rows i = 0 .. n-1
    xorq    %r11, %r11          # i = 0
.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # Compute row pointer: A + i*m*8
    movq    %r11, %rax
    imulq   %rbx, %rax          # i*m
    shlq    $3, %rax            # i*m*8
    leaq    (%r13,%rax), %r8    # row_base = A + i*m*8

    # Load scalar r[i]
    movsd   (%r10,%r11,8), %xmm7  # r_i

    # Initialize q accumulator to zero (scalar)
    xorpd   %xmm0, %xmm0

    # Inner loop: j = 0 .. m-1
    xorq    %rcx, %rcx          # j = 0

    # Main vector loop processing 4 at a time
    movq    %rbx, %rax          # m
    andq    $-4, %rax           # m & ~3 (round down to multiple of 4)
    cmpq    %rax, %rcx
    jge     .Ltail_begin

.Lmain_loop:
    # Load A[i,j..j+3] into ymm1
    vmovupd (%r8,%rcx,8), %ymm1

    # Compute q[i] contribution: A_vec * p_vec
    vmovupd (%rbp,%rcx,8), %ymm2   # p_vec
    vmulpd  %ymm1, %ymm2, %ymm3    # A*p
    vaddpd  %ymm3, %ymm0, %ymm0    # q accumulation (vector)

    # Compute s update: s[j..j+3] += r_i * A_vec
    vbroadcastsd %xmm7, %ymm4      # broadcast r_i
    vmulpd  %ymm4, %ymm1, %ymm5    # r_i * A
    vmovupd (%r14,%rcx,8), %ymm6   # load current s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6    # add
    vmovupd %ymm6, (%r14,%rcx,8)   # store back

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lmain_loop

.Ltail_begin:
    # Scalar tail: j = main_end .. m-1
.Ltail_loop:
    cmpq    %rbx, %rcx
    jge     .Lstore_q

    # Scalar computation
    movsd   (%r8,%rcx,8), %xmm1    # a = A[i*m + j]
    movsd   (%rbp,%rcx,8), %xmm2   # p[j]
    mulsd   %xmm1, %xmm2           # a*p[j]
    addsd   %xmm2, %xmm0           # q[i] += a*p[j]

    mulsd   %xmm7, %xmm1           # r_i * a
    movsd   (%r14,%rcx,8), %xmm3   # s[j]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rcx,8)

    incq    %rcx
    jmp     .Ltail_loop

.Lstore_q:
    # Horizontal sum of ymm0 -> scalar for q[i]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # high 128 bits
    vaddpd  %ymm1, %ymm0, %ymm0          # combine halves
    vpermilpd $1, %ymm0, %ymm1           # swap lanes within 128-bit
    vaddpd  %ymm1, %ymm0, %ymm0          # add pairs
    vmovsd  %xmm0, (%r15,%r11,8)         # store q[i]

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg

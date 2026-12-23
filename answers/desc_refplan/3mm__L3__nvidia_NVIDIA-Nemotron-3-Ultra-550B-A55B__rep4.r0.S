.section .text
.globl mm3
.type mm3, @function
mm3:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---------------------------------------------------------
    # Product 1: E = A * B
    #   p = ni (rdi), r = nk (rdx), q = nj (rsi)
    #   X = E (r9), Y = A (56(%rsp)), Z = B (64(%rsp))
    # ---------------------------------------------------------
    movq    %rsi, %r10
    andq    $-4, %r10                 # r10 = q_vec = nj & -4
    leaq    (%rsi,%rsi,8), %r11       # r11 = stride_X = nj*8  (using lea for *9? Wait: nj*8 = nj<<3. Better: leaq (%rsi, %rsi, 2)? No, *8 is shift. Use shl or leaq(, %rsi, 8).)
    # Correct stride_X = q * 8:
    movq    %rsi, %r11
    shlq    $3, %r11                  # r11 = nj * 8
    movq    %rdx, %rax
    shlq    $3, %rax                  # rax = nk * 8 = stride_Y
    movq    %rax, -8(%rsp)            # store stride_Y
    movq    64(%rsp), %r12            # r12 = base_Z = B
    movq    %r9, %r13                 # r13 = base_X = E
    movq    56(%rsp), %r14            # r14 = base_Y = A
    xorq    %rbx, %rbx                # i = 0

.L1_outer:
    # Zero row i of X (E)
    xorq    %rax, %rax
.L1_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L1_zero_vec
.L1_zero_scalar:
    cmpq    %rsi, %rax                # q = nj
    jge     .L1_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_zero_scalar
.L1_zero_done:

    # Middle loop over k
    movq    %r12, %r15                # row_Z = base_Z
    xorq    %rbp, %rbp                # k = 0
.L1_middle:
    vbroadcastsd (%r14,%rbp,8), %ymm0 # broadcast Y[i][k]

    # Inner vector loop
    xorq    %rax, %rax
.L1_inner_vec:
    vmovupd (%r15,%rax,8), %ymm1      # load Z[k][j:j+4]
    vmulpd  %ymm0, %ymm1, %ymm2       # ymm2 = broadcast * Z
    vmovupd (%r13,%rax,8), %ymm1      # load X[i][j:j+4]
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate
    vmovupd %ymm1, (%r13,%rax,8)      # store X[i][j:j+4]
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L1_inner_vec

    # Inner scalar tail
.L1_inner_scalar:
    cmpq    %rsi, %rax                # q = nj
    jge     .L1_inner_done
    vmovsd  %xmm0, %xmm1              # scalar from broadcast
    vmulsd  (%r15,%rax,8), %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_inner_scalar
.L1_inner_done:

    addq    %r11, %r15                # row_Z += stride_X
    incq    %rbp
    cmpq    %rdx, %rbp                # r = nk
    jne     .L1_middle

    addq    %r11, %r13                # row_X += stride_X
    addq    -8(%rsp), %r14            # row_Y += stride_Y
    incq    %rbx
    cmpq    %rdi, %rbx                # p = ni
    jne     .L1_outer

    # ---------------------------------------------------------
    # Product 2: F = C * D
    #   p = nj (rsi), r = nm (r8), q = nl (rcx)
    #   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
    # ---------------------------------------------------------
    movq    %rcx, %r10
    andq    $-4, %r10                 # r10 = q_vec = nl & -4
    movq    %rcx, %r11
    shlq    $3, %r11                  # r11 = stride_X = nl * 8
    movq    %r8, %rax
    shlq    $3, %rax                  # rax = nm * 8 = stride_Y
    movq    %rax, -8(%rsp)
    movq    88(%rsp), %r12            # base_Z = D
    movq    72(%rsp), %r13            # base_X = F
    movq    80(%rsp), %r14            # base_Y = C
    xorq    %rbx, %rbx                # i = 0

.L2_outer:
    xorq    %rax, %rax
.L2_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L2_zero_vec
.L2_zero_scalar:
    cmpq    %rcx, %rax                # q = nl
    jge     .L2_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L2_zero_scalar
.L2_zero_done:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.L2_middle:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.L2_inner_vec:
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L2_inner_vec
.L2_inner_scalar:
    cmpq    %rcx, %rax
    jge     .L2_inner_done
    vmovsd  %xmm0, %xmm1
    vmulsd  (%r15,%rax,8), %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L2_inner_scalar
.L2_inner_done:

    addq    %r11, %r15
    incq    %rbp
    cmpq    %r8, %rbp                 # r = nm
    jne     .L2_middle

    addq    %r11, %r13
    addq    -8(%rsp), %r14
    incq    %rbx
    cmpq    %rsi, %rbx                # p = nj
    jne     .L2_outer

    # ---------------------------------------------------------
    # Product 3: G = E * F
    #   p = ni (rdi), r = nj (rsi), q = nl (rcx)
    #   X = G (96(%rsp)), Y = E (r9), Z = F (72(%rsp))
    # ---------------------------------------------------------
    movq    %rcx, %r10
    andq    $-4, %r10                 # r10 = q_vec = nl & -4
    movq    %rcx, %r11
    shlq    $3, %r11                  # r11 = stride_X = nl * 8
    movq    %rsi, %rax
    shlq    $3, %rax                  # rax = nj * 8 = stride_Y
    movq    %rax, -8(%rsp)
    movq    72(%rsp), %r12            # base_Z = F
    movq    96(%rsp), %r13            # base_X = G
    movq    %r9, %r14                 # base_Y = E
    xorq    %rbx, %rbx                # i = 0

.L3_outer:
    xorq    %rax, %rax
.L3_zero_vec:
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L3_zero_vec
.L3_zero_scalar:
    cmpq    %rcx, %rax                # q = nl
    jge     .L3_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L3_zero_scalar
.L3_zero_done:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.L3_middle:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorq    %rax, %rax
.L3_inner_vec:
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L3_inner_vec
.L3_inner_scalar:
    cmpq    %rcx, %rax
    jge     .L3_inner_done
    vmovsd  %xmm0, %xmm1
    vmulsd  (%r15,%rax,8), %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L3_inner_scalar
.L3_inner_done:

    addq    %r11, %r15
    incq    %rbp
    cmpq    %rsi, %rbp                # r = nj
    jne     .L3_middle

    addq    %r11, %r13
    addq    -8(%rsp), %r14
    incq    %rbx
    cmpq    %rdi, %rbx                # p = ni
    jne     .L3_outer

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
.size mm3, .-mm3

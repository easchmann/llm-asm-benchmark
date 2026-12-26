.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # B
    movq    %rcx, %r14        # tmp
    movq    %r8,  %r15        # x
    # r9 is y (caller-saved, but we keep it in r9)

    # Broadcast alpha and beta to YMM registers for vector scaling
    vbroadcastsd %xmm0, %ymm10   # ymm10 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm11   # ymm11 = [beta, beta, beta, beta]

    # ------------------------------------------------------------------
    # First loop: tmp = A * x
    # ------------------------------------------------------------------
    movq    %r12, %rdi        # rowA = A
    xorq    %rax, %rax        # i = 0

.L_outer_A:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector sum = 0
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar sum = 0
    xorq    %rcx, %rcx                # j = 0

.L_inner_A:
    leaq    4(%rcx), %rdx
    cmpq    %rbx, %rdx
    ja      .L_tail_A                 # if j+4 > n, handle tail

    # Load 4 doubles from A[i, j:j+4] and x[j:j+4]
    vmovupd (%rdi,%rcx,8), %ymm1      # A row segment
    vmovupd (%r15,%rcx,8), %ymm2      # x segment
    vmulpd  %ymm1, %ymm2, %ymm1       # A * x
    vaddpd  %ymm1, %ymm0, %ymm0       # sum_vec += A * x
    addq    $4, %rcx
    jmp     .L_inner_A

.L_tail_A:
    cmpq    %rbx, %rcx
    jge     .L_done_inner_A
.L_scalar_A:
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_scalar_A

.L_done_inner_A:
    # Horizontal sum of ymm0 into xmm3
    vextractf128 $1, %ymm0, %xmm4     # high 128 bits
    vaddpd  %xmm4, %xmm0, %xmm0       # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # hadd: xmm0[0] += xmm0[1]
    vaddsd  %xmm0, %xmm3, %xmm3       # total sum in xmm3

    # Store tmp[i] = sum
    vmovsd  %xmm3, (%r14,%rax,8)

    # Advance rowA by n*8 bytes
    leaq    (%rdi,%rbx,8), %rdi
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer_A

    # ------------------------------------------------------------------
    # Second loop: y = beta * (B * x) + alpha * tmp
    # ------------------------------------------------------------------
    movq    %r13, %rsi        # rowB = B
    xorq    %rax, %rax        # i = 0

.L_outer_B:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector sum = 0
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar sum = 0
    xorq    %rcx, %rcx                # j = 0

.L_inner_B:
    leaq    4(%rcx), %rdx
    cmpq    %rbx, %rdx
    ja      .L_tail_B

    vmovupd (%rsi,%rcx,8), %ymm1      # B row segment
    vmovupd (%r15,%rcx,8), %ymm2      # x segment
    vmulpd  %ymm1, %ymm2, %ymm1       # B * x
    vaddpd  %ymm1, %ymm0, %ymm0       # sum_vec += B * x
    addq    $4, %rcx
    jmp     .L_inner_B

.L_tail_B:
    cmpq    %rbx, %rcx
    jge     .L_done_inner_B
.L_scalar_B:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_scalar_B

.L_done_inner_B:
    # Horizontal sum of ymm0 into xmm0, then add to scalar sum xmm3
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3       # xmm3 = dot(B[i], x)

    # y[i] = beta * dot(B*x) + alpha * tmp[i]
    vmulsd  %xmm11, %xmm3, %xmm3      # beta * dot(B*x)
    vmovsd  (%r14,%rax,8), %xmm4      # tmp[i]
    vmulsd  %xmm10, %xmm4, %xmm4      # alpha * tmp[i]
    vaddsd  %xmm4, %xmm3, %xmm3       # y[i]
    vmovsd  %xmm3, (%r9,%rax,8)       # store to y

    # Advance rowB by n*8 bytes
    leaq    (%rsi,%rbx,8), %rsi
    incq    %rax
    cmpq    %rbx, %rax
    jl      .L_outer_B

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv

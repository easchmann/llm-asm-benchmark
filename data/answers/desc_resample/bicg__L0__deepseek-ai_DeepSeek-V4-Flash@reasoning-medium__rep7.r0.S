    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into stable registers
    movq %rdi, %rbx        # m
    movq %rsi, %r12        # n
    movq %rdx, %r13        # A
    movq %rcx, %r14        # s
    movq %r8,  %r15        # q
    movq %r9,  %rbp        # p
    movq 8(%rsp), %rsi     # r

    # Initialize s[0..m-1] = 0.0
    xorps %xmm0, %xmm0
    xorq  %rax, %rax
.Lzero_loop:
    cmpq  %rbx, %rax
    jge   .Lzero_done
    movsd %xmm0, (%r14,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:

    # Main row loop: for i = 0 .. n-1
    xorq  %r8, %r8            # i = 0
    movq  %r13, %rdx          # A_row = A

.Lrow_loop:
    cmpq  %r12, %r8
    jge   .Ldone

    # Load r[i] into xmm7
    movsd (%rsi,%r8,8), %xmm7

    # Initialize q accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # vector part of q
    xorpd  %xmm8, %xmm8           # scalar tail part of q

    # Column loop over j = 0 .. m-1
    xorq  %rax, %rax            # j = 0

.Lcol_vec_loop:
    # if (m - j) >= 4 -> vector path, else scalar tail
    movq  %rbx, %rcx
    subq  %rax, %rcx
    cmpq  $4, %rcx
    jl    .Lcol_vec_done

    # Load 4 doubles from A_row, p, s
    vmovupd (%rdx,%rax,8), %ymm1   # A_row[j..j+3]
    vmovupd (%rbp,%rax,8), %ymm2   # p[j..j+3]
    vmovupd (%r14,%rax,8), %ymm3   # s[j..j+3]

    # q vector accumulation: ymm0 += A_row[j..j+3] * p[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # s update: s[j..j+3] += r[i] * A_row[j..j+3]
    vbroadcastsd %xmm7, %ymm5       # broadcast r[i]
    vmulpd  %ymm1, %ymm5, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)

    addq    $4, %rax
    jmp     .Lcol_vec_loop

.Lcol_vec_done:
    # Reduce ymm0 (4 partial sums) to a single scalar in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    haddpd  %xmm0, %xmm0            # xmm0[0] = sum of two remaining

    # Scalar tail for columns not covered by vector path
    cmpq    %rbx, %rax
    jge     .Lcol_done
.Lcol_tail_loop:
    movsd   (%rdx,%rax,8), %xmm1    # A_val
    movsd   (%rbp,%rax,8), %xmm2    # p_val
    movsd   (%r14,%rax,8), %xmm3    # s_val

    # q scalar accumulation
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm8

    # s update
    mulsd   %xmm7, %xmm1            # r[i] * A_val
    addsd   %xmm3, %xmm1
    movsd   %xmm1, (%r14,%rax,8)

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lcol_tail_loop

.Lcol_done:
    # q[i] = vector_sum + scalar_tail
    addsd   %xmm0, %xmm8
    movsd   %xmm8, (%r15,%r8,8)

    # Advance A_row by m*8 bytes
    movq    %rbx, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rdx

    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg

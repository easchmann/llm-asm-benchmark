    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers or scratch registers
    movq    %rdi, %r12       # m
    movq    %rsi, %r13       # n
    movq    %rdx, %r14       # A
    movq    %rcx, %r15       # s
    movq    %r8,  %rbx       # q
    movq    %r9,  %r10       # p
    movq    16(%rbp), %r11   # r

    # Zero the s[0..m-1] array
    xorl    %edx, %edx               # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0      # zero vector
    movq    %r12, %rax
    andq    $-4, %rax                # vector_end = m & ~3
    testq   %rax, %rax
    jz      .Lzero_s_tail
.Lzero_s_vec:
    vmovupd %ymm0, (%r15,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .Lzero_s_vec
.Lzero_s_tail:
    cmpq    %r12, %rdx
    jge     .Lzero_s_done
.Lzero_s_scalar:
    movsd   %xmm0, (%r15,%rdx,8)
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lzero_s_scalar
.Lzero_s_done:

    # Main loop over rows i = 0 .. n-1
    xorl    %r9d, %r9d               # i = 0
.Lrow_loop:
    cmpq    %r13, %r9
    jge     .Lrow_loop_done

    # row_ptr = A + i*m  (bytes)
    movq    %r9, %rax
    imulq   %r12, %rax               # i*m
    shlq    $3, %rax                 # *8
    leaq    (%r14,%rax), %r8         # row_ptr

    # Load r[i] and broadcast to all 4 lanes
    movsd   (%r11,%r9,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Initialize vector sum (partial dot product)
    vxorpd  %ymm1, %ymm1, %ymm1

    # vector_end = m & ~3
    movq    %r12, %rdx
    andq    $-4, %rdx

    # j = 0
    xorl    %eax, %eax

    # Vectorized inner loop (4 elements at a time)
    cmpq    %rdx, %rax
    jge     .Linner_tail
.Linner_vec:
    vmovupd (%r8,%rax,8),  %ymm3      # A[i*m+j]
    vmovupd (%r10,%rax,8), %ymm4      # p[j]
    vmovupd (%r15,%rax,8), %ymm5      # s[j]

    vmulpd  %ymm3, %ymm2, %ymm6      # r[i] * A[i*m+j]
    vaddpd  %ymm5, %ymm6, %ymm5      # s[j] += ...
    vmovupd %ymm5, (%r15,%rax,8)      # store back

    vmulpd  %ymm3, %ymm4, %ymm7      # A[i*m+j] * p[j]
    vaddpd  %ymm1, %ymm7, %ymm1      # sum += ...

    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Linner_vec

.Linner_tail:
    # Scalar tail: handle remaining elements
    vxorpd  %xmm0, %xmm0, %xmm0      # scalar tail sum = 0
    cmpq    %r12, %rax
    jge     .Ltail_done
.Ltail_loop:
    movsd   (%r8,%rax,8),  %xmm3      # A[i*m+j]
    movsd   (%r10,%rax,8), %xmm4      # p[j]
    movsd   (%r15,%rax,8), %xmm5      # s[j]

    mulsd   %xmm2, %xmm3, %xmm6       # r[i] * A[j]
    addsd   %xmm6, %xmm5
    movsd   %xmm5, (%r15,%rax,8)      # s[j] = ...

    mulsd   %xmm3, %xmm4, %xmm7       # A[j] * p[j]
    addsd   %xmm7, %xmm0              # sum += ...

    incq    %rax
    cmpq    %r12, %rax
    jl      .Ltail_loop
.Ltail_done:

    # Reduce the 4 partial sums in ymm1, add scalar tail sum
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    # store q[i]
    movsd   %xmm1, (%rbx,%r9,8)

    incq    %r9
    jmp     .Lrow_loop
.Lrow_loop_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   bicg, .-bicg

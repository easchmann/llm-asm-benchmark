    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %rbx          # A
    movq    %rcx, %r14          # s
    movq    %r8,  %r15          # q
    movq    %r9,  %rbp          # p
    movq    48(%rsp), %r10      # r

    # stride = m * 8
    movq    %r12, %r11
    shlq    $3, %r11            # r11 = m*8

    # Zero s
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %r12, %rcx
    shrq    $2, %rcx
.Lzero_vec:
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     .Lzero_vec
    movq    %r12, %rcx
    andq    $3, %rcx
.Lzero_tail:
    testq   %rcx, %rcx
    je      .Lzero_done
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .Lzero_tail
.Lzero_done:

    # Outer loop over i
    xorq    %r8, %r8            # i = 0 (use full 64-bit)
.Louter:
    cmpq    %r13, %r8
    jge     .Ldone

    # q[i] = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r15,%r8,8)

    # load r[i]
    movsd   (%r10,%r8,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # q accumulator vector
    vxorps  %ymm3, %ymm3, %ymm3

    # row pointer A + i*stride
    movq    %r8, %rdx
    imulq   %r11, %rdx
    leaq    (%rbx,%rdx), %rsi   # rsi = A[i]

    # inner loop over j in chunks of 4
    xorl    %eax, %eax          # j
    movq    %r12, %rcx
    shrq    $2, %rcx
.Linner_vec:
    vmovupd (%rsi,%rax,8), %ymm4   # A[j]
    vmovupd (%rbp,%rax,8), %ymm5   # p[j]

    # s update
    vmulpd  %ymm2, %ymm4, %ymm6
    vmovupd (%r14,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r14,%rax,8)

    # q accumulation
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %rax
    decq    %rcx
    jnz     .Linner_vec

    # Tail for inner loop (scalar)
    movq    %r12, %rcx
    andq    $3, %rcx
    # rdx = m - (m%4) = (m & ~3)
    movq    %r12, %rdx
    andq    $-4, %rdx
    # scalar tail accumulator for q
    vxorpd  %xmm4, %xmm4, %xmm4   # tail_sum (use full 128-bit)
.Ltail_j:
    testq   %rcx, %rcx
    je      .Lreduce_q
    # A element
    movq    %rdx, %rdi
    movsd   (%rsi,%rdi,8), %xmm5   # a
    # s[j] += r_val * a
    mulsd   %xmm2, %xmm5
    movsd   (%r14,%rdi,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r14,%rdi,8)
    # q accumulator
    movsd   (%rsi,%rdi,8), %xmm5   # reload a
    mulsd   (%rbp,%rdi,8), %xmm5   # a * p[j]
    addsd   %xmm5, %xmm4           # add to tail q sum
    incq    %rdx
    decq    %rcx
    jmp     .Ltail_j

.Lreduce_q:
    # Reduce ymm3 to scalar
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3   # xmm3 = low + high
    vhaddpd %xmm3, %xmm3, %xmm3   # horizontal add -> xmm3[0] = sum
    vaddsd  %xmm3, %xmm4, %xmm4   # add vector sum and tail sum
    # Store to q[i]
    vmovsd  %xmm4, (%r15,%r8,8)

    incq    %r8
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size bicg, .-bicg

    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument r from the stack
    movq    8(%rsp), %r10

    # Clear s (m elements)
    # Use rcx = s pointer, rdi = m
    xorl    %eax, %eax
.Lclear_s_loop:
    cmpq    %rax, %rdi
    jle     .Lclear_s_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_loop
.Lclear_s_done:

    # Set up vector count: r11 = m & -4
    movq    %rdi, %r11
    andq    $-4, %r11

    # Save n in r12, m in r13, p in r14, s in r15
    movq    %rsi, %r12          # n
    movq    %rdi, %r13          # m
    movq    %r9, %r14           # p
    movq    %rcx, %r15          # s

    # Main loop over rows i = 0 .. n-1
    # Use rsi as row counter (count down)
    movq    %r12, %rsi          # row counter = n
    movq    %rdx, %rax          # rax = row pointer (A + i*m)
    movq    %r10, %r9           # r9 = r pointer
    movq    %r8, %r10           # r10 = q pointer

.Lrow_loop:
    # Reset for this row
    vpxor   %ymm2, %ymm2, %ymm2  # sum = 0
    vbroadcastsd (%r9), %ymm3    # r[i] broadcast

    # Vector part
    xorl    %eax, %eax           # j = 0
    cmpq    %r11, %rax
    jge     .Lscalar_part
.Lvector_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%rax,%rdx,1), %ymm4
    # Load p[j..j+3] into ymm5
    vmovupd (%rax,%r14,1), %ymm5
    # sum += A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    # update s[j..j+3] += A * r[i]
    vmovupd (%rax,%r15,1), %ymm5    # s[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm4     # A * r[i]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rax,%r15,1)
    
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lvector_loop

.Lscalar_part:
    # Reduce ymm2 to scalar in xmm0
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # low + high
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm0     # scalar sum in xmm0

    # Scalar tail for j from r11 to m-1
    movq    %r11, %rax
    cmpq    %r13, %rax
    jge     .Lstore_q
.Lscalar_tail:
    # load A[i][j]
    movsd   (%rdx,%rax,8), %xmm4   # A[i][j]
    # sum += A * p[j]
    movsd   (%r14,%rax,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm0
    # s[j] += A * r[i]
    movsd   (%r15,%rax,8), %xmm6
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r15,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lscalar_tail

.Lstore_q:
    # store q[i] = scalar sum
    movsd   %xmm0, (%r10)

    # Advance pointers
    leaq    (%rdx,%r13,8), %rdx    # A += m*8
    addq    $8, %r9                # r++
    addq    $8, %r10               # q++
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size bicg, .-bicg

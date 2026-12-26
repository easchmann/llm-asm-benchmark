    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument r from the stack
    movq    8(%rsp), %r10

    # Clear s (m elements)
    xorl    %eax, %eax
    movq    %rcx, %r11         # keep original s pointer in r11 for now
    # Alias: s is in rcx, m in rdi
    movq    %rdi, %r9          # use r9 as counter for clearing
    xorl    %eax, %eax
.Lclear_s_loop:
    cmpq    %rax, %r9
    jle     .Lclear_s_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_loop
.Lclear_s_done:

    # Set up vector count
    movq    %rdi, %r11
    andq    $-4, %r11          # r11 = m & -4

    # Main loop over rows i = 0 .. n-1
    xorl    %esi, %esi         # i = 0 (we can reuse esi for row index)
    movq    %rdx, %rax          # rax = row pointer (A + i*m)
    movq    %r10, %r9           # r9 = r + i
    movq    %r8, %r10           # r10 = q + i
    movq    %rsi, %rcx          # rcx = i (will be used for q store)
    
.Lrow_loop:
    cmpq    %rsi, %r12          # r12 currently unused, we'll use rsi count separately
    # Actually we need to compare i with n. We'll use a separate counter.
    # Let's set r12 = n initially.
    
    # redo: we need to control loop with n counter
    # Let's put n in r12
    movq    %rsi, %r12          # temporary
    # (Simpler: we'll count down from n)
    
    # Reset for this row
    vpxor   %ymm2, %ymm2, %ymm2  # sum = 0
    vbroadcastsd (%r9), %ymm3    # r[i] broadcast
    
    # Vector part
    xorl    %eax, %eax           # j = 0
    cmpq    %r11, %rax
    jge     .Lscalar_part
.Lvector_loop:
    vmovupd (%rax,%rdx,1), %ymm4    # A[i][j..j+3]
    vmovupd (%rax,%r8,1), %ymm5     # p[j..j+3] (r8 is p base)
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    # update s[j..j+3] += A[i][j..j+3] * r[i]
    vmovupd (%rax,%rcx,1), %ymm5    # s[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rax,%rcx,1)
    
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lvector_loop

.Lscalar_part:
    # Reduce ymm2 to scalar
    vzeroupper
    vmovapd %ymm2, %xmm4
    vperm2f128 $1, %ymm2, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm0   # scalar sum in xmm0

    # Scalar tail for j from r11 to m-1
    movq    %r11, %rax
    cmpq    %rdi, %rax
    jge     .Lstore_q
.Lscalar_tail:
    # load A[i][j]
    movsd   (%rdx,%rax,8), %xmm4   # A[i][j]
    # sum += A * p[j]
    movsd   (%r8,%rax,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm0
    # s[j] += A * r[i]
    movsd   (%rcx,%rax,8), %xmm6
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_tail

.Lstore_q:
    # store q[i] = scalar sum
    movsd   %xmm0, (%r10)

    # Advance pointers
    leaq    (%rdx,%rdi,8), %rdx    # A += m*8
    addq    $8, %r9                # r++
    addq    $8, %r10               # q++
    incq    %rsi
    cmpq    %r12, %rsi
    jl      .Lrow_loop

    vzeroupper
    ret
    .size bicg, .-bicg

    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # Arguments (System V AMD64 ABI):
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # 8(%rbp) = r (after 8 pushes, original RSP+8 is at RBP+8)
    # Wait, let's verify stack layout.
    # On entry:
    # RSP -> return address
    # RSP+8 -> r
    #
    # After pushes:
    # push rbp: RSP-8
    # push rbx: RSP-8
    # push r12: RSP-8
    # push r13: RSP-8
    # push r14: RSP-8
    # push r15: RSP-8
    # push r10: RSP-8
    # push r11: RSP-8
    # mov rsp, rbp
    #
    # RBP now points to the location of the last push (r11).
    # Original RSP is RBP + 8*8 = RBP + 64.
    # r was at Original RSP + 8 = RBP + 64 + 8 = RBP + 72.
    
    movq    72(%rbp), %r10  # %r10 = r pointer

    # Save arguments to callee-saved / dedicated registers
    movq    %rdi, %r11      # m
    movq    %rsi, %r14      # n
    movq    %rdx, %r12      # A base pointer
    movq    %rcx, %rbx      # s pointer
    movq    %r8,  %r15      # q pointer
    movq    %r9,  %r13      # p pointer

    # --- Zero s array ---
    # m is in %r11
    # Number of full 4-double vectors: m / 4
    movq    %r11, %rax
    shrq    $2, %rax        # m / 4
    testq   %rax, %rax
    jz      .Lzero_s_vec_done

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rcx      # rcx = current s pointer

.Lzero_s_vec:
    vmovapd %ymm0, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jne     .Lzero_s_vec
.Lzero_s_vec_done:

    # Zero remaining m % 4 elements
    movq    %r11, %rax
    andq    $3, %rax        # m % 4
    testq   %rax, %rax
    jz      .Lzero_s_tail_done

    # rcx already points to the end of the vectorized zeroing part
    # (which is correct for the start of the tail)
    vxorpd  %xmm1, %xmm1, %xmm1

.Lzero_s_tail:
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jne     .Lzero_s_tail
.Lzero_s_tail_done:

    # --- Main Loop: for i = 0 to n-1 ---
    xorq    %rax, %rax      # i = 0

.Louter_loop:
    cmpq    %r14, %rax      # i < n?
    jge     .Louter_loop_done

    # Load r[i]
    leaq    (%r10, %rax, 8), %rcx
    movsd   (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0  # %ymm0 = r[i]

    # Initialize dot product accumulator
    vxorpd  %ymm1, %ymm1, %ymm1
    # Initialize tail dot product accumulator
    vxorpd  %xmm5, %xmm5, %xmm5

    # Calculate pointer to current row A[i]
    # A_row = A + i * m * 8
    movq    %r11, %rdx      # m
    imulq   %rax, %rdx
    salq    $3, %rdx        # m * 8 * i
    leaq    (%r12, %rdx), %rsi  # %rsi = A + i*m*8

    # Set up pointers for inner loop
    movq    %r13, %rcx      # %rcx = p (start)
    movq    %rbx, %rdx      # %rdx = s (start)
    
    # Vectorized inner loop part
    # Number of 4-double vectors: m / 4
    movq    %r11, %rcx_tmp  # Can't use rcx_tmp. Use a general reg. 
    # Let's use %r12 temporarily? No, %r12 is A base.
    # We have %rax (i), %r10 (r), %r11 (m), %r13 (p), %r14 (n), %r15 (q), %rbx (s), %r12 (A)
    # We are using %rsi (A_row), %rcx (p_ptr), %rdx (s_ptr)
    # We need a counter. %rax is i. Let's use %rcx? No, %rcx is p_ptr.
    # Let's save p_ptr and s_ptr, and use %rcx and %rdx for counting? 
    # Better: 
    # Let's just calculate m/4 into a register we can afford to clobber or reuse.
    # We can use %r12? No.
    # Let's use %rax? No, that's i.
    # Let's use %r11? No, that's m.
    # Let's use %r10? No, that's r.
    # Let's use %r13? No, that's p base.
    # Let's use %r14? No, that's n.
    # Let's use %r15? No, that's q.
    # Let's use %rbx? No, that's s base.
    # We have %rsi, %rcx, %rdx used for pointers.
    # We can calculate the loop count in a scratch register like %r8 or %r9?
    # %r8 and %r9 were input args but we moved them to %r15 and %r13.
    # So %r8 and %r9 are free? 
    # Wait, %r8 and %r9 are caller-saved. We can use them.
    # Let's use %r8 for the vector count.
    
    movq    %r11, %r8
    shrq    $2, %r8         # m / 4
    testq   %r8, %r8
    jz      .Lvec_done

.Lvec_inner:
    # Load A[i][j..j+3]
    vmovapd (%rsi), %ymm2
    # Load p[j..j+3]
    vmovapd (%rcx), %ymm3

    # Dot product accumulation: ymm1 += ymm2 * ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    # s update: s[j..j+3] += r[i] * A[i][j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm4  # ymm4 = r[i] * A
    vmovapd (%rdx), %ymm3        # ymm3 = s
    vaddpd  %ymm4, %ymm3, %ymm3  # ymm3 += ymm4
    vmovapd %ymm3, (%rdx)        # store s

    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rcx
    addq    $32, %rdx

    decq    %r8
    jne     .Lvec_inner
.Lvec_done:

    # Scalar tail inner loop
    # Number of remaining elements: m % 4
    movq    %r11, %r8
    andq    $3, %r8         # m % 4
    testq   %r8, %r8
    jz      .Ltail_done

.Ltail_inner:
    movsd   (%rsi), %xmm2    # a = A[i][j]
    movsd   (%rcx), %xmm3    # p[j]

    # Dot product tail: xmm5 += a * p[j]
    mulsd   %xmm2, %xmm3     # xmm3 = a * p[j]
    addsd   %xmm3, %xmm5     # xmm5 += ...

    # s update: s[j] += r[i] * a
    movsd   (%rdx), %xmm4    # s[j]
    mulsd   %xmm0, %xmm2     # xmm2 = r[i] * a
    addsd   %xmm2, %xmm4     # xmm4 += ...
    movsd   %xmm4, (%rdx)    # store s[j]

    # Advance pointers
    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %rdx

    decq    %r8
    jne     .Ltail_inner
.Ltail_done:

    # Reduce ymm1 (vector dot product) to scalar
    # ymm1 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm1, %xmm6  # xmm6 = [d2, d3]
    vaddpd       %xmm6, %xmm1, %xmm1  # xmm1 = [d0+d2, d1+d3]
    
    # Now sum the two doubles in xmm1
    # xmm1 = [sum0, sum1]
    movhlps      %xmm1, %xmm6     # xmm6 low = xmm1 high = sum1
    addsd        %xmm6, %xmm1     # xmm1 = sum0 + sum1

    # Add tail accumulator
    addsd        %xmm5, %xmm1

    # Store result to q[i]
    leaq    (%r15, %rax, 8), %rcx
    movsd   %xmm1, (%rcx)

    # Next iteration
    incq    %rax
    jmp     .Louter_loop

.Louter_loop_done:
    vzeroupper

    # Restore registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg

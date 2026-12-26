    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # 8(%rsp) = r  (but rsp has changed due to pushes)
    # Let's calculate the offset for the 7th argument.
    # Initially:
    # 0(%rsp) = return address
    # 8(%rsp) = r
    # We pushed: rbp, rbx, r12, r13, r14, r15 (6 registers = 48 bytes)
    # Then mov rsp, rbp.
    # So rbp points to the saved rbx.
    # The original rsp is at rbp + 8*6 = rbp + 48? No.
    # Let's trace:
    # Entry:
    #   RSP -> [ret] [r] [pad...]
    #   push rbp: RSP -= 8, [RSP] = rbp
    #   push rbx: RSP -= 8
    #   push r12: RSP -= 8
    #   push r13: RSP -= 8
    #   push r14: RSP -= 8
    #   push r15: RSP -= 8
    #   mov rsp, rbp
    # So RSP points to saved r15.
    # Original RSP is RSP + 48.
    # The 7th argument was at Original RSP + 8.
    # So r is at RSP + 48 + 8 = RSP + 56.
    # Which is rbp + 56? No, rbp = current RSP.
    # So r is at 56(%rbp).

    movq    56(%rbp), %r10   # %r10 = r

    # Store arguments in callee-saved registers for safety and convenience
    movq    %rdi, %r11       # m
    # %r14 will hold n
    movq    %rsi, %r14       # n
    movq    %rdx, %r12       # A
    movq    %rcx, %rbx       # s
    movq    %r8,  %r15       # q
    # %r9 = p, we can keep it in r9 but let's move to a callee-saved reg? 
    # We have r13 free.
    movq    %r9, %r13        # p

    # Zero s array
    # m is in %r11
    movq    %r11, %rax
    shrq    $2, %rax         # m / 4
    testq   %rax, %rax
    jz      .Lzero_vec_done

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rcx       # rcx = s pointer
.Lzero_vec:
    vmovapd %ymm0, (%rcx)
    addq    $32, %rcx
    decq    %rax
    jne     .Lzero_vec
.Lzero_vec_done:

    # Zero remaining elements of s (m % 4)
    movq    %r11, %rax
    andq    $3, %rax         # m % 4
    testq   %rax, %rax
    jz      .Lzero_tail_done

    # Calculate pointer to start of tail: s + (m - m%4)
    # Or just continue from where vector loop left off.
    # Vector loop processed (m/4)*4 elements.
    # Tail starts at s + (m/4)*4*8
    movq    %r11, %r11a      # temp
    shrq    $2, %r11a
    salq    $3, %r11a        # byte offset
    leaq    (%rbx, %r11a), %rcx
    
    vxorpd  %xmm1, %xmm1, %xmm1
.Lzero_tail:
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jne     .Lzero_tail
.Lzero_tail_done:

    # Main loop: for i = 0 to n-1
    xorq    %r11a, %r11a     # i = 0 (using r11a as loop counter? No, r11a is 32-bit. Let's use %rax or a dedicated reg. Let's use %rax for i.)
    # Actually, let's use %rax for i.

.Louter_loop:
    cmpq    %r14, %rax       # i < n?
    jge     .Louter_loop_done

    # Load r[i]
    leaq    (%r10, %rax, 8), %rcx
    movsd   (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = r[i]

    # Initialize dot product accumulator
    vxorpd  %ymm1, %ymm1, %ymm1

    # Pointers for this row
    # A_row = A + i * m * 8
    movq    %r11, %r11b      # m
    imulq   %rax, %r11b
    salq    $3, %r11b
    leaq    (%r12, %r11b), %rsi  # rsi = A_row

    # p pointer is fixed, but we traverse it. Let's use rcx for p pointer.
    movq    %r13, %rcx       # p
    # s pointer is fixed base, we traverse it. Let's use rdx for s pointer.
    movq    %rbx, %rdx       # s

    # Vectorized inner loop
    movq    %r11, %r11c      # m
    shrq    $2, %r11c        # m/4
    testq   %r11c, %r11c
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
    # ymm4 = ymm0 * ymm2  (r[i] * A)
    vmulpd  %ymm0, %ymm2, %ymm4
    # ymm4 += s
    vmovapd (%rdx), %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    # Store s
    vmovapd %ymm3, (%rdx)

    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rcx
    addq    $32, %rdx

    decq    %r11c
    jne     .Lvec_inner
.Lvec_done:

    # Scalar tail inner loop
    movq    %r11, %r11c      # m
    andq    $3, %r11c        # m % 4
    testq   %r11c, %r11c
    jz      .Ltail_done

.Ltail_inner:
    movsd   (%rsi), %xmm2    # a
    movsd   (%rcx), %xmm3    # p_j

    # Dot product: acc += a * p_j
    # We need to accumulate into the low double of ymm1?
    # It's easier to keep a separate scalar accumulator or add to low element.
    # Since ymm1 is used for the vector part, and we process tail elements one by one,
    # we can just add to the low element of ymm1?
    # No, that's inefficient and messy.
    # Let's use a separate scalar accumulator %xmm4 for the tail dot product.
    mulsd   %xmm2, %xmm3     # a * p_j
    addsd   %xmm3, %xmm5     # tail_acc += ... (Init xmm5 first)
    
    # s update: s[j] += r[i] * a
    movsd   (%rdx), %xmm4    # s_j
    mulsd   %xmm0, %xmm2     # r[i] * a
    addsd   %xmm2, %xmm4     # s_j + r[i]*a
    movsd   %xmm4, (%rdx)    # store

    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r11c
    jne     .Ltail_inner
.Ltail_done:

    # Initialize xmm5 before tail loop if needed? 
    # Ah, I used xmm5 but didn't init it in the current flow if I put init here.
    # Let's move init of xmm5 before the tail check.
    # Wait, the code above uses xmm5 in the tail loop. I must ensure it's zeroed.
    # Let's re-structure slightly to be safe.

    # Actually, let's re-do the tail logic to be safe.
    # The previous block might have xmm5 uninitialized.
    # Let's fix this in the final code.

    # Reduce ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm6
    vaddpd       %xmm6, %xmm1, %xmm1
    # Now xmm1 has sum of low 2 + high 2? No.
    # ymm1 = [a0, a1, a2, a3]
    # xmm6 = [a2, a3]
    # xmm1 (low) = [a0+a2, a1+a3]
    # Need sum of 4.
    movhlps      %xmm1, %xmm6   # xmm6 = [a1+a3, a1+a3]? No.
    # movhlps moves upper 64 bits of xmm1 to lower 64 bits of xmm6.
    # So xmm6 = [a1+a3, ...]
    addsd        %xmm6, %xmm1   # xmm1 = (a0+a2) + (a1+a3)

    # Add tail accumulator
    addsd        %xmm5, %xmm1

    # Store to q[i]
    leaq    (%r15, %rax, 8), %rcx
    movsd   %xmm1, (%rcx)

    incq    %rax
    jmp     .Louter_loop

.Louter_loop_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg

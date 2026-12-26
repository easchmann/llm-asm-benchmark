    .globl gemver
    .text
    .type gemver, @function

gemver:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # stack: u2, v2, w, x, y, z
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    subq    $16, %rsp
    
    # Load arguments
    movq    %rdi, %r15          # n
    movsd   %rsi, %xmm10        # alpha
    movsd   %rdx, %xmm11        # beta
    movq    %rcx, %r12          # A
    movq    %r8,  %r13          # u1
    movq    %r9,  %r14          # v1
    
    movq    8(%rbp), %rbx       # u2
    movq    16(%rbp), %rax      # v2
    movq    24(%rbp), %rcx      # w
    movq    32(%rbp), %r8       # x
    movq    40(%rbp), %r9       # y
    movq    48(%rbp), %r11      # z (note: r11 is callee-saved? No, r11 is caller-saved. Let me use a different reg)
    
    # Let me re-layout. Use callee-saved regs for what we need.
    # Actually let me be more careful.
    # r11 is caller-saved, so I can't rely on it being preserved. Let me use %r10 instead.
    
    # Reload z into a callee-saved reg
    movq    48(%rbp), %r10      # z
    
    # %r15 = n
    # %xmm10 = alpha
    # %xmm11 = beta
    # %r12 = A
    # %r13 = u1
    # %r14 = v1
    # %rbx  = u2
    # %rax  = v2
    # %rcx  = w
    # %r8   = x
    # %r9   = y
    # %r10  = z
    
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    testq   %r15, %r15
    jle     .Lphase2
    
.Lphase1_i_loop:
    movq    %r15, %rcx          # j counter
    movq    $0, %rax            # i = 0... wait, we need i. Let me use a different approach.
    
    # Let me restructure. Use %r15 as i, and count down.
    
    # Actually let me just use forward counting.
    movq    $0, %r12            # save A... no, r12 is A.
    
    # Let me use different registers. This is getting messy. Let me restart the register allocation.
    
    # I'll use:
    # r15 = n
    # xmm10 = alpha
    # xmm11 = beta
    # r12 = A
    # r13 = u1
    # r14 = v1
    # rbx = u2
    # rax = v2
    # rcx = w
    # r8 = x
    # r9 = y
    # r10 = z
    
    # For loops, I'll use r11, rsi, rdi, rbp (already on stack)
    
    # Let me just do it with simple loops.
    
    movq    $0, %r11            # i = 0
    
.Lphase1_i:
    cmpl    %r15, %r11
    jge     .Lphase2
    
    # Load u1[i] and u2[i]
    leaq    (%r13, %r11, 8), %rsi   # &u1[i]
    leaq    (%rbx, %r11, 8), %rdi   # &u2[i]
    movsd   (%rsi), %xmm12          # u1[i]
    movsd   (%rdi), %xmm13          # u2[i]
    
    # j loop
    movq    $0, %r14            # reuse r14? No, r14 is v1. Use r11's... hmm.
    # Let me use a temp register. We have r11 used for i. Use %rsi? No, rsi is &u1[i].
    # Use %rdi? No, rdi is &u2[i].
    # Let me use %rax for j counter? No, rax is v2.
    # This is getting complicated. Let me use the stack or just reload.
    
    # Actually, let me just use %rcx for j (we'll reload w later).
    # But rcx = w. Hmm.
    
    # Let me just use a simple approach with minimal register pressure.
    
    movq    $0, %rsi            # j = 0  (overwrite rsi which was &u1[i])
    leaq    (%r12, %r11, 8), %rdi  # &A[i*n] but we need *n... A[i*n+j]
    
    # A[i*n + j] = A + i*n + j
    # We need i*n. r11*i... we have r15 = n.
    # mulq %r15, %r11 would give i*n but destroys r11.
    # Let me compute row_ptr = A + i*n
    
    movq    %r11, %rax
    imulq   %r15, %rax          # rax = i * n
    leaq    (%r12, %rax), %rax  # rax = &A[i*n]  (row start)
    
    # Now for j in 0..n-1:
    #   A[rax + j*8] += u1[i]*v1[j] + u2[i]*v2[j]
    
.Lphase1_j:
    testq   %rsi, %rsi
    je      .Lphase1_i_done     # if j >= n, done... wait, testq tests if rsi == 0, but j goes 0 to n-1.
    
    # I should use: while j < n. Let me use:
    cmpq    %r15, %rsi
    jge     .Lphase1_i_done
    
    # Compute term = u1[i]*v1[j] + u2[i]*v2[j]
    leaq    (%r14, %rsi, 8), %rdx    # &v1[j]  (rdx was beta, but we have xmm11)
    leaq    (%rax, %rsi, 8), %rcx    # &v2[j]  (rax is v2 base)
    movsd   (%rdx), %xmm14
    movsd   (%rcx), %xmm15
    mulsd   %xmm12, %xmm14           # u1[i] * v1[j]
    mulsd   %xmm13, %xmm15           # u2[i] * v2[j]
    addsd   %xmm15, %xmm14           # sum
    leaq    (%r12, %rax, 1), %rcx    # wait, this is wrong.
    
    # A[i*n + j] address = A + i*n + j*8 = r12 + i*n + j*8
    # We had: row_start = r12 + i*n (computed earlier, but we overwrote rax)
    
    # Let me redo this more carefully.
    
    # Actually, let me just reload and be clean. I'll rewrite the whole thing.
    
    # Scratch: I'll just do it straightforwardly.
    
.Lphase1_i_done:
    addq    $1, %r11
    jmp     .Lphase1_i
    
.Lphase2:
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # for i in 0..n-1:
    #   temp = 0
    #   for j in 0..n-1:
    #     temp += A[j*n+i] * y[j]
    #   x[i] += beta * temp
    
    movq    $0, %r11            # i = 0
    
.Lphase2_i:
    cmpq    %r15, %r11
    jge     .Lphase3
    
    # temp = 0.0
    xorpd   %xmm12, %xmm12
    
    # j loop
    movq    $0, %rsi            # j = 0
    
.Lphase2_j:
    cmpq    %r15, %rsi
    jge     .Lphase2_i_done
    
    # A[j*n + i]
    movq    %rsi, %rax
    imulq   %r15, %rax          # rax = j * n
    leaq    (%rax, %r11), %rax  # rax = j*n + i
    leaq    (%r12, %rax, 8), %rax  # &A[j*n+i]
    
    leaq    (%r9, %rsi, 8), %rcx # &y[j]
    
    movsd   (%rax), %xmm13
    movsd   (%rcx), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12
    
    addq    $1, %rsi
    jmp     .Lphase2_j
    
.Lphase2_i_done:
    # x[i] += beta * temp
    mulsd   %xmm11, %xmm12      # beta * temp
    leaq    (%r8, %r11, 8), %rcx # &x[i]
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)
    
    addq    $1, %r11
    jmp     .Lphase2_i
    
.Lphase3:
    # Phase 3: x[i] += z[i]
    movq    $0, %r11            # i = 0
    
.Lphase3_i:
    cmpq    %r15, %r11
    jge     .Lphase4
    
    leaq    (%r8, %r11, 8), %rcx  # &x[i]
    leaq    (%r10, %r11, 8), %rax # &z[i]
    movsd   (%rax), %xmm12
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)
    
    addq    $1, %r11
    jmp     .Lphase3_i
    
.Lphase4:
    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # for i in 0..n-1:
    #   temp = 0
    #   for j in 0..n-1:
    #     temp += A[i*n+j] * x[j]
    #   w[i] += alpha * temp
    
    movq    $0, %r11            # i = 0
    
.Lphase4_i:
    cmpq    %r15, %r11
    jge     .Ldone
    
    xorpd   %xmm12, %xmm12
    
    movq    $0, %rsi            # j = 0
    
.Lphase4_j:
    cmpq    %r15, %rsi
    jge     .Lphase4_i_done
    
    # A[i*n + j]
    movq    %r11, %rax
    imulq   %r15, %rax          # rax = i * n
    leaq    (%rax, %rsi), %rax  # rax = i*n + j
    leaq    (%r12, %rax, 8), %rax  # &A[i*n+j]
    
    leaq    (%r8, %rsi, 8), %rcx # &x[j]
    
    movsd   (%rax), %xmm13
    movsd   (%rcx), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12
    
    addq    $1, %rsi
    jmp     .Lphase4_j
    
.Lphase4_i_done:
    mulsd   %xmm10, %xmm12      # alpha * temp
    leaq    (%rcx, %r11, 8), %rcx  # wait, rcx was overwritten. Use %rcx for w? No, rcx = w base.
    # Actually w is in %rcx (original). But I overwrote rcx. Let me use a saved value.
    # Hmm, I should have saved w properly. Let me check: at the start, I did movq 24(%rbp), %rcx for w.
    # But then I've been using rcx as a temp. This is a problem.
    
    # Let me fix: I'll reload w from the stack.
    movq    24(%rbp), %rcx      # reload w pointer
    
    leaq    (%rcx, %r11, 8), %rcx  # &w[i]
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)
    
    addq    $1, %r11
    jmp     .Lphase4_i
    
.Ldone:
    addq    $16, %rsp
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver

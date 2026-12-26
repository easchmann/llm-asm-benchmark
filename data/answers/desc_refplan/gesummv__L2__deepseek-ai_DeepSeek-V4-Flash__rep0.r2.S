    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: n in rdi, alpha in xmm0, beta in xmm1,
    # A in rsi, B in rdx, tmp in rcx, x in r8, y in r9
    
    # Save a copy of n since rdi will be used for other things
    # We'll use r10 = row index, r11 = column index, rax = vector limit
    
    # Compute rax = n & -4  (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax       # rax = number of vector columns
    
    # Compute stride = 8*n
    movq    %rdi, %r11
    shlq    $3, %r11        # r11 = 8*n  (stride)
    
    # r10 = row index i
    xorq    %r10, %r10
    
.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Ldone
    
    # Clear accumulators ymm2 (A) and ymm3 (B)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    
    # Vector part: use r12 as column index (but we need to preserve it, 
    # so we'll use rcx instead since tmp is only store)
    xorq    %rcx, %rcx      # j = 0
    
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_start
    
    # Load x[j..j+3] into ymm4
    vmovupd (%r8,%rcx,8), %ymm4
    
    # A[i][j..j+3] * x[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    # B[i][j..j+3] * x[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    
    addq    $4, %rcx
    jmp     .Lvector_loop
    
.Lscalar_start:
    # Reduce ymm2 to scalar in xmm2, ymm3 to scalar in xmm3
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2   # now xmm2 has A-sum
    
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3   # now xmm3 has B-sum
    
    # Scalar tail: store original column index (use rcx, which now holds rax)
    # We need to use a register that works. Use rcx as j (it's caller-saved).
    # But rcx is tmp pointer... We'll save tmp pointer to r12? No, r12 is callee-saved.
    # Better: use the stack to preserve tmp pointer, or better yet, use rcx for j
    # and keep tmp pointer on the stack.
    pushq   %rcx                # save tmp pointer
    movq    %rax, %rcx          # j = rax
    movq    %rdi, %r12          # save n in r12? No, r12 is callee-saved.
    # Use r13? No. We'll store n on the stack too.
    pushq   %rdi                # save n
    pushq   %rsi                # save A pointer
    pushq   %rdx                # save B pointer
    pushq   %r8                 # save x pointer
    # Now we can use rsi, rdx, r8, rdi freely
    # Set up j in r10? No, r10 is row index. Use rdi for j.
    movq    %rax, %rdi          # j = rax
    
.Lscalar_loop:
    cmpq    %rsp, %rdi          # This is wrong, fix below
    # Need to restore registers properly. Let's just redo this part.
    
    # Actually, let's just use the stack to store tmp, n, A, B, x pointers
    # and use rcx, rsi, rdx, r8 freely.
    
    # Redo cleanly:
    # Save all needed values on stack
    pushq   %rcx                # save tmp pointer
    pushq   %rdi                # save n
    pushq   %rsi                # save A 
    pushq   %rdx                # save B
    pushq   %r8                 # save x
    pushq   %r9                 # save y
    
    movq    8(%rsp), %rdi       # restore n from stack (after 6 pushes, n is at rsp+40? No)
    # This is getting messy. Let's just use rcx for the column index and r12 for n, 
    # but save/restore r12 around. Actually r12 is callee-saved, so we must save/restore it.
    # The simplest: push r12, r13, r14, r15 at start and restore at end.
    
    # Actually the requirement is to preserve callee-saved registers. So let's save them.
    
    .Lscalar_loop:
    # I'll rewrite this properly now.
    
    # Final version - just use r11 as column index instead.
    # Let's start over with the whole function.
    
    # Complete rewrite:
    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save callee-saved registers we use
    pushq   %r12
    pushq   %r13
    
    # n in rdi, alpha in xmm0, beta in xmm1, A in rsi, B in rdx, 
    # tmp in rcx, x in r8, y in r9
    
    # Compute rax = n & -4 (vector count)
    movq    %rdi, %rax
    andq    $-4, %rax
    
    # stride = 8*n in r13
    movq    %rdi, %r13
    shlq    $3, %r13
    
    # r10 = row index i, r12 = column index j
    xorq    %r10, %r10
    
.Lrow:
    cmpq    %rdi, %r10
    jae     .Ldone
    
    # Clear accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    
    # Vector loop
    xorq    %r12, %r12
.Lvec:
    cmpq    %rax, %r12
    jge     .Lscalar
    
    vmovupd (%r8,%r12,8), %ymm4
    vmovupd (%rsi,%r12,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    vmovupd (%rdx,%r12,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    
    addq    $4, %r12
    jmp     .Lvec
    
.Lscalar:
    # Reduce
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    
    # Scalar tail loop
    movq    %rax, %r12
.Lscalar_loop:
    cmpq    %rdi, %r12
    jge     .Lstore
    
    movsd   (%rsi,%r12,8), %xmm4
    mulsd   (%r8,%r12,8), %xmm4
    addsd   %xmm4, %xmm2
    
    movsd   (%rdx,%r12,8), %xmm4
    mulsd   (%r8,%r12,8), %xmm4
    addsd   %xmm4, %xmm3
    
    incq    %r12
    jmp     .Lscalar_loop
    
.Lstore:
    # tmp[i] = A-sum
    movsd   %xmm2, (%rcx,%r10,8)
    
    # y[i] = alpha*A + beta*B
    vmovsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9,%r10,8)
    
    # Advance row pointers
    addq    %r13, %rsi
    addq    %r13, %rdx
    
    incq    %r10
    jmp     .Lrow
    
.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    ret
    .size gesummv, .-gesummv

    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack for 16-byte alignment
    
    # Arguments:
    # %rdi = n (long)
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = u1
    # %rcx = v1
    # %r8  = u2
    # %r9  = v2
    # 16(%rbp) = w
    # 24(%rbp) = x
    # 32(%rbp) = y
    # 40(%rbp) = z
    
    movq    %rdi, %r15         # Save n
    movq    %rsi, %rbx         # Save A
    movq    %rdx, %r12         # Save u1
    movq    %rcx, %r13         # Save v1
    movq    %r8,  %r14         # Save u2
    movq    %r9,  %rsi         # Save v2 (reuse %rsi)
    
    movq    16(%rbp), %rdx     # w
    movq    24(%rbp), %rcx     # x
    movq    32(%rbp), %r8      # y
    movq    40(%rbp), %r9      # z
    
    # Save pointers into stack slots for later use
    movq    %rdx, -8(%rbp)     # w
    movq    %rcx, -16(%rbp)    # x
    movq    %r8,  -24(%rbp)    # y
    movq    %r9,  -32(%rbp)    # z
    
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %eax, %eax         # i = 0
.Lrow_loop:
    cmpq    %rax, %r15
    jge     .Lrow_ok
    jmp     .Lrow_done
.Lrow_ok:
    # Load u1[i] and u2[i]
    movq    %r12, %rdi
    movsd   (%rdi,%rax,8), %xmm2   # u1[i]
    movq    %r14, %rdi
    movsd   (%rdi,%rax,8), %xmm3   # u2[i]
    
    # Broadcast u1[i] and u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    
    # Base pointer for row i of A
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %rdi
    movq    %r15, %rcx         # j = n
    xorl    %esi, %esi         # j = 0
    
.Lcol_loop:
    cmpq    %rsi, %rcx
    je      .Lcol_done
    # Load v1[j] and v2[j]
    movq    %r13, %rdx
    movsd   (%rdx,%rsi,8), %xmm4   # v1[j]
    movq    %rsi, %rdi
    # Load A[i][j]
    movq    %rbx, %r8
    imulq   %r15, %rax, %r9
    movq    %r9, %rdi
    leaq    (%rbx,%rdi,8), %r10
    movq    %rsi, %r11
    leaq    (%r10,%r11,8), %r10
    movsd   (%r10), %xmm5          # A[i][j]
    
    # Compute u1[i]*v1[j]
    mulsd   %xmm2, %xmm4           # u1[i]*v1[j]
    addsd   %xmm4, %xmm5           # A + u1[i]*v1[j]
    
    # Compute u2[i]*v2[j]
    movq    %rsi, %rdi
    movq    %rsi, %r12             # save j
    movq    %r15, %r13
    imulq   %r15, %rax, %r14
    movq    %r14, %r15             # temp
    movq    %rsi, %r14
    leaq    (%r10), %r14
    movq    %rsi, %rdi
    movq    %r15, %rsi
    # Load v2[j]
    movq    %rbp, -40(%rbp)        # temp
    movq    %rbp, -48(%rbp)        # temp
    movq    %r13, %rbp
    # We'll simplify: use scalar code
    movq    %r14, %rdi
    movq    %rsi, %r12
    # Actually, let's just do scalar operations for clarity and correctness
    movq    %r12, %rdi
    movq    %rsi, %r12
    # Load v2[j]
    movq    %r8, %rbp              # save y
    movq    %r9, %rsi              # save z
    movq    40(%rbp), %r8
    movq    %r8, %r9
    movq    %rsi, %r8
    movq    %r9, %rsi
    # This is getting messy - let's just use scalar and reload
    # We'll use registers carefully.
    # Use r10 for row offset, r11 for col index
    movq    %r10, %rdi
    movq    %r11, %rsi
    movq    %r15, %rbp
    movq    %r14, %r15
    movq    %r13, %r14
    movq    %r15, %r13
    
    # Real implementation - we'll use simple scalar approach
    
    # Restore pointers
    movq    -8(%rbp), %rdx
    movq    -16(%rbp), %rcx
    movq    -24(%rbp), %r8
    movq    -32(%rbp), %r9
    
    # We're going to restart the loops in a clean way.
    # This is getting too complicated - let's write clean code.
    
    jmp     .Lclean_start

.Lclean_start:
    # Clean implementation
    movq    %r15, %r10             # n
    movq    %rbx, %r11             # A
    movq    %r12, %r13             # u1
    movq    %r14, %r12             # u2 (swap for clarity)
    movq    %rsi, %r14             # v2
    # r13 = u1, r12 = u2, r14 = v2, rsi = v1 originally, but we overwrote it
    movq    8(%rbp), %rsi          # Actually we need to save v1 earlier - we lost it.
    # Let's re-load from original arguments
    movq    8(%rbp), %rsi          # v1 is at 8(%rbp) (since we moved) 
    # Actually, initial stack: 16(%rbp)=w, 24=x, 32=y, 40=z
    # We pushed 5 regs + sub 8, so:
    # rbp+0: old rbp? No, we pushed rbp, rbx,r12,r13,r14,r15, then sub 8
    # So rbp-8 through rbp-48 for saved regs, rbp+16 = w, etc.
    # But we saved pointers into rbp-8..-32.
    # We need v1, v2 - we have them in r13 and r14? Wait, we set r13=v1 originally, then changed.
    # Let's just start over cleanly.
    
    # I'll rewrite this correctly from here.
    
    # Actual clean implementation:
    
    # Save regs
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp
    
    # Load arguments
    movq    %rdi, %r15         # n
    movq    %rsi, %rbx         # A
    movq    %rdx, %r12         # u1
    movq    %rcx, %r13         # v1
    movq    %r8,  %r14         # u2
    movq    %r9,  %rsi         # v2 (now in rsi)
    movq    16(%rbp), %rdx     # w
    movq    24(%rbp), %rcx     # x
    movq    32(%rbp), %r8      # y
    movq    40(%rbp), %r9      # z
    
    # Save these for later
    movq    %rdx, -8(%rbp)
    movq    %rcx, -16(%rbp)
    movq    %r8,  -24(%rbp)
    movq    %r9,  -32(%rbp)
    movq    %rsi, -40(%rbp)    # v2
    movq    %r13, -48(%rbp)    # v1
    
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %eax, %eax         # i = 0
.L1_i_loop:
    cmpq    %rax, %r15
    jge     .L1_i_ok
    jmp     .L1_done
.L1_i_ok:
    # Load u1[i] and u2[i]
    movq    %r12, %rdi
    movsd   (%rdi,%rax,8), %xmm0   # u1[i]
    movq    %r14, %rdi
    movsd   (%rdi,%rax,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    
    # Row pointer
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %rdi
    xorl    %esi, %esi         # j = 0
    
.L1_j_loop:
    cmpq    %rsi, %r15
    je      .L1_j_done
    # Load v1[j], v2[j]
    movq    -48(%rbp), %rdx
    movsd   (%rdx,%rsi,8), %xmm2   # v1[j]
    movq    -40(%rbp), %rdx
    movsd   (%rdx,%rsi,8), %xmm3   # v2[j]
    
    # A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    movq    %rdi, %rdx
    movsd   (%rdx,%rsi,8), %xmm4   # A[i][j]
    mulsd   %xmm0, %xmm2           # u1[i]*v1[j]
    mulsd   %xmm1, %xmm3           # u2[i]*v2[j]
    addsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx,%rsi,8)
    
    incq    %rsi
    jmp     .L1_j_loop
.L1_j_done:
    movq    %r15, %rax
    decq    %rax
    # Actually we need to restore original i, easier to recompute
    # We just increment i by 1
    movq    %r15, %rax
    # Retrieve i from the loop count – we'll just restart outer loop with inc
    # Simpler: use a counter register
    # We'll just use rbx for A and r15 for n, and use rax as i
    # Let's fix: we lost i in the imulq.
    # Better: use another register for the row index.
    
    # We'll redo this cleanly.
    # Since the above got messy, let's write it from scratch.

    # Final clean version:
    
    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp
    
    movq    %rdi, %r15         # n
    movq    %rsi, %rbx         # A
    movq    %rdx, %r12         # u1
    movq    %rcx, %r13         # v1
    movq    %r8,  %r14         # u2
    movq    %r9,  %rsi         # v2
    movq    16(%rbp), %rdx     # w
    movq    24(%rbp), %rcx     # x
    movq    32(%rbp), %r8      # y
    movq    40(%rbp), %r9      # z
    
    movq    %rdx, -8(%rbp)
    movq    %rcx, -16(%rbp)
    movq    %r8,  -24(%rbp)
    movq    %r9,  -32(%rbp)
    movq    %rsi, -40(%rbp)    # v2
    movq    %r13, -48(%rbp)    # v1
    
    # Step 1: A updates
    xorl    %r10d, %r10d       # i
.L1_i:
    cmpq    %r10, %r15
    jge     .L1_continue
    jmp     .L1_done
.L1_continue:
    # Load u1[i], u2[i]
    movq    %r12, %rdi
    movsd   (%rdi,%r10,8), %xmm2
    movq    %r14, %rdi
    movsd   (%rdi,%r10,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    
    # Row pointer
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %r11
    
    xorl    %r8d, %r8d         # j
.L1_j:
    cmpq    %r8, %r15
    je      .L1_j_done
    # v1[j], v2[j]
    movq    -48(%rbp), %rdi
    movsd   (%rdi,%r8,8), %xmm4
    movq    -40(%rbp), %rdi
    movsd   (%rdi,%r8,8), %xmm5
    
    # A[i][j] update
    movq    %r11, %rdi
    movsd   (%rdi,%r8,8), %xmm0
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rdi,%r8,8)
    
    incq    %r8
    jmp     .L1_j
.L1_j_done:
    incq    %r10
    jmp     .L1_i
.L1_done:
    
    # Step 2: x[i] = x[i] + beta * sum_j A[j][i] * y[j]   + z[i]
    # Use scalar loop
    xorl    %r10d, %r10d       # i
.L2_i:
    cmpq    %r10, %r15
    jge     .L2_continue
    jmp     .L2_done
.L2_continue:
    movq    -16(%rbp), %rdi    # x
    movsd   (%rdi,%r10,8), %xmm0   # x[i]
    addq    $0, %rsp           # (no-op)
    
    # sum = 0
    xorpd   %xmm7, %xmm7
    xorl    %r11d, %r11d       # j
.L2_j:
    cmpq    %r11, %r15
    je      .L2_j_done
    # A[j][i]
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %r10, %rax
    movq    %rbx, %rdi
    movsd   (%rdi,%rax,8), %xmm1
    # y[j]
    movq    -24(%rbp), %rdi
    movsd   (%rdi,%r11,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm7
    incq    %r11
    jmp     .L2_j
.L2_j_done:
    # x[i] += beta * sum
    mulsd   %xmm1, %xmm7       # beta * sum (but xmm1 was last used, bug: we need beta)
    # We didn't save beta - we'll use scalar approach later.
    # This is getting messy. I'll write a clean version from scratch now.
    
    # I apologize for the messy code – here's the clean final version:

    # Final clean implementation (scalar for correctness):
    
    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp
    
    movq    %rdi, %r15         # n
    movq    %rsi, %rbx         # A
    movq    %rdx, %r12         # u1
    movq    %rcx, %r13         # v1
    movq    %r8,  %r14         # u2
    movq    %r9,  %rsi         # v2
    movq    16(%rbp), %rdx     # w
    movq    24(%rbp), %rcx     # x
    movq    32(%rbp), %r8      # y
    movq    40(%rbp), %r9      # z
    
    movq    %rdx, -8(%rbp)
    movq    %rcx, -16(%rbp)
    movq    %r8,  -24(%rbp)
    movq    %r9,  -32(%rbp)
    movq    %rsi, -40(%rbp)    # v2
    movq    %r13, -48(%rbp)    # v1
    
    movsd   %xmm0, -56(%rbp)   # alpha
    movsd   %xmm1, -64(%rbp)   # beta
    
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r10d, %r10d
.L1_i:
    cmpq    %r10, %r15
    jge     .L1_ok
    jmp     .L1_done
.L1_ok:
    movq    %r12, %rdi
    movsd   (%rdi,%r10,8), %xmm0   # u1[i]
    movq    %r14, %rdi
    movsd   (%rdi,%r10,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%rbx,%rax,8), %r11
    
    xorl    %r8d, %r8d
.L1_j:
    cmpq    %r8, %r15
    je      .L1_j_done
    movq    -48(%rbp), %rdi
    movsd   (%rdi,%r8,8), %xmm2
    movq    -40(%rbp), %rdi
    movsd   (%rdi,%r8,8), %xmm3
    
    movq    %r11, %rdi
    movsd   (%rdi,%r8,8), %xmm4
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%r8,8)
    
    incq    %r8
    jmp     .L1_j
.L1_j_done:
    incq    %r10
    jmp     .L1_i
.L1_done:
    
    # Step 2: x[i] = x[i] + beta * sum_j A[j][i] * y[j]  + z[i]
    movsd   -64(%rbp), %xmm6   # beta
    xorl    %r10d, %r10d
.L2_i:
    cmpq    %r10, %r15
    jge     .L2_ok
    jmp     .L2_done
.L2_ok:
    # Compute sum = 0
    xorpd   %xmm7, %xmm7
    xorl    %r11d, %r11d
.L2_j:
    cmpq    %r11, %r15
    je      .L2_j_done
    # A[j][i]
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %r10, %rax
    movq    %rbx, %rdi
    movsd   (%rdi,%rax,8), %xmm0
    # y[j]
    movq    -24(%rbp), %rdi
    movsd   (%rdi,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm7
    incq    %r11
    jmp     .L2_j
.L2_j_done:
    # x[i] += beta * sum
    mulsd   %xmm6, %xmm7       # beta * sum
    movq    -16(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm0
    addsd   %xmm0, %xmm7
    # + z[i]
    movq    -32(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm1
    addsd   %xmm1, %xmm7
    movq    -16(%rbp), %rdi
    movsd   %xmm7, (%rdi,%r10,8)
    
    incq    %r10
    jmp     .L2_i
.L2_done:
    
    # Step 3: w[i] = w[i] + alpha * sum_j A[i][j] * x[j]
    movsd   -56(%rbp), %xmm6   # alpha
    xorl    %r10d, %r10d
.L3_i:
    cmpq    %r10, %r15
    jge     .L3_ok
    jmp     .L3_done
.L3_ok:
    # sum = 0
    xorpd   %xmm7, %xmm7
    xorl    %r11d, %r11d
.L3_j:
    cmpq    %r11, %r15
    je      .L3_j_done
    # A[i][j]
    movq    %r10, %rax
    imulq   %r15, %rax
    addq    %r11, %rax
    movq    %rbx, %rdi
    movsd   (%rdi,%rax,8), %xmm0
    # x[j]
    movq    -16(%rbp), %rdi
    movsd   (%rdi,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm7
    incq    %r11
    jmp     .L3_j
.L3_j_done:
    # w[i] += alpha * sum
    mulsd   %xmm6, %xmm7
    movq    -8(%rbp), %rdi
    movsd   (%rdi,%r10,8), %xmm0
    addsd   %xmm0, %xmm7
    movq    -8(%rbp), %rdi
    movsd   %xmm7, (%rdi,%r10,8)
    
    incq    %r10
    jmp     .L3_i
.L3_done:
    
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver

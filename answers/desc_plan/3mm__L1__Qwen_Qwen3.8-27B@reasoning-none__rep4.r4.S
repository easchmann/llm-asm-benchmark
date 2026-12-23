	.text
	.globl mm3
	.type mm3, @function

mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save all inputs to stack for reliable access
    subq    $40, %rsp
    movq    %rdi, 0(%rsp)       # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    # Pointers from original stack (rsp+40+8, etc.)
    movq    48(%rsp+40), 40(%rsp)   # A  -- offset is rsp+40 (current after sub) + 8 = original+48
    # This is wrong. Let me compute: after 5 pushes and subq $40:
    # original_rsp = rsp + 40 + 40 = rsp + 80
    # A at original_rsp+8 = rsp+88
    movq    88(%rsp), 40(%rsp)  # A
    movq    96(%rsp), 48(%rsp)  # B -- but rsp+48 is within our subq $40 frame!
    
    # The subq $40 overlaps with where I'm trying to store. Let me use subq $48.
    addq    $40, %rsp
    subq    $48, %rsp
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)
    # original_rsp = rsp + 48 + 40 = rsp + 88
    movq    96(%rsp), 48(%rsp)  # A  -- rsp+96 = original+8
    movq    104(%rsp), 56(%rsp) # B  -- this is out of bounds for subq $48!
    
    # I need subq $56 at least. Let me use subq $64.
    addq    $48, %rsp
    subq    $64, %rsp
    movq    %rdi, 0(%rsp)       # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    movq    %r9,  40(%rsp)      # E
    # original_rsp = rsp + 64 + 40 = rsp + 104
    movq    112(%rsp), 48(%rsp) # A
    movq    120(%rsp), 56(%rsp) # B
    movq    128(%rsp), 64(%rsp) # F -- rsp+64 is the boundary. 128 = 104+24, OK
    movq    136(%rsp), 72(%rsp) # C -- out of bounds!
    
    # I need more space. subq $72.
    addq    $64, %rsp
    subq    $72, %rsp
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)
    # original_rsp = rsp + 72 + 40 = rsp + 112
    movq    120(%rsp), 48(%rsp) # A
    movq    128(%rsp), 56(%rsp) # B
    movq    136(%rsp), 64(%rsp) # F
    movq    144(%rsp), 72(%rsp) # C
    movq    152(%rsp), 80(%rsp) # D
    movq    160(%rsp), 88(%rsp) # G
    
    # Now everything is on the stack. Load into registers as needed.
    
    # Phase 1: E = A*B
    movq    0(%rsp), %rbx       # ni
    movq    8(%rsp), %rax       # nj
    movq    16(%rsp), %rsi      # nk
    movq    48(%rsp), %r10      # A
    movq    56(%rsp), %r11      # B
    movq    40(%rsp), %r9       # E
    
    xorl    %ecx, %ecx
.Lp1_i:
    cmpq    %rbx, %rcx
    jge     .Lp1_done
    # A_row = r10 + rcx*rsi*8
    movq    %rcx, %rax
    imulq   %rsi, %rax
    salq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %r12
    # E_row = r9 + rcx*nj*8
    movq    %rcx, %rax
    imulq   8(%rsp), %rax       # nj
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %r13
    
    xorl    %esi, %esi
.Lp1_j:
    cmpq    8(%rsp), %rsi       # nj
    jge     .Lp1_next_i
    # B_col_base = r11 + rsi*8
    movq    %rsi, %r8
    salq    $3, %r8
    addq    %r11, %r8
    # stride = nj*8
    movq    8(%rsp), %r9
    salq    $3, %r9
    # E[i][j] = r13 + rsi*8
    movq    %rsi, %rax
    salq    $3, %rax
    addq    %r13, %rax
    
    xorl    %edx, %edx
.Lp1_k:
    cmpq    16(%rsp), %rdx      # nk
    jge     .Lp1_k_done
    # A[i][k] = r12 + rdx*8
    # B[k][j] = r8 + rdx*(nj*8)
    movq    %rdx, %rax
    salq    $3, %rax
    addq    %r12, %rax
    movsd   (%rax), %xmm0
    movq    %rdx, %rax
    salq    $3, %rax
    addq    %r8, %rax
    mulsd   (%rax), %xmm0
    addsd   (%r13), %xmm0       # WRONG: should accumulate to a temp, not store
    
    # I need an accumulator. Use xmm0 as accumulator.
    
.Lp1_k_done:
    addl    $1, %esi
    jmp     .Lp1_j
.Lp1_next_i:
    addl    $1, %rcx
    jmp     .Lp1_i
.Lp1_done:
    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

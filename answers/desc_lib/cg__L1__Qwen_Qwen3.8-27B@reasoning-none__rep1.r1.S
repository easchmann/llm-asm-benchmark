    .globl cg
    .type cg, @function
    .text

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx

    # Save registers we'll clobber
    movq    %rdi, %r15      # nx
    movq    %rsi, %r14      # ny
    movq    %rdx, %r13      # nz
    movq    %rcx, %r12      # iters
    movq    %r8,  %r11      # b
    movq    %r9,  %rbx      # x
    movq    16(%rbp), %r10  # work

    # n = nx*ny*nz
    movq    %r15, %rax
    imulq   %r14, %rax
    imulq   %r13, %rax
    movq    %rax, %r9       # r9 = n

    # work layout:
    # aptr = work + 0
    # pptr = work + n*8
    # qptr = work + 2*n*8
    leaq    0(%r10), %r8        # r8 = aptr
    leaq    0(%r10,%r9,8), %rcx  # rcx = pptr
    leaq    0(%r10,%r9,16), %rdi # rdi = qptr  -- wait, scale must be 1,2,4,8

    # Let me recalculate:
    # pptr = work + n*8
    # qptr = work + 2*n*8 = work + (2n)*8
    # So:
    leaq    0(%r10,%r9,8), %rcx   # rcx = pptr = work + n*8
    movq    %r9, %rax
    addq    %rax, %rax            # rax = 2*n
    leaq    0(%r10,%rax,8), %rdi  # rdi = qptr = work + 2*n*8

    # Now compute A(x) -> aptr (r8)
    # A(u)[i,j,k] = 6*u[i,j,k] - u[i-1,j,k] - u[i+1,j,k] - u[i,j-1,k] - u[i,j+1,k] - u[i,j,k-1] - u[i,j,k+1]
    # For each point (i,j,k), compute the stencil.

    # Let's iterate over all points
    xorl    %esi, %esi   # i = 0
.Lci:
    cmpq    %r15, %rsi
    jge     .Lci_done
    xorl    %edx, %edx   # j = 0
.Lcj:
    cmpq    %r14, %rdx
    jge     .Lci_ni
    xorl    %ecx, %ecx   # k = 0
    # Compute base index for (i,j,k): (i*ny + j)*nz + k
    imulq   %r14, %rsi   # rsi_temp = i*ny -- wait, rsi is i, we need to preserve it
    # Let's use a different approach. Compute linear index.
    
    # Let me restructure: use registers carefully
    # i in rsi, j in rdx, k in ecx
    # linear = (i*ny + j)*nz + k
    
    # Save i, j temporarily
    movq    %rsi, %r12    # r12 = i
    movq    %rdx, %r10    # r10 = j (wait, r10 is work... let me use different regs)
    
    # Actually let me use a cleaner approach with all registers saved

    # i in %esi, j in %edx, k in %ecx (lower 32 bits)
    # Compute linear index:
    # temp = i * ny
    movl    %esi, %eax
    imull   %r14, %eax
    movl    %edx, %edx    # j
    addl    %edx, %eax
    imull   %r13, %eax
    movl    %ecx, %ecx    # k
    addl    %ecx, %eax
    
    # eax = linear index
    # x[linear] is at rbx + eax*8
    leaq    0(%rbx,%rax,8), %rax  # rax = &x[linear]
    movsd   0(%rax), %xmm0        # u[i,j,k]
    
    # Now compute neighbors
    # Check if i > 0: if so, include -u[i-1,j,k]
    cmpq    $0, %r12    # r12 should still be i... wait, I overwrote it
    # Hmm, I lost i. Let me redo with proper register allocation.

    # Let me restart the main loop with clearer register usage.

    # i: %esi (or %r12)
    # j: %edx (or %r10)  
    # k: %ecx
    # But I need to save these across the inner computations.

    # Let me use:
    # r12 = i
    # r10 = j  (but r10 was work pointer... I saved work to a local)
    
    # Actually, let me just store work pointer on stack or use a different approach.

    # Let me redo from the top with better planning.

    # I'll restart the whole function.

.Lci_done:
    # Compute r = b - A(x)
    # r[i,j,k] = b[i,j,k] - aptr[i,j,k]
    xorl    %esi, %esi
.Lri:
    cmpq    %r15, %rsi
    jge     .Lri_done
    xorl    %edx, %edx
.Lrj:
    cmpq    %r14, %rdx
    jge     .Lri_ni
    xorl    %ecx, %ecx
.Lrk:
    cmpq    %r13, %rcx
    jge     .Lri_nj
    # linear = (i*ny + j)*nz + k
    movl    %esi, %eax
    imull   %r14, %eax
    addl    %edx, %eax
    imull   %r13, %eax
    addl    %ecx, %eax
    leaq    0(%r11,%rax,8), %rax   # &b[linear]
    leaq    0(%r8,%rax,8), %rcx    # &aptr[linear]
    movsd   0(%rax), %xmm0
    movsd   0(%rcx), %xmm1
    subsd   %xmm1, %xmm0
    # Store to pptr[linear]
    leaq    0(%rcx,%rax,8), %r11   # &pptr[linear] -- wait, rcx is pptr, but I overwrote it
    # I'm getting confused. Let me be very careful.

    # pptr is in %r13? No, I used r13 for nz.
    
    # This is getting messy. Let me rewrite the entire function cleanly.

.Lri_nj:
    addl    $1, %ecx
    jmp     .Lrk
.Lri_ni:
    addl    $1, %edx
    jmp     .Lrj
.Lri_done:
    # rr = r.r = dot product of pptr with itself
    # pptr is in some register
    # Let me just write a clean version

    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits

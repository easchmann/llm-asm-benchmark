    .text
    .globl gesummv
    .type gesummv, @function
    .p2align 4

gesummv:
    # Arguments (System V, x86-64):
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = A
    #   rcx = B
    #   r8  = tmp
    #   r9  = x
    #   [rsp] = y (return address, but we need to save it)
    
    # Wait, in the System V calling convention, the 7th and 8th arguments
    # are on the stack. Let me re-check:
    # 1. rdi = n
    # 2. xmm0 = alpha
    # 3. xmm1 = beta
    # 4. rdx = A
    # 5. rcx = B
    # 6. r8  = tmp
    # 7. r9  = x
    # 8. [rsp] = y (after the return address)
    
    # So the call stack looks like:
    #   [rsp] = return address
    #   [rsp+8] = y
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    
    # Save callee-saved XMM registers
    movaps  %xmm6, -64(%rsp)
    movaps  %xmm7, -72(%rsp)
    
    # Load arguments
    # After 8 pushes, rsp moved down by 64 bytes
    # y was at [rsp_orig + 8] (since [rsp_orig] = return address)
    # Now rsp = rsp_orig - 64
    # So y is at [rsp + 64 + 8] = [rsp + 72]
    
    movq    72(%rsp), %r10   # y
    movq    %r9,  %r11       # x
    movq    %r8,  %r15       # tmp
    movq    %rcx, %r14       # B
    movq    %rdx, %r13       # A
    movq    %rdi, %r12       # n
    
    # Save alpha and beta
    movapd  %xmm0, -80(%rsp)  # alpha
    movapd  %xmm1, -88(%rsp)  # beta
    
    # Loop over rows i = 0 to n-1
    xorl    %eax, %eax        # i = 0

.Louter:
    # Compute dot product of A row i with x
    xorpd   %xmm2, %xmm2      # sum_ax
    
    # Get base address for A row i: &A[i*n]
    # We need to compute i * n. Use a temporary register.
    movq    %r12, %rdx
    imulq   %rax, %rdx        # d = i * n
    leaq    (%r13,%rdx,8), %rbx   # rbx = &A[i*n]
    
    xorl    %ecx, %ecx        # j = 0
    movq    %r12, %r9         # n for comparison
    
.Lax_j:
    # Load A[i*n + j]
    leaq    (%rbx,%rcx,8), %rdx
    movsd   (%rdx), %xmm3
    
    # Load x[j]
    leaq    (%r11,%rcx,8), %rdx
    movsd   (%rdx), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .Lax_j
    
    # tmp[i] = alpha * sum_ax
    leaq    (%r15,%rax,8), %rdx
    mulsd   -80(%rsp), %xmm2  # alpha * sum_ax
    movsd   %xmm2, (%rdx)
    
    # Compute dot product of B row i with x
    xorpd   %xmm3, %xmm3      # sum_bx
    
    # Get base address for B row i: &B[i*n]
    movq    %r12, %rdx
    imulq   %rax, %rdx        # d = i * n
    leaq    (%r14,%rdx,8), %rbx   # rbx = &B[i*n]
    
    xorl    %ecx, %ecx        # j = 0
    movq    %r12, %r9         # n for comparison
    
.Lbx_j:
    # Load B[i*n + j]
    leaq    (%rbx,%rcx,8), %rdx
    movsd   (%rdx), %xmm4
    
    # Load x[j]
    leaq    (%r11,%rcx,8), %rdx
    movsd   (%rdx), %xmm5
    
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    
    incq    %rcx
    cmpq    %r9, %rcx
    jl      .Lbx_j
    
    # y[i] = tmp[i] + beta * sum_bx
    leaq    (%r15,%rax,8), %rdx
    movsd   (%rdx), %xmm2     # load tmp[i]
    mulsd   -88(%rsp), %xmm3  # beta * sum_bx
    addsd   %xmm3, %xmm2
    
    # store to y[i]
    leaq    (%r10,%rax,8), %rdx
    movsd   %xmm2, (%rdx)
    
    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter

.Ldone:
    # Restore callee-saved SSE registers
    movaps  -64(%rsp), %xmm6
    movaps  -72(%rsp), %xmm7
    
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv

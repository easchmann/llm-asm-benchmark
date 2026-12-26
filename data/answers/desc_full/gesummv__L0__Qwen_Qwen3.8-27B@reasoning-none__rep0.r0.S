    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    # System V calling convention:
    # %rdi = n
    # %rax = alpha
    # %rdx = beta
    # %rcx = A
    # %r8 = B
    # %r9 = tmp
    # %st(0) = x
    # %st(1) = y
    
    # Save callee-saved registers we'll use
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp
    
    # Load arguments from stack (st(0) = x pointer, st(1) = y pointer)
    # First, move alpha and beta from XMM to memory or keep in registers
    # Let's store them in memory for easier access
    
    # Get x and y pointers from stack
    mov     16(%rsp), %r14   # x pointer (st(0))
    mov     24(%rsp), %r15   # y pointer (st(1))
    
    # n is in %rdi, A in %rcx, B in %r8, tmp in %r9
    # alpha was in %rax (xmm0), beta in %rdx (xmm1)
    # Actually, System V passes floating point in XMM registers
    # Let me re-check: for SSE2, the first 8 integer args go in registers,
    # floating point args go in XMM registers.
    
    # Actually the System V ABI for x86-64:
    # Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9
    # Floating point args: XMM0-XMM7
    
    # So:
    # %rdi = n (integer)
    # %rsi = A (pointer)
    # %rdx = B (pointer)
    # %rcx = tmp (pointer)
    # %r8 = x (pointer)
    # %r9 = y (pointer)
    # %xmm0 = alpha
    # %xmm1 = beta
    
    # Let me redo the argument assignments:
    # Actually, I need to be more careful. The function signature is:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    
    # That's 8 arguments. In System V:
    # n -> %rdi
    # alpha -> %xmm0
    # beta -> %xmm1
    # A -> %rsi
    # B -> %rdx
    # tmp -> %rcx
    # x -> %r8
    # y -> %r9
    
    # Let me start over with correct assumptions.

    # Save the argument registers
    mov     %rdi, %r12       # n
    mov     %rsi, %r13       # A
    mov     %rdx, %r14       # B
    mov     %rcx, %r15       # tmp
    mov     %r8, %rbx        # x
    mov     %r9, %r14        # Wait, r14 is already B... let me use different regs

    # Let me use:
    # %r12 = n
    # %r13 = A
    # %r14 = B  
    # %r15 = tmp
    # %rbx = x
    # Need a reg for y, use %r11 or save somewhere

    # Actually let me just spill alpha and beta to the stack and use registers for pointers
    # But first let me get the correct argument mapping right.

    # Redoing completely with proper argument handling:
    # At function entry:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8 = x
    # %r9 = y

    # Save alpha and beta to local memory
    movsd   %xmm0, 40(%rsp)   # alpha
    movsd   %xmm1, 48(%rsp)   # beta

    # Now save pointer args
    mov     %rdi, %r12        # n
    mov     %rsi, %r13        # A
    mov     %rdx, %r14        # B
    mov     %rcx, %r15        # tmp
    mov     %r8, %rbx         # x
    mov     %r9, %r11         # y

    # Main loop: for i = 0 to n-1
    mov     $0, %r10          # i = 0
    mov     $0.0, %xmm5       # Actually, we'll compute with FMA-like approach

loop_i:
    cmp     %r12, %r10
    jge     .Lend

    # For this i, we need to compute tmp[i] = sum over j of A[i*n+j] * x[j]
    # and y[i] = sum over j of B[i*n+j] * x[j]
    
    # Pointers for row i of A and B
    # Row i of A starts at A + i*n
    # We'll use:
    # %r13 + %r10 * n for A row start
    # %r14 + %r10 * n for B row start
    
    # Let's compute base pointers
    # A_row = A + i * n
    # B_row = B + i * n
    
    # We'll iterate j from 0 to n-1
    mov     $0, %r10          # Wait, r10 was i. Let me use different registers.

    # Let me restructure. I'll use:
    # %r12 = n
    # %r13 = A base
    # %r14 = B base
    # %r15 = tmp base
    # %rbx = x base
    # %r11 = y base
    # %r10 = outer loop i
    # %r8  = inner loop j (repurposing r8 after saving x to rbx)
    # %rax = A_row pointer
    # %rcx = B_row pointer

    # Restart the outer loop properly:
    mov     $0, %r10          # i = 0

outer_loop:
    cmp     %r12, %r10
    jge     .Lend

    # Compute A_row = A + i*n and B_row = B + i*n
    # Use 64-bit multiply
    mov     %r12, %rax
    imul    %r10, %rax        # rax = i * n
    lea     (%r13, %rax, 8), %rax   # A_row = A + i*n*8 bytes = A + i*n doubles
    lea     (%r14, %r10, 8), %rcx   # Wait, need to multiply by 8 too
    # Actually: lea (%r13, %rax, 8), %rax works if rax = i*n, then rax*8 = i*n*8
    # But for B: 
    mov     %r12, %rdx
    imul    %r10, %rdx        # rdx = i*n
    lea     (%r14, %rdx, 8), %rcx   # B_row

    # Initialize accumulators
    xorpd   %xmm0, %xmm0      # tmp_acc = 0.0
    xorpd   %xmm1, %xmm1      # y_acc = 0.0

    # Inner loop over j
    mov     $0, %r8           # j = 0

inner_loop:
    cmp     %r12, %r8
    jge     .Linner_end

    # Load A[i*n+j] and x[j]
    # A_row + j*8
    movsd   (%rax, %r8, 8), %xmm2   # A[i*n+j]
    movsd   (%rbx, %r8, 8), %xmm3   # x[j]
    mulsd   %xmm3, %xmm2            # A[i*n+j] * x[j]
    addsd   %xmm2, %xmm0            # tmp_acc += A[i*n+j] * x[j]

    # Load B[i*n+j] and x[j]
    movsd   (%rcx, %r8, 8), %xmm2   # B[i*n+j]
    movsd   (%rbx, %r8, 8), %xmm3   # x[j]
    mulsd   %xmm3, %xmm2            # B[i*n+j] * x[j]
    addsd   %xmm2, %xmm1            # y_acc += B[i*n+j] * x[j]

    inc     %r8
    jmp     inner_loop

.Linner_end:
    # tmp[i] = alpha * tmp_acc + beta * y_acc
    # y[i] = beta * y_acc + alpha * tmp_acc  (wait, let me re-read)
    # y[i] = alpha * tmp[i] + beta * y[i] where tmp[i] = tmp_acc and y[i] was y_acc
    # So: y[i] = alpha * tmp_acc + beta * y_acc
    
    # Load alpha and beta
    movsd   40(%rsp), %xmm2     # alpha
    movsd   48(%rsp), %xmm3     # beta

    # Compute alpha * tmp_acc
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        # alpha * tmp_acc

    # Compute beta * y_acc
    mulsd   %xmm3, %xmm1        # beta * y_acc (xmm1 was y_acc)

    # y[i] = alpha * tmp_acc + beta * y_acc
    addsd   %xmm4, %xmm1        # xmm1 = alpha*tmp_acc + beta*y_acc

    # Store to y[i]
    # y + i * 8
    lea     (%r11, %r10, 8), %rax
    movsd   %xmm1, (%rax)

    # tmp[i] = tmp_acc (we store it, though it's not checked)
    lea     (%r15, %r10, 8), %rax
    movsd   %xmm0, (%rax)

    # Next i
    inc     %r10
    jmp     outer_loop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbx
    pop     %r12
    pop     %rbp
    ret

    .size gesummv, .-gesummv

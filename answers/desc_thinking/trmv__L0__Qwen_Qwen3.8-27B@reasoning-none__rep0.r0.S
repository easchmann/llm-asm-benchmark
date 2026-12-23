    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9

    # arguments:
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    movq    %rdi, %r10      # r10 = n
    movq    %rsi, %r11      # r11 = L
    movq    %rdx, %r12      # r12 = x
    movq    %rcx, %r13      # r13 = y

    # If n == 0, nothing to do (but problem says n >= 1)
    # We'll handle n >= 1.

    # Initialize y[0..n-1] = 0.0 and compute.
    # We'll loop over i from 0 to n-1.
    
    # For each i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    
    # Use scalar loop with SSE2 for the inner dot product.
    # Actually, let's just do a straightforward scalar-ish loop.
    
    # Let me write it cleanly with SSE2 dot product for each row.

    # Loop variable: i
    # %r14 = i

    xorl    %r14d, %r14d    # i = 0

.trmv_outer:
    # if i >= n, break
    cmpq    %r14, %r10
    jge     .trmv_done

    # Compute y[i]
    # L row i starts at L + i*n
    movq    %r14, %rax
    imulq   %r10, %rax      # rax = i * n
    leaq    (%r11, %rax, 1), %rax   # rax = &L[i*n]  (pointer to row i of L)

    # x pointer
    movq    %r12, %rdx      # rdx = x (we'll use a copy since %rdx is clobbered)

    # y[i] address
    leaq    (%r13, %r14, 8), %rdi   # rdi = &y[i]

    # Now compute dot product of row i of L (length i+1) with x (first i+1 elements)
    # sum = 0
    movsd   $0.0, %xmm0     # xmm0 = 0.0 (accumulator)

    movq    %r14, %rcx      # rcx = i (length of inner loop = i+1)
    leaq    1(%rcx), %rcx   # rcx = i + 1 (number of terms)

    # Inner loop: j = 0 to i
    # L row: rax points to L[i*n + 0], increment by 8 each time
    # x: rdx points to x[0], increment by 8 each time

    xorl    %r9d, %r9d      # j = 0

.trmv_inner:
    # if j >= i+1, break
    cmpq    %r9, %rcx
    jge     .trmv_inner_done

    # load L[i*n + j]
    movsd   (%rax, %r9, 8), %xmm1
    # load x[j]
    movsd   (%rdx, %r9, 8), %xmm2
    # xmm0 += xmm1 * xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .trmv_inner

.trmv_inner_done:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rdi)

    incq    %r14            # i++
    jmp     .trmv_outer

.trmv_done:
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv

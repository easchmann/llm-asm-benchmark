    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Arguments (System V x86-64):
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = C
    # %rcx = A

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    # Allocate space to save alpha and beta on stack
    subq $16, %rsp

    movsd %xmm0, (%rsp)      # save alpha
    movsd %xmm1, 8(%rsp)     # save beta

    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C
    movq %rcx, %r15          # A

    # Check if n == 0 (though problem says n >= 1, good practice)
    testq %r12, %r12
    je .syrk_done

    # Outer loop: i from 0 to n-1
    xorq %rbx, %rbx          # i = 0

.syrk_outer:
    # For this row i, we need to update C[i][j] for j = 0 to i.
    # C[i][j] = beta * C[i][j] + alpha * dot(A[i], A[j])
    
    # Precompute pointers for A[i]
    # A[i] is at A + i * m * 8
    movq %rbx, %rax
    imulq %r13, %rax         # rax = i * m
    shlq $3, %rax            # rax = i * m * 8
    leaq (%r15, %rax), %rax  # rax = &A[i][0]

    # Inner loop: j from 0 to i
    xorq %r10, %r10          # j = 0

.syrk_inner:
    # Calculate address of C[i][j]
    # C[i][j] is at C + (i * n + j) * 8
    movq %rbx, %r11
    imulq %r12, %r11         # r11 = i * n
    addq %r10, %r11          # r11 = i * n + j
    shlq $3, %r11            # r11 = (i * n + j) * 8
    leaq (%r14, %r11), %r11  # r11 = &C[i][j]

    # Calculate pointer to A[j]
    # A[j] is at A + j * m * 8
    movq %r10, %r8
    imulq %r13, %r8          # r8 = j * m
    shlq $3, %r8             # r8 = j * m * 8
    leaq (%r15, %r8), %r8    # r8 = &A[j][0]

    # Compute dot product of A[i] and A[j]
    # sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Use SSE2 to process 2 doubles at a time.
    movq %r13, %r9           # counter k, starting at m
    xorpd %xmm0, %xmm0       # accumulator

    movq %r9, %rdx
    shrq $1, %rdx            # number of pairs

    # Pointers for the dot product loop
    # %rax = pointer to A[i][k]
    # %r8 = pointer to A[j][k]

.syrk_dot_loop:
    testq %rdx, %rdx
    je .syrk_dot_done_pairs
    movapd (%rax), %xmm2
    mulpd (%r8), %xmm2
    addpd %xmm2, %xmm0
    addq $16, %rax
    addq $16, %r8
    decq %rdx
    jmp .syrk_dot_loop

.syrk_dot_done_pairs:
    # Check if m is odd
    testq $1, %r9
    je .syrk_dot_horizontal
    # If odd, do one more element
    movsd (%rax), %xmm2
    mulsd (%r8), %xmm2
    addsd %xmm2, %xmm0       # add to low double of xmm0

.syrk_dot_horizontal:
    # Horizontal sum of xmm0
    # xmm0 = [sum_lo, sum_hi]
    movapd %xmm0, %xmm1
    shufpd $1, %xmm0, %xmm1  # xmm1 = [sum_hi, sum_lo]
    addpd %xmm0, %xmm1       # xmm1 = [sum_lo+sum_hi, sum_lo+sum_hi]
    # We only need one double, let's extract it
    # Use movhlps to move the high 64 bits to xmm1, then add
    # Actually, xmm1[0] already contains the sum
    # We can just use the low 64 bits
    movapd %xmm1, %xmm0      # xmm0 now contains the sum in low 64 bits

    # Now compute: beta * C[i][j] + alpha * dot
    # Load beta and alpha from stack
    movsd 8(%rsp), %xmm1     # beta
    movsd (%rsp), %xmm2      # alpha
    
    # Load C[i][j]
    movsd (%r11), %xmm3      # C[i][j]
    mulsd %xmm1, %xmm3       # beta * C[i][j]
    
    mulsd %xmm2, %xmm0       # alpha * dot
    
    addsd %xmm0, %xmm3       # beta * C[i][j] + alpha * dot
    
    movsd %xmm3, (%r11)      # Store back to C[i][j]

    # Next j
    incq %r10
    cmpq %rbx, %r10
    jle .syrk_inner

    # Next i
    incq %rbx
    cmpq %r12, %rbx
    jl .syrk_outer

.syrk_done:
    addq $16, %rsp
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size syrk, .-syrk

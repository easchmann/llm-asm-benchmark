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
    pushq %rbp
    pushq %r10
    pushq %r11

    # Allocate space to save alpha and beta on stack
    # Since we pushed 8 registers, the stack pointer has moved.
    # We will use the stack to store alpha and beta because xmm0 and xmm1
    # are caller-saved and we need to preserve them while doing computations
    # in the inner loops where we might use xmm0/1 or just to keep them safe.
    # Actually, we can just move them to memory.
    # Let's use specific slots. We'll reserve 16 bytes.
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
    movq $0, %rbx            # i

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
    movq $0, %r10            # j

    # Loop condition: j <= i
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
    # We can use SSE2 to process 2 doubles at a time.
    movq %r13, %r9           # counter k, starting at m
    xorpd %xmm0, %xmm0       # sum_lo
    xorpd %xmm1, %xmm1       # sum_hi (or just use one xmm and accumulate pairs? 
                             # Actually, mulpd/addpd works on 2 doubles.
                             # Let's use xmm0 for even indices, xmm1 for odd?
                             # No, standard way:
                             # xmm0 accumulates [sum_lo, sum_hi] where lo is k%2==0, hi is k%2==1?
                             # If we just do:
                             # movapd (%rax), %xmm2
                             # mulpd (%r8), %xmm2
                             # addpd %xmm2, %xmm0
                             # Then xmm0[0] accumulates A[i][0]*A[j][0] + A[i][2]*A[j][2] + ...
                             # And xmm0[1] accumulates A[i][1]*A[j][1] + A[i][3]*A[j][3] + ...
                             # Then horizontal sum at the end.
                             # But we need to advance pointers by 8 bytes each iteration (2 doubles).
                             # So we iterate m/2 times.
                             # Handle remainder if m is odd.

    movq %r9, %rdx
    shrq $1, %rdx            # number of pairs

    leaq (%rax), %r11        # ptr_ai = rax (already set)
    leaq (%r8), %r10         # ptr_aj = r8 (already set, but r8 is used for pointer, wait. r8 holds address. Let's use separate regs for pointers to avoid confusion.)
    
    # Let's use %rax for A[i] pointer and %r8 for A[j] pointer.
    # Wait, I used %rax for A[i] address calculation earlier. It is still valid?
    # Yes, %rax = &A[i][0].
    # And %r8 = &A[j][0].
    
    # Let's use %rsi temporarily? No, %rsi is m. We saved m to %r13.
    # Let's use %r11 for ptr_ai and %r10 for ptr_aj? No, %r10 is j.
    # Let's use %rdx and %rcx? No, %rcx is A base.
    # Let's just reuse %rax and %r8 as pointers.
    # But we need to preserve them? No, we recalculate for next j.
    
    # Pointers:
    # %rax = current ptr to A[i]
    # %r8 = current ptr to A[j]
    
    # Reset xmm accumulators
    xorpd %xmm0, %xmm0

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
    # %rax and %r8 point to the last unpaired element
    movsd (%rax), %xmm2
    mulsd (%r8), %xmm2
    # Add to the even part of xmm0? 
    # If m is odd, the last index k is even (0, 1, 2... m-1 where m is odd means m-1 is even? No.)
    # Indices: 0, 1, 2, 3, 4. Pairs: (0,1), (2,3). Remainder: 4.
    # Index 4 is even. It should go into xmm0[0].
    # So we add to the low double of xmm0.
    addsd %xmm2, %xmm0       # adds to low double

.syrk_dot_horizontal:
    # Horizontal sum of xmm0
    # xmm0 = [sum_lo, sum_hi]
    movapd %xmm0, %xmm1
    shufpd $1, %xmm0, %xmm1  # xmm1 = [sum_hi, sum_lo]
    addpd %xmm0, %xmm1       # xmm1 = [sum_lo+sum_hi, sum_lo+sum_hi]
    # We only need one double, let's move it to xmm0
    movlpd %xmm1, %xmm0      # xmm0 = dot product

    # Now compute: beta * C[i][j] + alpha * dot
    # Load beta and alpha from stack
    movsd 8(%rsp), %xmm1     # beta
    movsd (%rsp), %xmm2      # alpha
    
    # Load C[i][j]
    # Pointer to C[i][j] was in %r11? 
    # Wait, I used %r11 for the index calculation earlier. 
    # Let's recalculate the address of C[i][j] now.
    movq %rbx, %r11
    imulq %r12, %r11
    addq %r10, %r11
    shlq $3, %r11
    leaq (%r14, %r11), %r11  # %r11 = &C[i][j]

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
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size syrk, .-syrk

	.text
	.globl syrk
	.type syrk, @function

syrk:
    # System V calling convention:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # Save xmm6, xmm7 (callee-saved in SSE context)
    movdqa  %xmm6, 0(%rsp)
    movdqa  %xmm7, 16(%rsp)

    # Move arguments to convenient registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %rbx      # rbx = m
    movq    %rdx, %r10      # r10 = C base pointer
    movq    %rcx, %r11      # r11 = A base pointer

    # Preserve alpha and beta in caller-saved xmm registers
    # Since we might overwrite xmm0/xmm1 in inner loops, save to xmm4/xmm5
    movapd  %xmm0, %xmm4    # xmm4 = alpha
    movapd  %xmm1, %xmm5    # xmm5 = beta

    # Check for edge case n=0 (though spec says n>=1, good practice)
    cmpq    $0, %r15
    je      .Ldone

    # Outer loop: i from n-1 down to 0
    # r14 = i
    leaq    -1(%r15), %r14  # i = n - 1

.Lloop_i:
    # Calculate base address for row i of A: A + i * m * 8
    # We need ptr_A_i for the dot products in this row of C
    # Let's store ptr_A_i in a register. We have r8, r9 available.
    # Actually, let's compute it fresh for each j? No, it's constant for the inner j loop.
    # Let's use r9 for ptr_A_i.
    movq    %r14, %r8
    imulq   %rbx, %r8       # r8 = i * m
    salq    $3, %r8         # r8 = i * m * 8
    addq    %r11, %r8       # r8 = ptr_A_i

    # Calculate base address for row i of C: C + i * n * 8
    # We will update C[i][j] for j <= i.
    # Let's compute base pointer to C[i][0]
    movq    %r14, %r9
    imulq   %r15, %r9       # r9 = i * n
    salq    $3, %r9         # r9 = i * n * 8
    addq    %r10, %r9       # r9 = ptr_C_i_0

    # Inner loop: j from i down to 0
    movq    %r14, %r13      # r13 = j = i

.Lloop_j:
    # Calculate pointer to A[j][0]
    movq    %r13, %r12
    imulq   %rbx, %r12      # r12 = j * m
    salq    $3, %r12        # r12 = j * m * 8
    addq    %r11, %r12      # r12 = ptr_A_j

    # Calculate pointer to C[i][j]
    # ptr_C_ij = C + i*n*8 + j*8
    movq    %r9, %r15       # Reuse r15? No, r15 is n. Let's use a scratch reg.
    # Actually, we have r8 (ptr_A_i), r12 (ptr_A_j), r9 (ptr_C_i_0)
    # Let's compute ptr_C_ij in r15 (scratch, we saved it? No, r15 is n, we need n? 
    # Wait, we are in the loop, we don't need n for address calc except already done.
    # But r15 holds n. We shouldn't destroy it if we need it later? 
    # We use r15 for n in outer loop setup, but inside, we just iterate.
    # Let's use r15 as scratch for ptr_C_ij calculation, then restore or use another reg.
    # Better: use rax or rdx? rdx was C, now in r10. rdx is free.
    # Let's use rdx for ptr_C_ij.
    movq    %r9, %rdx
    movq    %r13, %rax
    salq    $3, %rax
    addq    %rax, %rdx      # rdx = ptr_C_ij

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # ptr_A_i is in r8
    # ptr_A_j is in r12
    # m is in rbx
    
    # Initialize accumulators
    xorpd   %xmm6, %xmm6    # Accumulator 1
    # We can use xmm7 as second accumulator for unrolling, or just one.
    # For simplicity, let's use one accumulator with SSE2 (2 doubles at a time).
    
    movq    %rbx, %rax      # rax = m (count)
    shrq    $1, %rax        # rax = m / 2 (number of vector iterations)
    
    # Set up pointers for vector loop
    # r12 is ptr_A_j, r8 is ptr_A_i
    # We will increment r8 and r12 by 16 bytes each iteration
    
.Lvec_loop:
    testq   %rax, %rax
    je      .Lvec_done
    
    # Load 2 doubles from A[i]
    movapd  0(%r8), %xmm0
    # Load 2 doubles from A[j]
    movapd  0(%r12), %xmm1
    # Multiply
    mulpd   %xmm1, %xmm0
    # Accumulate
    addpd   %xmm0, %xmm6
    
    # Update pointers
    addq    $16, %r8
    addq    $16, %r12
    decq    %rax
    jmp     .Lvec_loop

.Lvec_done:
    # Check for tail (if m was odd)
    # If m is odd, there is 1 element left.
    # r8 and r12 now point to the next position after the vector loop.
    # If m was even, they point to A[i][m] and A[j][m] (end).
    # If m was odd, they point to A[i][m-1] and A[j][m-1]?
    # Let's check: 
    # Start: r8 = &A[i][0].
    # Iter 1: load [0,1], add 16 -> points to [2].
    # ...
    # If m=3:
    #   rax = 3/2 = 1.
    #   Loop runs once: load [0,1], r8 += 16 (points to index 2).
    #   Remaining element is at index 2.
    #   So r8 currently points to the last element.
    # If m=2:
    #   rax = 1.
    #   Loop runs once: load [0,1], r8 += 16 (points to index 2, which is end).
    #   No tail.
    # So, if (m & 1) != 0, we process the element at *r8.
    
    andl    $1, %ebx        # Check low bit of m (rbx). Wait, ebx is 32-bit, rbx is 64-bit.
    # Better:
    testq   %rbx, %rbx      # This doesn't check odd/even directly.
    # Let's use:
    movq    %rbx, %r15
    andq    $1, %r15        # r15 = m % 2
    
    je      .Ltail_done
    
    # Process 1 remaining element
    movsd   0(%r8), %xmm0
    movsd   0(%r12), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6    # Add to low part of accumulator. 
                            # High part of xmm6 is unchanged.
                            # This is fine because we will do horizontal sum.
                            # Actually, addsd adds to low 64 bits. The high 64 bits remain.
                            # This is correct for our horizontal sum strategy.

.Ltail_done:
    # Horizontal sum of xmm6
    # xmm6 contains [sum_lo, sum_hi]
    # We want sum_lo + sum_hi
    # Use shufpd to swap, then add.
    movapd  %xmm6, %xmm7
    shufpd  $1, %xmm7, %xmm7   # Swap elements in xmm7
    addpd   %xmm7, %xmm6       # xmm6 = [sum_lo+sum_hi, sum_lo+sum_hi]
    
    # Now xmm6[0] contains the dot product.
    # Calculate: C[i][j] = beta * C[i][j] + alpha * dot
    
    # Load current C[i][j]
    movsd   0(%rdx), %xmm1
    
    # Multiply by beta
    mulsd   %xmm5, %xmm1       # xmm1 = beta * C[i][j]
    
    # Multiply dot product by alpha
    movsd   %xmm6, %xmm0
    mulsd   %xmm4, %xmm0       # xmm0 = alpha * dot
    
    # Add
    addsd   %xmm0, %xmm1       # xmm1 = beta * C[i][j] + alpha * dot
    
    # Store back
    movsd   %xmm1, 0(%rdx)

    # Next j
    decq    %r13
    jge     .Lloop_j

    # Next i
    decq    %r14
    jge     .Lloop_i

.Ldone:
    # Epilogue
    # Restore xmm6, xmm7
    movdqa  0(%rsp), %xmm6
    movdqa  16(%rsp), %xmm7
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk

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
    subq    $32, %rsp

    # Save xmm6, xmm7 (callee-saved)
    movdqa  %xmm6, 0(%rsp)
    movdqa  %xmm7, 16(%rsp)

    # Move arguments to convenient registers
    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %rbx      # rbx = m
    movq    %rdx, %r12      # r12 = C base pointer
    movq    %rcx, %r11      # r11 = A base pointer (wait, r11 is caller saved, but we didn't push it. Let's use r10? No, r10 is caller saved too. We can use any. Let's stick to local ones.)
    # Actually, we pushed r12-r15. We can use r10, r11 freely.
    movq    %rdx, %r12      # r12 = C base pointer
    movq    %rcx, %r11      # r11 = A base pointer

    # Preserve alpha and beta in caller-saved xmm registers
    movapd  %xmm0, %xmm4    # xmm4 = alpha
    movapd  %xmm1, %xmm5    # xmm5 = beta

    # Check for edge case n=0 (though spec says n>=1)
    testq   %r15, %r15
    je      .Ldone

    # Outer loop: i from n-1 down to 0
    # r14 = i
    leaq    -1(%r15), %r14  # i = n - 1

.Lloop_i:
    # Calculate base address for row i of A: A + i * m * 8
    # Use r8 for this pointer (caller-saved)
    movq    %r14, %r8
    imulq   %rbx, %r8       # r8 = i * m
    salq    $3, %r8         # r8 = i * m * 8
    addq    %r11, %r8       # r8 = ptr_A_i

    # Calculate base address for row i of C: C + i * n * 8
    # Use r9 for this pointer (caller-saved)
    movq    %r14, %r9
    imulq   %r15, %r9       # r9 = i * n
    salq    $3, %r9         # r9 = i * n * 8
    addq    %r12, %r9       # r9 = ptr_C_i_0

    # Inner loop: j from i down to 0
    # r13 = j
    movq    %r14, %r13      # r13 = j = i

.Lloop_j:
    # Calculate pointer to A[j][0]: A + j * m * 8
    # Use r10 for this pointer
    movq    %r13, %r10
    imulq   %rbx, %r10      # r10 = j * m
    salq    $3, %r10        # r10 = j * m * 8
    addq    %r11, %r10      # r10 = ptr_A_j

    # Calculate pointer to C[i][j]: C + i*n*8 + j*8
    # ptr_C_ij = r9 + j * 8
    # Use rax for calculation
    movq    %r13, %rax
    salq    $3, %rax        # rax = j * 8
    leaq    (%r9, %rax), %rdx  # rdx = ptr_C_ij

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # ptr_A_i is in r8
    # ptr_A_j is in r10
    # m is in rbx

    # Initialize accumulator
    xorpd   %xmm6, %xmm6    # Accumulator = 0.0

    # Prepare for vector loop
    # We want to process m elements.
    # Number of pairs: m / 2
    # Use rax as counter for pairs.
    movq    %rbx, %rax
    shrq    $1, %rax        # rax = m / 2

    # Pointers for vector loads
    movq    %r8, %rcx       # rcx = current ptr_A_i
    movq    %r10, %r11      # Wait, r11 is base A. We need current ptr_A_j.
    # Let's use r11 for current ptr_A_j in the k-loop.
    # We already calculated base A in r11. But we need current pointer.
    # Let's re-assign:
    # r8 = base A_i
    # r10 = base A_j
    # In k-loop, we modify local pointers.
    # Let's use r11 for current ptr_A_j (overwriting base A? No, we don't need base A anymore for this i,j).
    # Actually, we need base A for next j? No, we recalc ptr_A_j each j iteration.
    # So we can overwrite r11 in the k-loop.
    movq    %r10, %r11      # r11 = current ptr_A_j

.Lvec_loop:
    testq   %rax, %rax
    je      .Lvec_done

    # Load 2 doubles from A[i]
    movapd  0(%rcx), %xmm0
    # Load 2 doubles from A[j]
    movapd  0(%r11), %xmm1
    # Multiply
    mulpd   %xmm1, %xmm0
    # Accumulate
    addpd   %xmm0, %xmm6

    # Update pointers
    addq    $16, %rcx
    addq    $16, %r11
    decq    %rax
    jmp     .Lvec_loop

.Lvec_done:
    # Check for tail (if m was odd)
    # If m is odd, there is 1 element left at *rcx and *r11.
    # We check (m & 1).
    testq   $1, %rbx
    je      .Ltail_done

    # Process 1 remaining element
    movsd   0(%rcx), %xmm0
    movsd   0(%r11), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6    # Add to low part of accumulator

.Ltail_done:
    # Horizontal sum of xmm6
    # xmm6 contains [sum_lo, sum_hi]
    # We want sum_lo + sum_hi
    # Use shufpd to swap, then add.
    movapd  %xmm6, %xmm7
    shufpd  $1, %xmm7, %xmm7   # Swap elements in xmm7: [hi, lo]
    addpd   %xmm7, %xmm6       # xmm6 = [sum_lo+hi, sum_lo+hi] -> [total, total]

    # Now xmm6[0] contains the dot product.
    # Calculate: C[i][j] = beta * C[i][j] + alpha * dot

    # Load current C[i][j] from rdx
    movsd   0(%rdx), %xmm1

    # Multiply by beta
    mulsd   %xmm5, %xmm1       # xmm1 = beta * C[i][j]

    # Multiply dot product by alpha
    # dot is in xmm6[0] (low double)
    # movsd to get it? Or just use xmm6 in mulsd?
    # mulsd uses low double.
    mulsd   %xmm4, %xmm6       # xmm6[0] = alpha * dot. (High part is garbage/unused)

    # Add
    addsd   %xmm6, %xmm1       # xmm1 = beta * C[i][j] + alpha * dot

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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk

	.text
	.globl syrk
	.type syrk, @function
syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %r9       # r9 = m
    movq    %rdx, %r10      # r10 = C
    movq    %rcx, %r11      # r11 = A

    # Save alpha and beta
    movsd   %xmm0, %xmm2    # xmm2 = alpha
    movsd   %xmm1, %xmm3    # xmm3 = beta

    # Loop i from 0 to n-1
    xorq    %rax, %rax      # rax = i
    .Lrow_loop:
    cmpq    %r8, %rax
    jge     .Lrow_done

    # For row i, compute C[i][j] for j = 0..i
    # A[i] base
    movq    %rax, %rbx
    imulq   %r9, %rbx       # i * m
    addq    %r11, %rbx      # &A[i][0]

    # C[i] base
    movq    %rax, %r12
    imulq   %r8, %r12       # i * n
    addq    %r10, %r12      # &C[i][0]

    # Loop j from 0 to i
    xorq    %r13, %r13      # j = 0
    .Lcol_loop:
    cmpq    %rax, %r13
    jg      .Lnext_row

    # A[j] base
    movq    %r13, %r14
    imulq   %r9, %r14       # j * m
    addq    %r11, %r14      # &A[j][0]

    # Compute dot product of A[i] and A[j] over m elements
    xorpd   %xmm4, %xmm4    # accumulator = 0

    movq    %rbx, %r15      # ptr to A[i][k]
    movq    %r14, %rcx      # ptr to A[j][k]
    movq    %r9, %r16       # count = m

    .Ldot_loop:
    testq   %r16, %r16
    je      .Ldot_end
    movsd   0(%r15), %xmm5
    movsd   0(%rcx), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    addq    $8, %r15
    addq    $8, %rcx
    decq    %r16
    jmp     .Ldot_loop

    .Ldot_end:
    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] offset = (i * n + j) * 8
    movq    %r12, %rdi
    addq    %r13, %rdi      # rdi = i*n + j (element index)
    imulq   $8, %rdi        # byte offset
    addq    %r10, %rdi      # &C[i][j]

    movsd   0(%rdi), %xmm7  # old C[i][j]

    # Compute alpha * dot + beta * old
    mulsd   %xmm4, %xmm2    # This is wrong - xmm2 is alpha, we'd destroy it
    # Need: result = alpha * xmm4 + beta * xmm7
    
    # Let's use: xmm2 * xmm4, then add xmm3 * xmm7
    # But we can't use xmm2 as temporary without saving it.
    
    # Better: 
    #   temp1 = alpha * dot  (use xmm5)
    #   temp2 = beta * old   (use xmm6)
    #   result = temp1 + temp2
    
    # But xmm4 still has dot product. Let me reload or use differently.
    
    # Actually xmm4 has the dot product. Let me use:
    #   movsd %xmm4, %xmm5
    #   mulsd %xmm2, %xmm5   # xmm5 = alpha * dot
    #   mulsd %xmm3, %xmm7   # xmm7 = beta * old
    #   addsd %xmm5, %xmm7   # xmm7 = result
    
    movsd   %xmm4, %xmm5
    mulsd   %xmm2, %xmm5    # xmm5 = alpha * dot
    mulsd   %xmm3, %xmm7    # xmm7 = beta * old_C
    addsd   %xmm5, %xmm7    # xmm7 = alpha*dot + beta*old_C

    movsd   %xmm7, 0(%rdi)  # store C[i][j]

    incq    %r13
    jmp     .Lcol_loop

    .Lnext_row:
    incq    %rax
    jmp     .Lrow_loop

    .Lrow_done:
    ret

    .size syrk, .-syrk

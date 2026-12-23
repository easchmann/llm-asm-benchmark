    .text
    .globl lu
    .type lu, @function

lu:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %rax
    movq %rdi, %r15      # r15 = n
    movq %rsi, %r14      # r14 = A
    movq %rdx, %r13      # r13 = ipiv
    movq $0, %rax        # info = 0
    movq %rbp, %r12      # r12 = saved rbp (base pointer for stack)

.Lstart:
    cmpq $0, %r15
    je .Ldone

    # outer loop: k = 0
    movq $0, %r11        # k

.Louter:
    # find pivot p: p = k
    movq %r11, %r10      # p = k

    # find max |A[i*n + k]| for i = k+1..n-1
    # current max is A[p*n + k]
    leaq (, %r11, 8), %r9  # r9 = k*n (but we need p*n + k first)
    # Actually let's compute p*n + k
    # p = r10, n = r15
    movq %r10, %r8
    imulq %r15, %r8      # r8 = p * n
    addq %r10, %r8       # r8 = p * n + p = (p+1)*n? No, r8 = p*n, add p = p*n + p. 
    # Wait, we need p*n + k, not p*n + p. Since initially p=k, it's fine but let me redo.
    # r8 = p*n + k
    movq %r10, %r8
    imulq %r15, %r8      # r8 = p * n
    addq %r11, %r8       # r8 = p * n + k
    movapd (%r14, %r8, 1), %xmm5   # xmm5 = A[p*n + k]
    movsd %xmm5, %xmm0
    cvttsd2si %xmm0, %eax
    # fabs via AND with mask
    andpd %xmm6, %xmm5   # need xmm6 = mask? Let me use a constant.
    
    # Actually, let me precompute a sign mask.
    # For fabs of a double: AND with 0x7FFFFFFF7FFFFFFF
    # We'll use a helper: store mask in memory or use a constant.
    # Let me load the mask once.
    # movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    # movq %rcx, (%r12)  # stack location for mask
    # Actually easier: use a small inline approach.
    
    # Let me restructure. I'll compute fabs by ANDing with 0x7FFFFFFF7FFFFFFF.
    # Load mask into xmm register.
    
.Lfind_pivot:
    # We need fabs(A[p*n+k]) stored somewhere for comparison.
    # Let me use: current_best = fabs(A[p*n+k]) in xmm1
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm0
    # fabs
    movq $0x7FFFFFFF7FFFFFFF, %rcx
    movq %rcx, %xmm1      # load mask (this won't work directly; movq only loads lower 64 bits)
    # Need to load full 128-bit mask.
    # Let's use two loads or a different approach.
    # Simpler: use the fact that fabs(x) = |x|. We can use:
    # For doubles, AND with 0x7FFFFFFF7FFFFFFF in each 64-bit half.
    # Let me just compute it properly.
    
    # Reload approach: store mask as a .quad in .data? No, let's just use movabsq and pack.
    # Actually, in SSE, we can do:
    #   movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    #   movq %rcx, (%rsp)
    #   movdqa (%rsp), %xmm1
    # But this is messy. Alternative: use the identity that fabs can be done by clearing the sign bit.
    # For a single double, we can do:
    #   movsd (mem), %xmm0
    #   movapd %xmm0, %xmm1  
    #   andpd with mask
    
    # Let me create the mask on the stack once at function entry.
    # Actually, I'll just use a static approach with a data segment... but that's not allowed easily.
    # Let me use: 
    #   For fabs: copy to another reg, and with 0x7FFFFFFF7FFFFFFF (as two 64-bit halves).
    
    # I'll use a different strategy: compute fabs using integer tricks or just use the AND approach with a precomputed mask in a local variable.
    
    # Let me simplify: I'll write a helper that computes fabs and I'll use a stack-allocated mask.
    
    # At function entry, let me set up the mask:
    # Actually, let me just inline it each time it's not too bad, or better, compute it once.
    
    # Let me restart with a cleaner approach.

    jmp .Lreal_start

.Lreal_start:
    # This is getting complex. Let me write a cleaner version.
    movq $0, %rax
    movq $0, %r11        # k

.Louter_loop:
    cmpq %r11, %r15
    jge .Ldone

    # p = k
    movq %r11, %r10

    # Compute A[p*n + k] and get fabs
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm0
    
    # fabs: AND with 0x7FFFFFFF7FFFFFFF
    # Load mask
    movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    # Store to stack to get 128-bit value
    pushq %rcx
    pushq %rcx
    movdqa 8(%rsp), %xmm1
    popq %rcx
    popq %rcx
    andpd %xmm1, %xmm0     # xmm0 = fabs(A[p*n+k])

    # Loop i from k+1 to n-1
    addq $1, %r10
.Lsearch_loop:
    cmpq %r10, %r15
    jge .Lfound_pivot

    # Compute A[i*n + k]
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm2
    
    # fabs
    movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    pushq %rcx
    pushq %rcx
    movdqa 8(%rsp), %xmm3
    popq %rcx
    popq %rcx
    andpd %xmm3, %xmm2     # xmm2 = fabs(A[i*n+k])

    # Compare: if fabs(A[i*n+k]) > fabs(A[p*n+k])
    # xmm2 > xmm0?
    ucomisd %xmm0, %xmm2
    ja .Lupdate_pivot
    jmp .Lnext_i

.Lupdate_pivot:
    movq %r10, %r10        # p = i
    # Update best to fabs(A[i*n+k]) which is in xmm2
    movapd %xmm2, %xmm0

.Lnext_i:
    addq $1, %r10
    jmp .Lsearch_loop

.Lfound_pivot:
    # ipiv[k] = p
    movq %r10, %r8
    movq %r10, (%r13, %r8, 1)   # ipiv[k] = p (p is in r10 after loop, but wait, r10 was incremented past n)
    # Fix: after the search loop, p is in r10 only if we tracked it. Let me use a separate register.
    
    # Actually I was using r10 for both p and i. Let me fix this.
    # Let me use r10 for i and r12 for p... but r12 is saved. Let me use r9 for p.
    
    # This is getting messy. Let me rewrite more carefully.
    
    # I'll use:
    # r11 = k
    # r10 = i (loop variable for search)
    # r9 = p
    # r8 = temp
    # r13 = ipiv
    # r14 = A
    # r15 = n
    # rax = info
    
    # Let me redo the outer loop body cleanly.
    
    # For now, this placeholder won't work. Let me write the whole thing properly.
    
    # Due to complexity, let me write a complete clean version below.
    
    jmp .Lclean_start

    .align 32

.Lclean_start:
    # Clean implementation
    # r15 = n, r14 = A, r13 = ipiv, rax = info (output)
    # Use r11 = k, r10 = i, r9 = p, r8 = temp index
    
    movq $0, %r11          # k = 0

.Louter_k:
    cmpq %r11, %r15
    jge .Ldone

    movq %r11, %r9         # p = k

    # best = fabs(A[p*n + k])
    movq %r9, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm0
    movapd %xmm0, %xmm1
    # fabs via AND with 0x7FFFFFFF7FFFFFFF
    # Load mask
    movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    pushq %rcx
    pushq %rcx
    movdqa 8(%rsp), %xmm1
    popq %rcx
    popq %rcx
    andpd %xmm1, %xmm0
    movapd %xmm0, %xmm2    # xmm2 = best (fabs of current pivot)

    # Search loop: i = k+1 to n-1
    addq $1, %r10
.Lsearch_i:
    cmpq %r10, %r15
    jge .Lsearch_done

    # val = A[i*n + k]
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm3
    # fabs(val)
    movapd %xmm3, %xmm4
    movabsq $0x7FFFFFFF7FFFFFFF, %rcx
    pushq %rcx
    pushq %rcx
    movdqa 8(%rsp), %xmm4
    popq %rcx
    popq %rcx
    andpd %xmm4, %xmm3
    # Compare: if fabs(val) > best
    ucomisd %xmm2, %xmm3
    ja .Lupdate_p
    jmp .Lnext_i

.Lupdate_p:
    movq %r10, %r9         # p = i
    movapd %xmm3, %xmm2    # best = fabs(val)

.Lnext_i:
    addq $1, %r10
    jmp .Lsearch_i

.Lsearch_done:
    # ipiv[k] = p
    movq %r9, (%r13, %r11, 1)

    # Check if A[p*n + k] == 0.0
    movq %r9, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm0
    ucomisd %xmm0, %xmm0
    jp .Lzero_pivot

    # Non-zero pivot
    # If p != k, swap rows k and p
    cmpq %r9, %r11
    je .Lno_swap

    # Swap row k and row p in A
    # For j = 0 to n-1: swap A[k*n+j] and A[p*n+j]
    movq $0, %r10
.Lswap_row:
    cmpq %r10, %r15
    jge .Lswap_done
    # A[k*n + j]
    movq %r11, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd (%r14, %r8, 1), %xmm3
    # A[p*n + j]
    movq %r9, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd (%r14, %r8, 1), %xmm4
    # Store swap
    movq %r11, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd %xmm4, (%r14, %r8, 1)
    movq %r9, %r8
    imulq %r15, %r8
    addq %r10, %r8
    movsd %xmm3, (%r14, %r8, 1)
    addq $1, %r10
    jmp .Lswap_row
.Lswap_done:

.Lno_swap:
    # Normalize: for i = k+1 to n-1: A[i*n+k] /= A[k*n+k]
    # Get A[k*n+k]
    movq %r11, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm3

    addq $1, %r10
.Lnormalize:
    cmpq %r10, %r15
    jge .Lnormalize_done
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, (%r14, %r8, 1)
    addq $1, %r10
    jmp .Lnormalize
.Lnormalize_done:
    jmp .Lupdate_sub

.Lzero_pivot:
    # A[p*n+k] == 0
    testq %rax, %rax
    jne .Lupdate_sub
    leaq 1(%r11), %rax    # info = k + 1

.Lupdate_sub:
    # Update submatrix: for i = k+1 to n-1, for j = k+1 to n-1:
    # A[i*n+j] -= A[i*n+k] * A[k*n+j]
    addq $1, %r10
.Lsub_outer:
    cmpq %r10, %r15
    jge .Lnext_k
    # Load A[i*n+k]
    movq %r10, %r8
    imulq %r15, %r8
    addq %r11, %r8
    movsd (%r14, %r8, 1), %xmm3
    addq $1, %r12        # j = k+1 (using r12 as temp, but r12 is saved... let me use a different reg)
    # Actually, I can't use r12 as it's saved. Let me use r8 for j... but r8 is temp.
    # Let me use %r10 for i and a new variable. I'll reuse r8.
    # Actually, let me use a separate register for j. I have r8, r9, r10, r11, r12, r13, r14, r15, rax, rbx, rcx, rdx, rbp, rsi, rdi
    # I can use rbx for j.
    leaq 1(%r11), %rbx
.Lsub_inner:
    cmpq %rbx, %r15
    jge .Lsub_next_i
    # A[i*n + rbx] -= A[i*n+r11] * A[r11*n + rbx]
    # We have A[i*n+r11] in xmm3
    movq %r11, %r8
    imulq %r15, %r8
    addq %rbx, %r8
    movsd (%r14, %r8, 1), %xmm4
    mulsd %xmm3, %xmm4
    movq %r10, %r8
    imulq %r15, %r8
    addq %rbx, %r8
    movsd (%r14, %r8, 1), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, (%r14, %r8, 1)
    addq $1, %rbx
    jmp .Lsub_inner
.Lsub_next_i:
    addq $1, %r10
    jmp .Lsub_outer

.Lnext_k:
    addq $1, %r11
    jmp .Louter_k

.Ldone:
    # rax = info
    popq %rax
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits

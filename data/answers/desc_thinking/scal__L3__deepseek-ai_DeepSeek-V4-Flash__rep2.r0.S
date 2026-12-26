.text
.globl scal
scal:
    pushq %rbp
    movq %rsp, %rbp
    # rdi = n, rsi = a (double), rdx = x (pointer)
    
    # Convert n to 64-bit (it's already long)
    movq %rdi, %rcx
    # Check for n == 0? (but spec says n>=1, so skip)
    
    # Broadcast scalar a to both lanes of a vector register
    # Use SSE2: movsd + unpcklpd + movlhps
    movsd %xmm0, %xmm1        # xmm1 = [a, a] (lower lane a, upper zero)
    unpcklpd %xmm1, %xmm1     # xmm1 = [a, a]
    movlhps %xmm1, %xmm1      # duplicate to upper lane (same value)
    
    # Process 2 elements per iteration (SSE2)
    # We'll vectorize for simplicity; n is runtime but we handle remainder.
    
    # Loop over elements in steps of 2
    xorl %eax, %eax           # i = 0
.Lloop2:
    cmpq %rcx, %rax           # i < n ?
    jge .Ldone2
    # Load 2 doubles from x[i]
    movupd (%rdx, %rax, 8), %xmm2
    mulpd %xmm1, %xmm2        # multiply both by a
    movupd %xmm2, (%rdx, %rax, 8)
    addq $2, %rax
    jmp .Lloop2
.Ldone2:
    
    # Handle any leftover element if n is odd
    testq $1, %rcx            # n & 1?
    jz .Lfinal
    # Process last element using scalar
    movq %rdx, %r8
    leaq (%rdx, %rcx, 8), %r8 # x + n*8 - but adjust for 0-index
    # Actually compute pointer to last element
    decq %rcx
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2        # xmm0 still holds scalar a
    movsd %xmm2, (%rdx, %rcx, 8)
.Lfinal:
    
    popq %rbp
    ret

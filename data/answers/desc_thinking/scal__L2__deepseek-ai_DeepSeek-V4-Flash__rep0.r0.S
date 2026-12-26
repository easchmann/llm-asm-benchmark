    .text
    .globl scal
    .type scal, @function
scal:
    # System V: rdi = n (long), rsi = a (double), rdx = x (double*)
    # a is in xmm0 (low 64 bits) per floating point arg passing

    # Store n in rcx
    movq %rdi, %rcx

    # Load scalar a into both halves of xmm1 for vector operations
    movsd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1   # xmm1 = [a, a] (two doubles)

    # Initialize loop counter: i = 0
    xorl %eax, %eax          # zero extend to 64-bit

    # Check if n >= 2 for vector path
    cmpq $2, %rcx
    jb .L_scalar_loop

    # Vectorized loop processing 2 doubles per iteration
.L_vector_loop:
    # Process 2 elements (or 1 if odd left)
    movupd (%rdx, %rax, 8), %xmm2   # Load 2 doubles from x[i]
    mulpd %xmm1, %xmm2              # Multiply by [a, a]
    movupd %xmm2, (%rdx, %rax, 8)   # Store back

    # Advance index by 2
    addq $2, %rax

    # Check if we have at least 2 more elements
    leaq -2(%rcx), %r8
    cmpq %rax, %r8
    jge .L_vector_loop

    # Handle possibly one remaining element
    cmpq %rcx, %rax
    jae .L_done

    # One leftover element (n odd)
    movsd (%rdx, %rax, 8), %xmm0
    mulsd %xmm0, %xmm0      # multiply by scalar (xmm0[0] contains a)
    movsd %xmm0, (%rdx, %rax, 8)
    ret

.L_scalar_loop:
    # Simple scalar loop for n=1
    cmpq $0, %rcx
    je .L_done

    # Process one element
    movsd (%rdx), %xmm0
    mulsd %xmm0, %xmm0      # multiply by scalar
    movsd %xmm0, (%rdx)

.L_done:
    ret
.size scal, .-scal

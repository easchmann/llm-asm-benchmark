	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Save callee-saved registers we use
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rbp, %rsp

    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Set up pointers
    movq %rsi, %r12      # r12 = a pointer
    movq %rdx, %r13      # r13 = out pointer
    movq %rdi, %r14      # r14 = n (count)

    # If n == 0, just return
    testq %r14, %r14
    jz .Ldone

    # We'll process elements sequentially.
    # For each element i, out[i] = out[i-1] + a[i], with out[-1] = 0 conceptually.
    # Actually, out[0] = a[0], out[1] = a[0] + a[1], etc.

    # Let's use a simple loop. We can try to vectorize with AVX2,
    # but prefix sum (scan) is sequential by nature. However, we can
    # use a technique: compute the running sum with a scalar accumulator,
    # or we can process multiple elements if we unroll and use a horizontal
    # approach.

    # Actually, for a simple and correct implementation, let's just do a
    # scalar loop with some unrolling. Let's unroll by 4.

    # Main loop: process 4 elements at a time
    # We need to keep track of the cumulative sum.

    movq $0, %r15         # r15 = current prefix sum

.Lmain_loop:
    cmpq $4, %r14
    jl .Ltail

    # Process 4 elements
    # i = current index (implicit, r14 is remaining count)
    # out[i] = r15 + a[i]
    # out[i+1] = r15 + a[i] + a[i+1]
    # out[i+2] = r15 + a[i] + a[i+1] + a[i+2]
    # out[i+3] = r15 + a[i] + a[i+1] + a[i+2] + a[i+3]

    # Load 4 a values
    movq (%r12), %rax        # a[i]
    addq %r15, %rax          # rax = r15 + a[i]
    movq %rax, (%r13)        # out[i] = r15 + a[i]

    movq 8(%r12), %rcx       # a[i+1]
    addq %rcx, %rax          # rax = r15 + a[i] + a[i+1]
    movq %rax, 8(%r13)       # out[i+1]

    movq 16(%r12), %rdx      # a[i+2]
    addq %rdx, %rax          # rax = r15 + a[i] + a[i+1] + a[i+2]
    movq %rax, 16(%r13)      # out[i+2]

    movq 24(%r12), %rbx      # a[i+3]
    addq %rbx, %rax          # rax = r15 + a[i] + a[i+1] + a[i+2] + a[i+3]
    movq %rax, 24(%r13)      # out[i+3]

    # Update r15 to be the new prefix sum after these 4 elements
    movq %rax, %r15

    # Advance pointers and decrement count
    addq $32, %r12
    addq $32, %r13
    subq $4, %r14

    jmp .Lmain_loop

.Ltail:
    # Process remaining elements (1, 2, or 3)
    testq %r14, %r14
    jz .Ldone

    # Process one element
    movq (%r12), %rax
    addq %r15, %rax
    movq %rax, (%r13)
    movq %rax, %r15
    addq $8, %r12
    addq $8, %r13
    subq $1, %r14
    testq %r14, %r14
    jz .Ldone

    # Process second element
    movq (%r12), %rax
    addq %r15, %rax
    movq %rax, (%r13)
    movq %rax, %r15
    addq $8, %r12
    addq $8, %r13
    subq $1, %r14
    testq %r14, %r14
    jz .Ldone

    # Process third element
    movq (%r12), %rax
    addq %r15, %rax
    movq %rax, (%r13)
    movq %rax, %r15
    addq $8, %r12
    addq $8, %r13

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

	.size prefix_sum, .-prefix_sum

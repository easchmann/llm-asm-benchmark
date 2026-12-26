    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

    .text
jacobi2d:
    pushq %rbx
    pushq %r12
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # compute 2*tsteps (we do two swaps per iteration)
    leaq (%rdi,%rdi), %rdi

    # broadcast 0.2 into ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # compute stride = 8*n
    leaq (,%rsi,8), %r10       # r10 = 8*n (byte stride per row)
    # We'll need row pointer increments: 8*n

    # n-1 as comparison bound, n-2 for interior
    leaq -1(%rsi), %r9         # r9 = n-1 (for scalar loop bound)
    leaq -2(%rsi), %r8         # r8 = n-2

    # vector end = 1 + ((n-2) & -4)
    movq %r8, %rax             # n-2
    andq $-4, %rax             # (n-2) & ~3
    leaq 1(%rax), %rax         # +1
    # This is the column index j that ends the vector loop (exclusive)

    # Main loop over half-steps (2*tsteps total)
.Lhalfstep_loop:
    # Setup row pointers for row i=1
    # source pointer = (rdx) + 8*n (row 1), but we keep rdx as base for source
    # We'll use r8 as i, but we need it free for loop counter; so use rbx/r12 for temp
    movq %rdx, %r10            # r10 = source base (row 0)
    addq %r10, %r10            # r10 = 2*base (temp)
    # Actually, let's compute properly:
    movq %rdx, %r11            # r11 = source base (will be row i)
    addq %r10, %r11            # r11 = source + 8*n  -> row 1
    movq %rdx, %rbx            # rbx = source row 0 (row i-1 initially)
    leaq (%rdx,%r10,2), %r12   # r12 = source + 2*8*n -> row 2 (row i+1)
    # destination pointer = rcx + 8*n (row 1)
    movq %rcx, %r9             # temp use r9 for dest base
    addq %r10, %r9             # r9 = dest + 8*n -> row 1
    # We'll use r9 as dest pointer, but we need it for loop bound later; so use r13? We'll store it in r11? Wait:
    # Actually, we need to keep r9 as the dest row pointer. But we need r9 for column loop bound; we can use rax for bound and r9 as ptr.
    # Let's store dest row in r9 and keep it advancing.
    movq %rdx, %r10            # r10 = source base pointer (for advancing each row)
    # Not needed further.

    # Initialize row loop counter i=1 (we'll use r8 for i, but we need it for bound; we'll store i in a callee-saved? We have rbx and r12 already used.
    # Use another register: we'll use r13? But we didn't push it. Let's push r13 too.
    # Actually, we can use r8 as i by pushing it? It's caller-saved; we can use it and not care across function calls? But we must preserve it for caller. So push it.
    pushq %r13
    pushq %r8
    pushq %r9
    pushq %rax
    # But this is getting messy. Let's reorganize.

    # Better: Use rbx = i (row index), r12 = n-1 (row bound), r13 = n-2 (for scalar bound), all callee-saved.
    # We have rbx and r12 already pushed; we'll add r13.

    # Let's rewrite from scratch with cleaner register usage.

    .p2align 4
    # Restart with proper register plan:
    # We will keep: rdi = remaining half-steps, rsi = n (but we can clobber rsi), rdx = source base, rcx = dest base.
    # Callee-saved: rbx, r12, r13, r14, r15. Use rbx, r12, r13.
    # We'll use:
    #   rbx = row index i (1..n-2)
    #   r12 = n-1 (loop bound for i)
    #   r13 = n-2 (scalar bound)
    #   r14 = vector end (1 + ((n-2)&-4))
    #   r15 = stride (8*n)
    #   r8  = source row i pointer
    #   r9  = source row i-1 pointer
    #   r10 = source row i+1 pointer
    #   r11 = dest row i pointer
    #   rax = column index j (both loops)
    # We'll need to push r13, r14, r15? We'll push rbx, r12, r13, r14, r15.

    # Let's just recompute everything cleanly.

    # After the initial prologue, we have:
    # rdi=tsteps, rsi=n, rdx=A, rcx=B

    # Compute 2*tsteps in rdi
    leaq (%rdi,%rdi), %rdi

    # Compute stride = 8*n into r15
    leaq (,%rsi,8), %r15

    # Compute n-1 (row loop bound) into r12
    leaq -1(%rsi), %r12

    # Compute n-2 (scalar bound) into r13
    leaq -2(%rsi), %r13

    # Compute vector end = 1 + ((n-2)&-4) into r14
    movq %r13, %r14
    andq $-4, %r14
    leaq 1(%r14), %r14

    # broadcast 0.2
    vbroadcastsd .LC0(%rip), %ymm15

    # Save callee-saved registers we'll use: rbx, r12, r13, r14, r15
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Main loop over half-steps
.Lhalf_loop:
    # Setup for row i=1:
    # source row i pointer = rdx + 8*n
    leaq (%rdx,%r15), %r8
    # source row i-1 = rdx
    movq %rdx, %r9
    # source row i+1 = rdx + 2*8*n
    leaq (%rdx,%r15,2), %r10
    # dest row i = rcx + 8*n
    leaq (%rcx,%r15), %r11
    # i = 1
    movq $1, %rbx

.Lrow_loop:
    # Check if i < n-1 (i <= n-2)
    cmpq %r12, %rbx
    jge .Lrow_done

    # Vector part: j from 1 to r14-1 (exclusive)
    movq $1, %rax
    cmpq %r14, %rax
    jge .Lscalar_loop

.Lvector_loop:
    # Load 4 elements from row i, columns j to j+3
    vmovupd (%r8,%rax,8), %ymm0        # centre (row i)
    vmovupd -8(%r8,%rax,8), %ymm1      # left (j-1)
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r8,%rax,8), %ymm1       # right (j+1)
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax,8), %ymm1        # up (row i-1)
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r10,%rax,8), %ymm1       # down (row i+1)
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)

    addq $4, %rax
    cmpq %r14, %rax
    jl .Lvector_loop

    # Scalar part: j from r14 to n-2 (exclusive? n-1 bound)
.Lscalar_loop:
    cmpq %r13, %rax      # while j <= n-2? Actually n-2 = r13, so while j <= r13
    jg .Lrow_next

    # Compute one element
    vmovsd (%r8,%rax,8), %xmm0
    vmovsd -8(%r8,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r8,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r9,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r10,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)

    incq %rax
    jmp .Lscalar_loop

.Lrow_next:
    # Advance row pointers by stride (8*n)
    addq %r15, %r8
    addq %r15, %r9
    addq %r15, %r10
    addq %r15, %r11
    incq %rbx
    jmp .Lrow_loop

.Lrow_done:
    # Swap source and destination
    xchgq %rdx, %rcx
    # Decrement half-step counter
    decq %rdi
    jnz .Lhalf_loop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

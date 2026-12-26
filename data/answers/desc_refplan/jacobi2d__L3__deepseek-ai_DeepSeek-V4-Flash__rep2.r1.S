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
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # compute 2*tsteps (we do two swaps per iteration)
    leaq (%rdi,%rdi), %rdi

    # broadcast 0.2 into ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # compute stride = 8*n
    leaq (,%rsi,8), %r15       # r15 = 8*n (byte stride per row)

    # n-1 as comparison bound for row loop, n-2 for scalar bound
    leaq -1(%rsi), %r12        # r12 = n-1
    leaq -2(%rsi), %r13        # r13 = n-2

    # vector end = 1 + ((n-2) & -4)
    movq %r13, %r14            # r14 = n-2
    andq $-4, %r14             # (n-2) & ~3
    leaq 1(%r14), %r14         # r14 = 1 + ((n-2) & -4)

    # Main loop over half-steps (2*tsteps total)
.Lhalfstep_loop:
    # Setup row pointers for row i=1
    # source row i = rdx + 8*n
    leaq (%rdx,%r15), %r8
    # source row i-1 = rdx
    movq %rdx, %r9
    # source row i+1 = rdx + 2*8*n
    leaq (%rdx,%r15,2), %r10
    # destination row i = rcx + 8*n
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

    # Scalar part: j from r14 to n-2 (inclusive)
.Lscalar_loop:
    cmpq %r13, %rax      # while j <= n-2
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
    jnz .Lhalfstep_loop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

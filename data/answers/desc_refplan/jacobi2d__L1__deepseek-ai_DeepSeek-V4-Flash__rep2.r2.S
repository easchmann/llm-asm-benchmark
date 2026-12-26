    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

    .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    vzeroupper

    # Load 0.2 broadcast into ymm15
    vmovapd .LC0(%rip), %ymm15

    # rdi = 2 * tsteps (total half-steps)
    addq    %rdi, %rdi

    # Compute byte stride = 8*n
    movq    %rsi, %r10
    shlq    $3, %r10            # r10 = 8*n (byte stride)

    # Save original n for bounds checks
    movq    %rsi, %r13          # r13 = n (original)

    # Main half-step loop
.Lhalfstep:
    # Setup row pointers for row 1:
    # rdx = source base, rcx = dest base
    # r10 = source row 1, r11 = dest row 1
    # r12 = source row 0, rbx = source row 2
    
    movq    %rdx, %r10
    addq    %r10, %r10          # r10 = 2*8*n = 16*n? NO - need byte stride
    # Fix: use the saved byte stride
    movq    %rdx, %r10
    addq    %r10, %r10          # WRONG - need actual stride
    # Correct setup:
    movq    %rdx, %r10
    addq    %rsi, %r10          # not correct either
    
    # Let me redo properly:
    movq    %rdx, %r10
    addq    %rsi, %r10          # rsi is n, not byte stride
    # Need byte stride stored separately
    
    # I'll store byte stride in r14
    movq    %rsi, %r14
    shlq    $3, %r14            # r14 = 8*n
    
    movq    %rdx, %r10
    addq    %r14, %r10          # r10 = source row 1
    movq    %rcx, %r11
    addq    %r14, %r11          # r11 = dest row 1
    
    movq    %r10, %r12
    subq    %r14, %r12          # r12 = source row 0
    movq    %r10, %rbx
    addq    %r14, %rbx          # rbx = source row 2

    # Compute loop bounds
    # r8 = row index = 1
    # rax = vector end = 1 + ((n-2) & -4)
    movq    %r13, %rax
    subq    $2, %rax            # n-2
    andq    $-4, %rax           # (n-2) & -4
    incq    %rax                # vector end (exclusive)

    # r9 = scalar end = n-1
    movq    %r13, %r9
    decq    %r9                 # n-1

    xorl    %r8d, %r8d          # row index = 1
    incq    %r8                 # r8 = 1

.Lrowloop:
    cmpq    %r9, %r8
    jge     .Lrowdone

    # Vector loop: j from 1 while j < rax
    movl    $1, %esi            # j = 1
    cmpq    %rax, %rsi
    jge     .Lvectorscalar
    
.Lvectorloop:
    cmpq    %rax, %rsi
    jge     .Lvectorscalar

    # Compute byte offset
    movq    %rsi, %rdi
    shlq    $3, %rdi            # byte offset

    # Load centre: A[i][j]
    movq    %r10, %r15
    addq    %rdi, %r15
    vmovupd (%r15), %ymm0

    # Add left: A[i][j-1]
    leaq    -8(%r10,%rdi), %r15
    vmovupd (%r15), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add right: A[i][j+1]
    leaq    8(%r10,%rdi), %r15
    vmovupd (%r15), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add down: A[i+1][j]
    movq    %rbx, %r15
    addq    %rdi, %r15
    vmovupd (%r15), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add up: A[i-1][j]
    movq    %r12, %r15
    addq    %rdi, %r15
    vmovupd (%r15), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to B[i][j]
    movq    %r11, %r15
    addq    %rdi, %r15
    vmovupd %ymm0, (%r15)

    addq    $4, %rsi
    jmp     .Lvectorloop

.Lvectorscalar:
    # Scalar loop: j from max(1, vector_end) to n-2
    movq    %rax, %rsi          # start at vector_end
    cmpq    %rsi, %r9
    jle     .Lscalardone

.Lscalarloop:
    cmpq    %r9, %rsi
    jge     .Lscalardone

    # Compute byte offset
    movq    %rsi, %rdi
    shlq    $3, %rdi

    # Load centre
    movq    %r10, %r15
    addq    %rdi, %r15
    vmovsd  (%r15), %xmm0

    # Add left
    leaq    -8(%r10,%rdi), %r15
    vmovsd  (%r15), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add right
    leaq    8(%r10,%rdi), %r15
    vmovsd  (%r15), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add down
    movq    %rbx, %r15
    addq    %rdi, %r15
    vmovsd  (%r15), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add up
    movq    %r12, %r15
    addq    %rdi, %r15
    vmovsd  (%r15), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Multiply by 0.2
    vmulsd  %xmm15, %xmm0, %xmm0

    # Store to dest
    movq    %r11, %r15
    addq    %rdi, %r15
    vmovsd  %xmm0, (%r15)

    incq    %rsi
    jmp     .Lscalarloop

.Lscalardone:
    # Advance row pointers by 8*n
    addq    %r14, %r10
    addq    %r14, %r11
    addq    %r14, %r12
    addq    %r14, %rbx
    incq    %r8
    jmp     .Lrowloop

.Lrowdone:
    # Source/dest swap
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalfstep

    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size jacobi2d, .-jacobi2d

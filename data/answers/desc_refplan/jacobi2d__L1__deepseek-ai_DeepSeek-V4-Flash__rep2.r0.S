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

    # rdi = 2 * tsteps (total number of half-steps)
    addq    %rdi, %rdi

    # Set up loop over half-steps
    # rdx = source, rcx = destination (will be swapped after each)

    # Compute row stride in bytes: 8 * n
    leaq    (%rsi,%rsi,4), %r10   # r10 = 5*n (will later add n to get 8*n? Actually just compute stride)
    # Actually compute 8*n properly:
    leaq    (%rsi,%rsi,4), %r10   # r10 = 5*n
    addq    %rsi, %r10            # r10 = 6*n
    shlq    $3, %rsi              # rsi = 8*n (byte stride)
    # But we need n as well for bounds, so save original n somewhere? We already modified rsi.
    # We'll recompute n as rsi/8 when needed.
    # To avoid confusion, let's keep rsi as byte stride, and compute column bounds from it.

    # r8 = row index = 1
    # We'll use byte offsets for row starts.

    # Save callee-saved registers, already done.

    # Main half-step loop
.Lhalfstep:
    # Setup row pointers for row 1:
    # r10 = A + 8*n (row 1 source)  -- but we need to handle both source/dest
    # Actually, source is rdx, dest is rcx
    # We'll use r11 = dest row pointer, r12 = source row i-1, rbx = source row i+1, r10 = source row i
    # Initialize:
    movq    %rdx, %r10        # r10 = source row 0
    addq    %rsi, %r10        # r10 = source row 1 (i=1)
    movq    %r10, %r12        # r12 = source row i-1 = row 0
    subq    %rsi, %r12
    movq    %r10, %rbx        # rbx = source row i+1 = row 2
    addq    %rsi, %rbx
    movq    %rcx, %r11        # r11 = dest row 0
    addq    %rsi, %r11        # r11 = dest row 1

    # Compute n (original) = rsi/8, but we'll use byte offsets.
    # Column end for vector part: 1 + ((n-2) & -4)  -> in elements
    # We'll compute n = rsi/8, then n-2, mask, etc.
    movq    %rsi, %r9
    shrq    $3, %r9           # r9 = original n
    subq    $2, %r9           # r9 = n-2
    movq    %r9, %rax
    andq    $-4, %rax         # rax = (n-2) & -4
    incq    %rax              # rax = 1 + ((n-2) & -4)  -> vector loop end column (exclusive)
    leaq    1(%r9), %r9       # r9 = n-1 (scalar loop end)

    # Row loop
    movq    $1, %r8           # row index i = 1
.Lrowloop:
    cmpq    %r9, %r8          # while i < n-1
    jge     .Lrowdone

    # Vector part: for j from 1 to rax-1 (step 4)
    # j = 1, so byte offset = 8
    leaq    8(%r10), %rdi    # rdi = &src[i][1]
    leaq    8(%r11), %rsi2   # but rsi is occupied as stride, use another reg
    # Use rdi for source pointer, rsi2 for dest? We have limited registers.
    # We'll use registers: source pointer in rdi, dest in rsi (careful we need stride)
    # Let's re-plan: We can use rdi as vector source loop variable, rsi as dest loop variable,
    # but rsi is busy as stride. So let's use rbx, r12 for source loop, r11 for dest.
    # Actually we already have r10/r12/rbx as source rows, r11 as dest.
    # For vector loop we need: centre = [r10 + 8*j], left = [r10+8*j-8], right=[r10+8*j+8],
    # up = [r12+8*j], down=[rbx+8*j].
    # Use rdi as j counter (byte offset)  
    movq    $8, %rdi         # j*8 = 8 (since j=1)
    cmpq    %rax, %rdi       # while j < rax (in byte units? rax is in elements)
    # Actually rax is in elements, so we can just use rdi as element index*8.
    # We'll compare rdi/8 against rax.
    # Easier: use rdi as element index, j, then compute addresses with addq.

    # Let's start again with clean registers:
    # r10 = source row i, r12 = source row i-1, rbx = source row i+1, r11 = dest row i
    # rdi = column index j (element)
    # rax = vector end column
    movq    $1, %rdi
.Lvectorloop:
    cmpq    %rax, %rdi
    jge     .Lvectorscalar

    # Load centre
    movq    %rdi, %r9        # temp j
    shlq    $3, %r9          # byte offset
    movq    %r10, %r8        # base
    addq    %r9, %r8
    vmovupd (%r8), %ymm0     # centre (4 doubles)

    # Add left: A[i][j-1]
    movq    %r10, %r8
    addq    %r9, %r8
    subq    $8, %r8
    vmovupd (%r8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add right: A[i][j+1]
    movq    %r10, %r8
    addq    %r9, %r8
    addq    $8, %r8
    vmovupd (%r8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add down: A[i+1][j] (row i+1 is rbx)
    movq    %rbx, %r8
    addq    %r9, %r8
    vmovupd (%r8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Add up: A[i-1][j] (row i-1 is r12)
    movq    %r12, %r8
    addq    %r9, %r8
    vmovupd (%r8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to B[i][j]
    movq    %r11, %r8
    addq    %r9, %r8
    vmovupd %ymm0, (%r8)

    # Advance j by 4
    addq    $4, %rdi
    jmp     .Lvectorloop

.Lvectorscalar:
    # Scalar loop: from j = rax to n-2
    # We already have j = rax (from vector loop), but it might have exited with j >= rax
    # Actually if vector loop didn't run, j should be 1; we need to start at max(1, rax)
    # Since vector loop always starts at 1 and increments by 4, j will be multiple of 4+1.
    # We'll use rdi as j.
    # But we need to handle case where rax might be >1, but vector loop already ran.
    # Scalar loop condition: j < n-1 (original n)
    # We have r9 = n-1 (element)
    # Let's re-set scalar j = max(1, rax) which is rdi if vector ran, else 1.
    # Actually after vector loop, rdi is either rax (if exited due to j>=rax) or
    # could be larger if we didn't run vector at all. Let's just set rdi to rax.
    movq    %rax, %rdi
.Lscalarloop:
    cmpq    %r9, %rdi
    jge     .Lscalardone

    # Compute one element
    # Centre
    movq    %rdi, %r8
    shlq    $3, %r8          # byte offset
    movq    %r10, %rcx2      # we can use rcx as scratch (it's dest, but we can use it)
    # Actually rcx is the destination base, but we'll use it as scratch since we have r11.
    movq    %r10, %rax2      # use rax as scratch
    addq    %r8, %rax2
    vmovsd  (%rax2), %xmm0   # centre (scalar)

    # Left
    movq    %r10, %rax2
    addq    %r8, %rax2
    subq    $8, %rax2
    vmovsd  (%rax2), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Right
    movq    %r10, %rax2
    addq    %r8, %rax2
    addq    $8, %rax2
    vmovsd  (%rax2), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Down (i+1 row is rbx)
    movq    %rbx, %rax2
    addq    %r8, %rax2
    vmovsd  (%rax2), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Up (i-1 row is r12)
    movq    %r12, %rax2
    addq    %r8, %rax2
    vmovsd  (%rax2), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Multiply by 0.2 (scalar)
    vmulsd  %xmm15, %xmm0, %xmm0  # xmm15 contains 0.2 in low 64 bits

    # Store to dest row i
    movq    %r11, %rax2
    addq    %r8, %rax2
    vmovsd  %xmm0, (%rax2)

    incq    %rdi
    jmp     .Lscalarloop

.Lscalardone:
    # Advance row pointers
    addq    %rsi, %r10
    addq    %rsi, %r12
    addq    %rsi, %rbx
    addq    %rsi, %r11
    incq    %r8
    jmp     .Lrowloop

.Lrowdone:
    # Swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi          # decrement half-step counter (we used rdi for tsteps*2)
    jnz     .Lhalfstep

    # Restore callee-saved
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

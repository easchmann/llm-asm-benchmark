# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# 0.2 as double in 64-bit, then we broadcast to 256-bit
    .section .rodata
    .align 8
Lconst_02:
    .double 0.2
    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %r12

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps: 2 * tsteps
    movq    %rdi, %r8          # r8 = 2*tsteps (total half-steps)

    # Load 0.2 into ymm15
    vmovapd Lconst_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Pre-compute n in various forms
    movq    %rsi, %r9
    # r9 = n
    # We need n-1, n-2
    leaq    -1(%rsi), %r10     # r10 = n-1 (last interior row index)
    leaq    -2(%rsi), %r11     # r11 = n-2

    # Total number of interior rows = n-2 (rows 1 to n-2)
    # We'll use r10 as loop counter for rows (from 1 to n-2)

    # Pointer offsets: 8*n bytes per row
    movq    %rsi, %rax
    leaq    (%rsi,%rsi), %rax  # 2*n? No, we need 8*n
    # Actually: stride = 8*n bytes
    # Let's compute stride in a register we can reuse
    movq    %rsi, %rax
    salq    $3, %rax            # rax = 8*n

    # Main loop over half-steps
    # %r8 = number of half-steps (2*tsteps)
Louter_loop:
    testq   %r8, %r8
    jle     Ldone_all_steps

    # Initialize row pointers for the first interior row (i=1)
    # Source is in rdx, destination in rcx
    # For row i:
    #   src_row_i = rdx + i*8*n
    #   src_row_i-1 = rdx + (i-1)*8*n
    #   src_row_i+1 = rdx + (i+1)*8*n
    #   dst_row_i = rcx + i*8*n
    #
    # For i=1:
    #   src_row_0 = rdx + 0
    #   src_row_1 = rdx + 8*n
    #   src_row_2 = rdx + 16*n
    #   dst_row_1 = rcx + 8*n

    movq    %rdx, %rbx         # rbx = src_row_i-1 (row 0)
    leaq    (%rdx,%rax), %r12  # r12 = src_row_i (row 1) = rdx + 8*n
    leaq    (%r12,%rax), %r13  # Wait, I used r13. Let me reorganize.

    # Let me redo the register usage more carefully:
    # rbx = src row i-1
    # r12 = src row i
    # r13 = src row i+1
    # r14 = dst row i
    # r15 = not needed, use r11 for column loop counter

    # Actually, let me use:
    # rbx = src row i-1
    # r12 = src row i
    # r13 = src row i+1
    # r14 = dst row i
    # But r13, r14, r15 are callee-saved. Need to save them.

    # Let me restart with proper callee-saved registers.
    # I already pushed rbx and r12. Let me also push r13 and r14.
    # Actually, let me re-plan: I'll save rbx, r12, r13, r14.

    # Hmm, I already pushed rbx and r12. Let me adjust.
    # Let me use different registers to avoid saving too many.

    # New plan for registers:
    # rdi = tsteps (overwritten)
    # rsi = n (kept)
    # rdx = A (swapped)
    # rcx = B (swapped)
    # r8 = half-step counter
    # r9 = n (for stride computation)
    # rax = 8*n (stride, recomputed or kept)
    # rbx = src row i-1
    # r12 = src row i
    # r13 = src row i+1
    # r14 = dst row i
    # r10 = row index i
    # r11 = n-2 (last interior row)
    # r15 = column loop end for vector part
    # ymm0, ymm1, ymm2 = temporaries
    # ymm15 = 0.2

    # I need to save rbx, r12, r13, r14.
    # Let me redo the prologue.

    # Actually, let me just rewrite the whole thing properly.

    # I'll save rbx, r12, r13, r14
    # Prologue:
    # push rbx, r12, r13, r14

    # Let me restart the function body properly.

    # --- I already pushed rbx and r12. Let me pop them and redo.
    # Actually, let me just continue and save r13, r14 too.
    # I'll push them now.

    pushq   %r13
    pushq   %r14

    # Now reinitialize everything properly.
    # rdi was overwritten with 2*tsteps in r8. Let me redo.

    # Let me just redo the whole computation from the saved arguments.
    # The arguments are still in rsi (n), rdx (A), rcx (B) but rdi was modified.
    # Wait, I already did movq %rdi, %r8 and then salq, so rdi is still tsteps.
    # Let me re-extract.

    # rdi = tsteps (still intact? Let me check: I did movq %rdi, %r8, so rdi is unchanged)
    # rsi = n
    # rdx = A
    # rcx = B

    # Total half-steps = 2 * tsteps
    movq    %rdi, %r8
    addq    %rdi, %r8          # r8 = 2*tsteps

    # n = rsi
    # stride = 8*n
    movq    %rsi, %rax
    salq    $3, %rax            # rax = 8*n

    # Last interior row index = n-2
    leaq    -2(%rsi), %r11     # r11 = n-2

    # Start of outer loop over half-steps
    # At this point r8 = 2*tsteps

    # We're already inside Louter_loop from before, but let me restart cleanly.
    # Actually, the code above is messy. Let me just write it fresh.

    # Let me pop what I pushed and rewrite.
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Fresh start
    # Save callee-saved: rbx, r12, r13, r14
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load 0.2 broadcast to ymm15
    vmovapd Lconst_02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # r8 = 2 * tsteps
    movq    %rdi, %r8
    addq    %rdi, %r8

    # rax = 8*n (stride)
    movq    %rsi, %rax
    salq    $3, %rax

    # r11 = n-2 (last interior row index)
    leaq    -2(%rsi), %r11

    # Outer loop: r8 = number of remaining half-steps
Louter:
    testq   %r8, %r8
    jle     Ldone

    # Initialize pointers for row i=1
    # rbx = src row 0 = rdx + 0
    movq    %rdx, %rbx
    # r12 = src row 1 = rdx + stride
    leaq    (%rdx,%rax), %r12
    # r13 = src row 2 = rdx + 2*stride
    leaq    (%r12,%rax), %r13
    # r14 = dst row 1 = rcx + stride
    leaq    (%rcx,%rax), %r14

    # r10 = row index i, starting at 1
    movq    $1, %r10

    # Inner loop over rows
Linner:
    cmpq    %r10, %r11
    jg      Lnext_step

    # For row i, process interior columns
    # Vector part: j from 1, step 4, while j <= n-5 (so j+3 <= n-2)
    # Actually, we process 4 doubles at a time: columns j, j+1, j+2, j+3
    # The last vector load starts at column j where j+3 <= n-2, i.e., j <= n-5
    # So the vector loop runs while j + 3 < n-1, i.e., j < n-4
    # rax = 8*n, let me use a different register for the vector loop bound
    # Vector loop: j starts at 1, ends at 1 + ((n-2) & -4) - 4 ... let me think
    # Number of interior columns = n-2
    # Number of vector iterations = (n-2) / 4 (integer division)
    # Let me compute the end column for vector: 1 + 4 * ((n-2)/4)
    # Actually, simpler: vector loop while j + 4 <= n-1, i.e., j < n-5+1 = n-4
    # Hmm, let me just compute: vec_end = 1 + ((n-2) & -4)
    # If n-2 = 4, vec_end = 5, so j goes 1, 5 -> but j=5 means we process cols 5,6,7,8 which is wrong.
    # Let me be more careful.
    # Interior columns: 1, 2, ..., n-2
    # Vector iteration at column j processes j, j+1, j+2, j+3
    # We need j+3 <= n-2, so j <= n-5
    # Vector loop: j = 1, 5, 9, ... while j <= n-5
    # So the last vector j is 1 + 4*k where k = floor((n-5-1)/4) = floor((n-6)/4)
    # Or equivalently, the number of vector iterations = floor((n-2)/4) if n-2 >= 4, etc.
    # Let me just compute: vec_iters = (n-2) / 4 (integer division)
    # Total columns processed by vector = 4 * vec_iters
    # Remaining scalar columns = (n-2) - 4*vec_iters

    # Let me compute vec_end_col = 1 + 4 * ((n-2)/4)
    # This is the first column NOT processed by vector
    movq    %rsi, %rcx          # rcx = n (temporarily, we'll restore)
    leaq    -2(%rcx), %rcx      # rcx = n-2
    andq    $-4, %rcx           # rcx = (n-2) & -4
    addq    $1, %rcx            # rcx = 1 + ((n-2) & -4) = vec_end (first col not in vector part)

    # r9 = current column j, starting at 1
    movq    $1, %r9

    # Vector loop
Lvec_loop:
    cmpq    %r9, %rcx
    jge     Lscalar_loop

    # At column j = r9
    # Load and compute:
    # A[i][j]   from r12 + 8*j
    # A[i][j-1] from r12 + 8*j - 8
    # A[i][j+1] from r12 + 8*j + 8
    # A[i+1][j] from r13 + 8*j
    # A[i-1][j] from rbx + 8*j

    # ymm0 = A[i][j]
    vmovupd (%r12,%r9,8), %ymm0
    # ymm1 = A[i][j-1]
    vmovupd -8(%r12,%r9,8), %ymm1
    # ymm2 = A[i][j+1]
    vmovupd 8(%r12,%r9,8), %ymm2

    # ymm0 += ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # ymm0 += ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # ymm0 += A[i+1][j]
    vaddpd  (%r13,%r9,8), %ymm0, %ymm0
    # ymm0 += A[i-1][j]
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
    # ymm0 *= 0.2
    vmulpd  %ymm15, %ymm0, %ymm0
    # Store to B[i][j]
    vmovupd %ymm0, (%r14,%r9,8)

    # Advance j by 4
    addq    $4, %r9
    jmp     Lvec_loop

    # Scalar loop
Lscalar_loop:
    # Process remaining scalar columns: j from r9 to n-2
    # Loop while r9 <= n-2
    # r11 = n-2
Lscalar_inner:
    cmpq    %r9, %r11
    jg      Ladvance_row

    # Scalar computation for column j = r9
    # Load 5 doubles
    # A[i][j]
    vmovsd  (%r12,%r9,8), %xmm0
    # A[i][j-1]
    vmovsd  -8(%r12,%r9,8), %xmm1
    # A[i][j+1]
    vmovsd  8(%r12,%r9,8), %xmm2
    # A[i+1][j]
    vmovsd  (%r13,%r9,8), %xmm3
    # A[i-1][j]
    vmovsd  (%rbx,%r9,8), %xmm4

    # xmm0 += xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # xmm0 += xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    # xmm0 += xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    # xmm0 += xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    # xmm0 *= 0.2
    vmulsd  %xmm15, %xmm0, %xmm0
    # Store to B[i][j]
    vmovsd  %xmm0, (%r14,%r9,8)

    # Advance j
    addq    $1, %r9
    jmp     Lscalar_inner

    # Advance row pointers
Ladvance_row:
    # Move to next row
    addq    %rax, %rbx         # rbx += 8*n
    addq    %rax, %r12         # r12 += 8*n
    addq    %rax, %r13         # r13 += 8*n
    addq    %rax, %r14         # r14 += 8*n
    addq    $1, %r10           # i++

    jmp     Linner

    # Next half-step
Lnext_step:
    # Swap source and destination
    xchgq   %rdx, %rcx

    # Decrement half-step counter
    decq    %r8
    jmp     Louter

Ldone:
    # Clean up
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d

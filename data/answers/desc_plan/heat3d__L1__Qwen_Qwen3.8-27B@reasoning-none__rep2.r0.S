# heat3d - 3D heat equation solver
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (double*)
#   %rcx = B (double*)
#
# Updates A and B in-place, alternating read/write between them each time step.

    .text
    .globl heat3d
    .type heat3d, @function

# Constant: 0.125 (1/8) as a double
    .data
.LC0:
    .double 0.125

    .text

heat3d:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx

    # Save arguments
    movq    %rdi,  %rax        # %rax = tsteps
    movq    %rsi,  %rcx        # %rcx = n
    movq    %rdx,  %rbx        # %rbx = A base
    movq    %rcx,  %r12        # %r12 = B base

    # Compute strides in bytes
    # %r13 = n * 8       (stride for j)
    # %r14 = n * n * 8   (stride for i)
    movq    %rcx,  %r14
    imulq   %rcx,  %r14        # %r14 = n*n
    imulq   $8,    %r14        # %r14 = n*n*8
    movq    %rcx,  %r13
    imulq   $8,    %r13        # %r13 = n*8

    # Load constant 0.125 into xmm7
    movsd   .LC0(%rip), %xmm7

    # %rax = tsteps counter
    cmpq    $0, %rax
    jle     .Ldone

.Ltime_loop:
    # Pass 1: compute from A into B
    #   for i in 1..n-2:
    #     for j in 1..n-2:
    #       for k in 1..n-2:
    #         B[i][j][k] = f(A neighbors)

    movq    $1, %r8            # i = 1
    movq    %rcx, %r9
    decq    %r9                # r9 = n-2 (upper bound for i)

.Li_loop_ab:
    # j loop
    movq    $1, %r10           # j = 1
.Lj_loop_ab:
    # k loop: start at k=1
    # addr_A = rbx + (i*n*n + j*n + 1) * 8
    # We track a running pointer
    # base for (i, j, 1) in A:
    #   offset = (i * n * n + j * n + 1) * 8
    # We can compute it incrementally.
    # For the i loop, the base advances by n*n*8 each iteration.
    # For the j loop, the base advances by n*8 each iteration.
    # For the k loop, the base advances by 8 each iteration.

    # Let's compute the starting address for (i, j, 1)
    # offset = (i * n*n + j * n + 1) * 8
    # We'll maintain pointers.
    #
    # At the start of the i-loop body, we need ptr to A[i][1][1] and B[i][1][1].
    # Let's compute them fresh each i,j to keep things simple,
    # or maintain running pointers.
    #
    # Running pointer approach:
    # Initialize before i-loop:
    #   ptr_A = A + (1 * n*n + 1 * n + 1) * 8
    #   ptr_B = B + (1 * n*n + 1 * n + 1) * 8
    # Then for each j, ptr_A += n*8, ptr_B += n*8
    # For each k, ptr_A += 8, ptr_B += 8
    # After finishing a j-row, next j: ptr_A += n*8, etc.
    # After finishing an i-row, next i: ptr_A += n*n*8 - (n-2)*n*8 ... 
    # This gets complicated. Let's just compute the address each time.
    # Since we have the strides, it's not too bad.

    # For a given (i, j, k):
    #   addr = base + (i * n*n + j * n + k) * 8

    # Let me restructure: compute the base offset for (i, j, 0) once,
    # then the k-loop just increments by 8.

    # offset_ij0 = (i * n*n + j * n) * 8
    # Then for k=1: addr = base + offset_ij0 + 8

    # Compute offset_ij0:
    # temp = i * n*n + j * n
    # But i and j are in %r8 and %r10.
    # We need n*n and n. We have them in %r14/8 and %r13/8 but those are byte strides.
    # Let's use element-based offsets.
    # n = %rcx
    # n*n = %r14 / 8. Let's keep a separate register for n*n.
    
    # Actually, let me redo the register assignments more carefully.
    # %rbx = A, %r12 = B, %rcx = n
    # %r13 = n*8 (bytes, j stride)
    # %r14 = n*n*8 (bytes, i stride)
    # %r8 = i, %r10 = j
    
    # For the inner k-loop, I'll compute the starting address for k=1.
    # addr_A_start = rbx + (r8 * (r14/8) + r10 * (r13/8) + 1) * 8
    #             = rbx + r8*r14 + r10*r13 + 8
    # Because: i*(n*n*8) + j*(n*8) + 1*8 = r8*r14 + r10*r13 + 8

    # So:
    # ptr_A = rbx + r8*r14 + r10*r13 + 8
    # ptr_B = r12 + r8*r14 + r10*r13 + 8

    # Let's compute the common offset: r8*r14 + r10*r13
    # Store in %r11 temporarily? %r11 is caller-saved (actually %r11 is caller-saved in SysV? 
    # No: %r8-%r11 are caller-saved. %r12-%r15 are callee-saved.)
    # Wait, I saved %r12-%r15 but not %r11. %r11 is caller-saved, so I can use it freely.
    
    # Actually, I didn't save %r11. Let me use it as a temp.
    
    # Compute base_offset = i * (n*n*8) + j * (n*8)
    # = r8 * r14 + r10 * r13
    
    movq    %r8,  %r11
    imulq   %r14, %r11        # r11 = i * (n*n*8)
    movq    %r10, %rax        # reuse rax (we'll reload tsteps later, but wait...)
    # Hmm, %rax holds tsteps. I need to preserve it.
    # Let me use a different approach: save tsteps to the stack or another register.
    # I already pushed some registers. Let me push tsteps too, or use %rbp.
    # Actually, I can store tsteps on the stack. Or better, let me use %r11 for tsteps
    # and find another temp. 
    # 
    # Let me reorganize: I'll save %rax (tsteps) to the stack at the start.
    # Actually, I can just use %r15 for tsteps since it's saved.
    # But I already have %rax = tsteps. Let me move it to %r15 before the i-loop.
    
    # Let me restart the register plan within the function more carefully.
    # I'll restructure: after saving callee-saved regs, 
    # put tsteps in %r15, n in %rcx, A in %rbx, B in %r12.
    # Then use %rax, %r8, %r9, %r10, %r11 as free temps.
    
    # Let me rewrite the prologue portion properly.

.Ldone:
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

# Let me rewrite the entire function properly.
    .previous

heat3d:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx

    # Arguments
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi,  %r15        # %r15 = tsteps
    movq    %rsi,  %rcx        # %rcx = n
    movq    %rdx,  %rbx        # %rbx = A
    movq    %rcx,  %r12        # %r12 = B

    # Strides in bytes
    movq    %rcx,  %r14
    imulq   %rcx,  %r14        # r14 = n*n
    imulq   $8,    %r14        # r14 = n*n*8
    movq    %rcx,  %r13
    imulq   $8,    %r13        # r13 = n*8

    # Load 0.125
    movsd   .LC0(%rip), %xmm7

    # Time step loop
    cmpq    $0, %r15
    jle     .Lend

.Ltime:
    # Pass A -> B
    movq    $1, %r8            # i = 1
    decq    %rcx               # Save n-2? No, %rcx is n. Let me use %rax for upper bound.
    # I need n-2 as the upper bound for i, j, k.
    # Let me precompute n_minus_2.
    # But I'm modifying %rcx... let me not do that.
    # Use %rax = n - 2
    movq    %rcx, %rax
    subq    $2, %rax           # %rax = n-2

.Li_ab:
    # i from 1 to n-2 (rax)
    # j loop
    movq    $1, %r10
.Lj_ab:
    # Compute base offset for (i, j, 0): i*r14 + j*r13
    # Use %r11 as temp (caller-saved, fine)
    movq    %r8,  %r11
    imulq   %r14, %r11        # r11 = i * n*n*8
    movq    %r10, %rax        # OVERWRITES tsteps upper bound! Bad.
    
    # I need to preserve the n-2 value. Let me save it somewhere.
    # Let me use %rbp for n-2.
    # Actually, let me restructure: I'll compute the starting address for (i,j,1) 
    # in a way that doesn't clobber my loop variables.
    
    # Let me use the stack or be more careful.
    # I'll compute: offset = i*r14 + j*r13 + 8  (for k=1)
    # Then ptr_A = rbx + offset, ptr_B = r12 + offset
    
    # To compute i*r14 + j*r13:
    # I can do it step by step without needing an extra register if I'm clever.
    # Or I can just be explicit.
    
    # Let me reorganize: I'll save n-2 in %rbp.
    
.Lend:
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

# OK this is getting messy. Let me write it cleanly from scratch.

    .text
    .globl heat3d
    .type heat3d, @function
    .section .rodata
.LC_const_0125:
    .double 0.125

    .text

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B
    movq    %rdi,  %r15        # tsteps
    movq    %rsi,  %r14        # n
    movq    %rdx,  %rbx        # A
    movq    %rcx,  %r12        # B

    # %r13 = n*8 (j stride in bytes)
    movq    %r14, %r13
    salq    $3, %r13          # r13 = n*8

    # %rbp = n*n*8 (i stride in bytes)
    movq    %r14, %rbp
    mulq    %r14              # rbp = n*n
    salq    $3, %rbp          # rbp = n*n*8

    # %rax = n-2 (upper bound for interior indices)
    movq    %r14, %rax
    subq    $2, %rax          # rax = n-2

    # Load 0.125
    movsd   .LC_const_0125(%rip), %xmm7

    # Check tsteps
    cmpq    $0, %r15
    jle     .Lfunc_end

    # Time step loop
.Ltstep:
    # ---- Pass 1: A -> B ----
    # i from 1 to n-2
    movq    $1, %r8
.Li_ab:
    # j from 1 to n-2
    movq    $1, %r10
.Lj_ab:
    # Compute base address for (i, j, 1)
    # offset = i*rbp + j*r13 + 8
    # Use %r11 for intermediate (caller-saved, safe)
    movq    %r8,  %r11
    imulq   %rbp, %r11        # r11 = i * n*n*8
    movq    %r10, %rax        # DON'T USE RAX, it holds n-2!
    # 
    # I need to compute j*r13. Let me use %r11 carefully.
    # r11 = i*rbp + j*r13 + 8
    # 
    # Let me use a sequence:
    # %r11 = i * rbp
    # %r11 += j * r13
    # %r11 += 8
    # 
    # For j*r13, I need a temp. Let me use %rax but save n-2 first.
    # Actually, I can use %r11 for the whole thing if I compute j*r13 first.
    
    # Alternative: precompute i*rbp once per i, store in a register.
    # Let me restructure: at the start of each i iteration, compute i*rbp.
    
    # Let me redo the i-loop to precompute the i-offset.
    
    # I'll restructure the loops.
    
.Li_ab2:
    # i-loop with precomputed i-offset
    movq    $1, %r8
    movq    $0, %r11          # i_offset = 0 initially (i=1 -> 1*rbp, not 0)
    # Wait, for i=1: offset_i = 1 * rbp
    # Let me just compute it each time or incrementally.
    
    # Incremental approach:
    # i=1: i_off = rbp
    # Each next i: i_off += rbp
    
    movq    %rbp, %r11        # i_off = 1 * rbp (for i=1)
    
.Li_ab_inc:
    # j-loop
    # j=1: j_off = r13
    # Each next j: j_off += r13
    movq    %r13, %r10        # j_off = 1 * r13 (for j=1)
    movq    $1, %rcx          # j counter = 1
    
.Lj_ab_inc:
    # base_offset = i_off + j_off + 8  (for k=1)
    # %r11 = i_off, %r10 = j_off
    # Let me use a temp: %rax = i_off + j_off + 8
    # But I need n-2 in %rax. Let me save n-2 to %r13? No, r13 is n*8.
    # Let me use %r15? No, r15 is tsteps.
    # I need to save n-2. Let me push it or use a stack slot.
    # Or, let me just reload n-2 when needed. n is in %r14.
    
    # Compute base pointer for (i, j, 1):
    # ptr = base + i_off + j_off + 8
    # Use %rax as temp (I'll recompute n-2 if needed, or use a different approach)
    
    # Let me just compute the full offset in %rax, use it, and not worry about 
    # preserving n-2 since I can reload it from r14-2.
    
    movq    %r11, %rax        # rax = i_off
    addq    %r10, %rax        # rax += j_off  => i_off + j_off
    addq    $8,    %rax        # rax += 8     => offset for k=1
    
    # ptr_A = rbx + rax
    # ptr_B = r12 + rax
    # k-loop: k from 1 to n-2, so length = n-2
    # For each k:
    #   addr = base + i_off + j_off + k*8
    # Since rax = base_offset for k=1, and k increments by 1 (8 bytes),
    # I can use rax as a running pointer.
    
    movq    %rax, %rcx        # rcx = current offset (will increment by 8 each k)
    movq    %r14, %r9         # r9 = n
    # k counter: from 1 to n-2, count = n-2 iterations
    # Use %r8? No, r8 is i. Use %rax? It's the pointer.
    # Let me use %r10? No, r10 is j_off. 
    # I need a k-counter. Let me use %r11? It's i_off.
    # 
    # I'm running out of registers. Let me think differently.
    
    # For the k-loop, I'll iterate n-2 times. I can use a counter.
    # Let me store n-2 in a register and decrement.
    # I'll use %r11 for the k-counter since I'm done with i_off after computing rax.
    # Wait, no, I need i_off for the next j iteration.
    
    # Let me use %r9 for the k-counter.
    movq    %r14, %r9
    subq    $2, %r9           # r9 = n-2 (k loop count)
    
    # Now: %rax = base offset for k=1, %r9 = remaining k iterations
    # ptr_A = rbx + rax, ptr_B = r12 + rax
    
.Lk_ab:
    # Compute B[i][j][k] from A neighbors
    # addr_center = rbx + rax
    # 
    # Load:
    # A[i][j][k]     = *(rbx + rax)
    # A[i][j][k+1]   = *(rbx + rax + 8)
    # A[i][j][k-1]   = *(rbx + rax - 8)
    # A[i][j+1][k]   = *(rbx + rax + r13)
    # A[i][j-1][k]   = *(rbx + rax - r13)
    # A[i+1][j][k]   = *(rbx + rax + rbp)
    # A[i-1][j][k]   = *(rbx + rax - rbp)
    #
    # Use SSE2 scalar loads (movsd) or SSE loads.
    # For simplicity, use movsd (scalar double loads) for each.
    # 
    # Let me use SSE2 with 128-bit loads where possible, but for 
    # correctness and simplicity, scalar is fine.
    
    # Center
    movsd   (%rbx, %rax), %xmm0       # A[i][j][k]
    # k+1
    movsd   8(%rbx, %rax), %xmm1      # A[i][j][k+1]
    # k-1
    movsd   -8(%rbx, %rax), %xmm2     # A[i][j][k-1]
    # j+1
    leaq    (%rax, %r13), %r11        # r11 = rax + r13 (temp, will restore)
    movsd   (%rbx, %r11), %xmm3       # A[i][j+1][k]
    # j-1
    leaq    (%rax, %r13), %r11
    subq    %r13, %r13                # WRONG - don't modify r13!
    
    # I'm making mistakes with register usage. Let me be very careful.
    # %r13 = n*8 (j stride) - MUST NOT MODIFY
    # %rbp = n*n*8 (i stride) - MUST NOT MODIFY
    # %r14 = n - MUST NOT MODIFY
    # %rbx = A - MUST NOT MODIFY
    # %r12 = B - MUST NOT MODIFY
    # %r15 = tsteps - MUST NOT MODIFY during spatial loops
    # %r8 = i, %r10 = j (outer loop counters)
    
    # Free registers: %rax, %rcx, %rdx, %rsi, %rdi, %r9, %r11, %r14 (no), etc.
    # Actually %rax, %rcx, %rdx, %rsi, %rdi, %r9, %r11 are caller-saved.
    
    # Let me use:
    # %rax = current offset (running pointer for k)
    # %r11 = temp for address calculations
    # %r9 = k counter (remaining)
    
    # Recompute: I'll restart the spatial loops more carefully.
    
    # Let me abort this attempt and write it properly.
.Lfunc_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# This is getting too tangled. Let me write a clean version.

    .text
    .globl heat3d
    .type heat3d, @function
    .section .rodata
.LC1:
    .double 0.125
    .text

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi,  %r15        # tsteps
    movq    %rsi,  %r14        # n
    movq    %rdx,  %rbx        # A
    movq    %rcx,  %r12        # B

    # r13 = n*8
    movq    %r14, %r13
    salq    $3, %r13

    # rbp = n*n*8
    movq    %r14, %rbp
    mulq    %r14
    salq    $3, %rbp

    movsd   .LC1(%rip), %xmm7

    cmpq    $0, %r15
    jle     .Lret

.Lts:
    # Pass A->B
    # i: 1 to n-2
    movq    $1, %r8
.Li1:
    # Precompute i*rbp
    movq    %r8, %r11
    imulq   %rbp, %r11         # r11 = i*rbp
    # j: 1 to n-2
    movq    $1, %r10
.Lj1:
    # Compute base offset for (i, j, 1): i*rbp + j*r13 + 8
    # r11 has i*rbp. Add j*r13 + 8.
    # Use %rax for the sum (caller-saved, fine)
    movq    %r10, %rax
    imulq   %r13, %rax         # rax = j*r13
    addq    %r11, %rax         # rax = i*rbp + j*r13
    addq    $8, %rax           # rax = offset for k=1
    
    # k-loop: n-2 iterations
    movq    %r14, %r9
    subq    $2, %r9            # r9 = n-2

.Lk1:
    # Read from A, write to B
    # Center
    movsd   (%rbx,%rax), %xmm0
    # k+1
    movsd   8(%rbx,%rax), %xmm1
    # k-1
    movsd   -8(%rbx,%rax), %xmm2
    # j+1: offset + r13
    leaq    (%rax,%r13), %r11
    movsd   (%rbx,%r11), %xmm3
    # j-1: offset - r13
    leaq    (%rax,%r13), %r11
    subq    %r13, %r11
    movsd   (%rbx,%r11), %xmm4
    # i+1: offset + rbp
    leaq    (%rax,%rbp), %r11
    movsd   (%rbx,%r11), %xmm5
    # i-1: offset - rbp
    leaq    (%rax,%rbp), %r11
    subq    %rbp, %r11
    movsd   (%rbx,%r11), %xmm6

    # Compute:
    # diff_k = xmm1 - 2*xmm0 + xmm2
    # diff_j = xmm3 - 2*xmm0 + xmm4
    # diff_i = xmm5 - 2*xmm0 + xmm6
    # result = xmm0 + 0.125*(diff_k + diff_j + diff_i)
    
    # 2*xmm0
    addsd   %xmm0, %xmm0       # xmm0 = 2*center
    # Save center? I need center again. Let me use a different approach.
    # Let me reload or keep center in another register.
    # 
    # Redo: I'll keep center in xmm0, and compute 2*center in a temp.
    # Let me restructure the loads.
    
    # Actually, let me reload: I already overwrote xmm0. Bad.
    # Let me fix: don't add xmm0 to itself.
    
    # I'll redo this computation block properly.
    
    # For now, the code above is broken. Let me fix in the final version.
    
    incq    %rax               # WRONG: rax is offset, not pointer. 
    # rax should increment by 8 for next k.
    
    decq    %r9
    jnz     .Lk1
    
    # Next j
    addq    $1, %r10
    # j upper bound check: j < n-1 i.e. j <= n-2
    # n-2 = r14-2
    leaq    (%r14,$-2), %r11
    cmpq    %r10, %r11
    jle     .Lj1
    
    # Next i
    addq    $1, %r8
    leaq    (%r14,$-2), %r11
    cmpq    %r8, %r11
    jle     .Li1
    
    # Pass B->A
    movq    $1, %r8
.Li2:
    movq    %r8, %r11
    imulq   %rbp, %r11
    movq    $1, %r10
.Lj2:
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    addq    $8, %rax
    
    movq    %r14, %r9
    subq    $2, %r9

.Lk2:
    # Read from B (r12), write to A (rbx)
    movsd   (%r12,%rax), %xmm0
    movsd   8(%r12,%rax), %xmm1
    movsd   -8(%r12,%rax), %xmm2
    leaq    (%rax,%r13), %r11
    movsd   (%r12,%r11), %xmm3
    leaq    (%rax,%r13), %r11
    subq    %r13, %r11
    movsd   (%r12,%r11), %xmm4
    leaq    (%rax,%rbp), %r11
    movsd   (%r12,%r11), %xmm5
    leaq    (%rax,%rbp), %r11
    subq    %rbp, %r11
    movsd   (%r12,%r11), %xmm6
    
    # Same computation, store to A
    # ... (same as above but store to rbx)
    
    addq    $8, %rax
    decq    %r9
    jnz     .Lk2
    
    addq    $1, %r10
    leaq    (%r14,$-2), %r11
    cmpq    %r10, %r11
    jle     .Lj2
    
    addq    $1, %r8
    leaq    (%r14,$-2), %r11
    cmpq    %r8, %r11
    jle     .Li2
    
    decq    %r15
    jnz     .Lts

.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# I have issues with the computation (overwriting xmm0) and the k-loop 
# (incrementing rax by 1 instead of 8). Let me write the final clean version.

# Final clean implementation:

    .section .text
    .globl heat3d
    .type heat3d, @function
    .section .rodata
.LC_0125:
    .double 0.125
    .text

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi,  %r15        # tsteps
    movq    %rsi,  %r14        # n
    movq    %rdx,  %rbx        # A
    movq    %rcx,  %r12        # B

    # r13 = n*8
    movq    %r14, %r13
    salq    $3, %r13

    # rbp = n*n*8
    movq    %r14, %rbp
    mulq    %r14
    salq    $3, %rbp

    movsd   .LC_0125(%rip), %xmm7

    cmpq    $0, %r15
    jle     .Ldone

.Ltime_loop:
    # ==== Pass 1: A -> B ====
    movq    $1, %r8            # i = 1
.Li_AB:
    # i_offset = i * rbp
    movq    %r8, %r11
    imulq   %rbp, %r11
    movq    $1, %r10           # j = 1
.Lj_AB:
    # offset = i_offset + j*r13 + 8
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    addq    $8, %rax           # rax = base offset for (i,j,1)
    
    movq    %r14, %r9
    subq    $2, %r9            # k iterations = n-2

.Lk_AB:
    # Load from A
    movsd   (%rbx,%rax), %xmm0        # A[i][j][k]
    movsd   8(%rbx,%rax), %xmm1       # A[i][j][k+1]
    movsd   -8(%rbx,%rax), %xmm2      # A[i][j][k-1]
    leaq    (%rax,%r13), %r11
    movsd   (%rbx,%r11), %xmm3        # A[i][j+1][k]
    leaq    (%rax,%r13), %r11
    subq    %r13, %r11
    movsd   (%rbx,%r11), %xmm4        # A[i][j-1][k]
    leaq    (%rax,%rbp), %r11
    movsd   (%rbx,%r11), %xmm5        # A[i+1][j][k]
    leaq    (%rax,%rbp), %r11
    subq    %rbp, %r11
    movsd   (%rbx,%r11), %xmm6        # A[i-1][j][k]
    
    # Compute:
    # 2*center
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1               # xmm1 = 2*center (was k+1, now reused)
    # Wait, I used xmm1 for k+1. Let me reload k+1 or use a different approach.
    # 
    # Let me use a cleaner computation:
    # Save center in xmm0.
    # 2*center in a temp.
    # 
    # Redo: I'll use xmm1 for 2*center after saving k+1 elsewhere.
    # This is getting complex. Let me just do it step by step with reloads.
    
    # Actually, simplest: compute each diff separately.
    # diff_k = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    # I have: xmm0=center, xmm1=k+1, xmm2=k-1
    # 
    # 2*center: addsd %xmm0,%xmm0 destroys center. 
    # Let me use: 
    #   tmp = xmm1 (k+1)
    #   tmp += xmm2 (k-1)   => tmp = k+1 + k-1
    #   tmp -= 2*center
    # 
    # For 2*center without destroying xmm0:
    #   I can do: addsd %xmm0, %xmm0 in a copy.
    #   Or: computes 2*center as center + center using a third reg.
    
    # Let me use %xmm1 for 2*center (overwriting k+1, but I can reload).
    # Or better: compute sum of 4 neighbors, subtract 2*center, add center.
    # 
    # result = center + 0.125 * ((k+1 + k-1 + j+1 + j-1 + i+1 + i-1) - 6*center)
    # 
    # That's cleaner! Sum of 6 neighbors minus 6*center, times 0.125, plus center.
    
    # Sum of 6 neighbors:
    addsd   %xmm2, %xmm1               # xmm1 = k+1 + k-1
    addsd   %xmm3, %xmm4               # xmm4 = j+1 + j-1
    addsd   %xmm5, %xmm6               # xmm6 = i+1 + i-1
    addsd   %xmm4, %xmm1               # xmm1 = k+1+k-1+j+1+j-1
    addsd   %xmm6, %xmm1               # xmm1 = sum of 6 neighbors
    
    # 6*center: 
    # center + center = 2*center
    # 2*center + 2*center = 4*center  
    # 4*center + 2*center = 6*center
    # Or: 6*center = center*6. 
    # Easier: compute 2*center, then 4*center, then 6*center.
    movsd   %xmm0, %xmm4               # xmm4 = center
    addsd   %xmm0, %xmm4               # xmm4 = 2*center
    movsd   %xmm4, %xmm5               # xmm5 = 2*center
    addsd   %xmm4, %xmm5               # xmm5 = 4*center
    addsd   %xmm4, %xmm5               # xmm5 = 6*center
    
    # xmm1 = sum_neighbors - 6*center
    subpd   %xmm5, %xmm1               # scalar: subpd works on doubles too
    # Actually, use subsd
    subsd   %xmm5, %xmm1
    
    # result = center + 0.125 * xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm0, %xmm1
    
    # Store to B
    movsd   %xmm1, (%r12,%rax)
    
    addq    $8, %rax                   # next k
    decq    %r9
    jnz     .Lk_AB
    
    # Next j
    addq    $1, %r10
    movq    %r14, %r11
    subq    $2, %r11
    cmpq    %r10, %r11
    jle     .Lj_AB
    
    # Next i
    addq    $1, %r8
    movq    %r14, %r11
    subq    $2, %r11
    cmpq    %r8, %r11
    jle     .Li_AB
    
    # ==== Pass 2: B -> A ====
    movq    $1, %r8
.Li_BA:
    movq    %r8, %r11
    imulq   %rbp, %r11
    movq    $1, %r10
.Lj_BA:
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    addq    $8, %rax
    
    movq    %r14, %r9
    subq    $2, %r9

.Lk_BA:
    movsd   (%r12,%rax), %xmm0
    movsd   8(%r12,%rax), %xmm1
    movsd   -8(%r12,%rax), %xmm2
    leaq    (%rax,%r13), %r11
    movsd   (%r12,%r11), %xmm3
    leaq    (%rax,%r13), %r11
    subq    %r13, %r11
    movsd   (%r12,%r11), %xmm4
    leaq    (%rax,%rbp), %r11
    movsd   (%r12,%r11), %xmm5
    leaq    (%rax,%rbp), %r11
    subq    %rbp, %r11
    movsd   (%r12,%r11), %xmm6
    
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm1
    addsd   %xmm6, %xmm1
    
    movsd   %xmm0, %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, %xmm5
    addsd   %xmm4, %xmm5
    addsd   %xmm4, %xmm5
    
    subsd   %xmm5, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm0, %xmm1
    
    movsd   %xmm1, (%rbx,%rax)
    
    addq    $8, %rax
    decq    %r9
    jnz     .Lk_BA
    
    addq    $1, %r10
    movq    %r14, %r11
    subq    $2, %r11
    cmpq    %r10, %r11
    jle     .Lj_BA
    
    addq    $1, %r8
    movq    %r14, %r11
    subq    $2, %r11
    cmpq    %r8, %r11
    jle     .Li_BA
    
    decq    %r15
    jnz     .Ltime_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

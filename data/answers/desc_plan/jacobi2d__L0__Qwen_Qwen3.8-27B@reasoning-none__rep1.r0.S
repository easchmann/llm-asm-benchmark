# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# void jacobi2d(long tsteps, long n, double *A, double *B)

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# We need a constant 0.2, 0.2 in memory for loading into XMM register
    .align 8
    .section .rodata
L_const_02:
    .long 0x3FC999999999999A  # This is actually a double: 0.2
    # Wait, .long is 4 bytes. We need a double.
    # Let's use .double or just two .words?
    # 0.2 in IEEE 754 double precision:
    # 0x3FC999999999999A
    # We need to store this as an 8-byte value.
    # Let's define it properly.
    # Actually, I can just use .double 0.2
    # But assemblers might not like that in .rodata without explicit size.
    # Let's use two .double values to ensure 16-byte alignment and content for movapd/movupd.
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A

    .section .text

jacobi2d:
    # Push callee-saved registers: rbx, rbp, r12, r13, r14, r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    # %rdi = tsteps -> %r12
    # %rsi = n      -> %r14 (using r14 for n temporarily? No, plan said r15 for n-1. Let's store n in r14)
    # %rdx = A      -> %rbx
    # %rcx = B      -> %rbp

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %rbp          # rbp = B

    # Load 0.2 constant into xmm0 for reuse? 
    # We need it in the inner loop. Let's keep it in a register.
    # But we need to be careful about register pressure.
    # xmm0 will be used for calculation. 
    # Let's load the constant into a dedicated XMM register, say xmm7, 
    # but xmm7 is caller-saved, so we don't need to preserve it across calls,
    # but we must not clobber it if we need it later? No, we can use any XMM register.
    # However, we need to load it once.
    movupd  (%rip + L_const_02), %xmm7   # xmm7 = [0.2, 0.2]

    # Calculate n - 1 and store in r15
    decq    %r14                  # r14 = n - 1 (this is the loop bound for i and j: i < n-1)
    # Wait, the loop is i < n - 1.
    # If n=3, i < 2, so i=1. 
    # If we set r15 = n - 1, then we compare i < r15.
    movq    %r14, %r15            # r15 = n - 1

    # Check if tsteps <= 0 (though spec says tsteps >= 1, good to be safe)
    testq   %r12, %r12
    jle     L_epilogue

    # Outer Loop: t = 0; t < tsteps; t++
L_time_loop:
    # Pass 1: Update B from A
    # i = 1; i < n - 1; i++
    # r13 = i
    movq    $1, %r13              # i = 1
    # r15 = n - 1 (bound)

L_row_loop_AB:
    # Check if i < r15
    cmpq    %r15, %r13
    jge     L_row_done_AB         # If i >= n-1, exit row loop

    # Calculate pointers for row i, i-1, i+1 in A
    # row_offset = i * n * 8
    # We have i in r13, n in ... wait, we decremented r14 to n-1.
    # We need original n for stride.
    # Let's save original n in a register. 
    # I used r14 for n, then did decq. So r14 is now n-1.
    # I need n for the stride (n*8).
    # Let's use rax for temporary calculations or store n somewhere else.
    # Let's just use rax to hold n.
    # Actually, I can compute the stride offset incrementally or store n in a reg.
    # Let's push n onto stack? No, let's use rax.
    # Wait, I can just reload n from... nowhere.
    # Let's save original n in r11? No, r11 is caller saved.
    # Let's just use rax to hold 'n' during the inner loops?
    # Or better: store n in a register that we save? 
    # I have rbx, rbp, r12, r13, r14, r15 used.
    # r12=tsteps, r14=n-1, r15=n-1, r13=i.
    # I need 'n' for stride.
    # Let's just add 1 to r14 to get n when needed? 
    # stride = (r14 + 1) * 8.
    # Or let's just keep 'n' in a register. 
    # I'll use %rax for 'n' since it's caller saved and I can reload it if needed, 
    # but I don't have it saved.
    # Let's save 'n' in %r11? No, not callee saved.
    # Let's just compute it each time or store it.
    # Actually, I can just use %r14 + 1.
    
    # Let's compute the byte offset for row i.
    # offset = i * n * 8
    # i is in r13.
    # n is in r14 + 1.
    # Let's use imulq?
    # Or we can do:
    # lea?
    # Let's just do:
    # rax = i * n * 8
    # imulq %r14, %r13, %rax  # rax = i * (n-1) ... no.
    
    # Let's store 'n' in %r11 for the duration of the function? 
    # No, r11 is caller-saved, so I can use it freely as long as I don't expect it to be preserved across function calls (which there are none).
    # But wait, I didn't save r11. That's fine, I can overwrite it.
    # Let's move n-1+1 to r11.
    leaq    1(%r14), %r11        # r11 = n

    # Now r11 = n.
    # r13 = i.
    # Calculate row offset in bytes: i * n * 8
    # imulq $8, %r13, %rax  -> rax = i*8
    # imulq %r11, %rax      -> rax = i*8*n = i*n*8
    imulq   $8, %r13, %rax
    imulq   %r11, %rax             # rax = i * n * 8

    # Pointers:
    # A_curr = rbx + rax
    # A_prev = rbx + rax - (n*8)
    # A_next = rbx + rax + (n*8)
    # B_curr = rbp + rax

    # Let's pre-calculate n*8 in a register?
    # Let's use r10 for n*8? Caller saved.
    leaq    0(%rbx), %r10          # Temp
    # Actually, let's just compute the pointers.
    # stride_bytes = n * 8
    # We can compute stride_bytes = r11 * 8.
    imulq   $8, %r11, %r10         # r10 = n * 8

    # A_curr = rbx + rax
    # A_prev = rbx + rax - r10
    # A_next = rbx + rax + r10
    # B_curr = rbp + rax

    # Inner Loop: j = 1; j < n - 1; j += 2
    # r13 is i, so we need a different register for j.
    # Let's use %r8 or %r9? Caller saved.
    # Let's use %r9 for j.
    movq    $1, %r9                # j = 1
    # Bound is r15 (n-1).
    # We want to process pairs.
    # Condition: j + 1 < n - 1  =>  j < n - 2
    # Let's compute the bound for the vector loop: j < n - 2.
    # n - 2 = r14 - 1? No, r14 is n-1. So n-2 = r14 - 1.
    # Let's store n-2 in a register, say r10? No, r10 is stride.
    # Let's just check j < r14 - 1?
    # Or simpler: loop while j + 1 < r15.
    # j + 1 < n - 1  =>  j < n - 2.
    
L_col_loop_AB:
    # Check if we can process a pair
    # j < n - 2
    # n - 2 = r14 - 1
    # Let's precompute n_minus_2 in r10? No, r10 is used for stride.
    # Let's use r12? No, r12 is tsteps.
    # Let's use r11? No, r11 is n.
    # Let's just compare j + 1 with r15.
    leaq    1(%r9), %r8            # r8 = j + 1
    cmpq    %r15, %r8              # Compare j+1 with n-1
    jge     L_col_tail_AB          # If j+1 >= n-1, we can't do a full pair (or it's the last one)
    
    # Address calculations for A and B
    # We need pointers to A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j]
    # And similarly for j+1.
    
    # Let's base everything on A_curr (rbx + rax) and B_curr (rbp + rax).
    # Let's load these into registers.
    leaq    (%rbx, %rax, 1), %r10  # Wait, rax is offset. 
    # Actually, rax already holds i*n*8.
    # So A_curr_ptr = rbx + rax
    leaq    (%rbx,%rax), %r10      # r10 = A_curr
    leaq    (%rbp,%rax), %r11      # r11 = B_curr (overwriting n, but we have r11=n? No, r11 was n, now we overwrite it. That's fine as long as we don't need n again in this inner loop. We do need n*8 for next/prev rows. We have r10? No, r10 is A_curr. We have r10=n*8 from before? No, r10 was n*8, then I overwrote it with A_curr. 
    # I need to re-organize registers.
    
    # Regs:
    # rbx = A
    # rbp = B
    # r12 = tsteps
    # r14 = n - 1
    # r15 = n - 1
    # r13 = i
    # rax = i * n * 8 (offset)
    # r10 = n * 8 (stride) -- Wait, I overwrote r10 with leaq.
    # Let's restart register allocation for the inner loop carefully.
    
    # Available callee-saved: rbx, rbp, r12, r13, r14, r15.
    # Available caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    
    # Let's fix the previous setup.
    # In L_row_loop_AB:
    # We calculated rax = i*n*8.
    # We calculated stride = n*8. Let's put stride in r10.
    # Then:
    # A_curr = rbx + rax
    # A_prev = rbx + rax - r10
    # A_next = rbx + rax + r10
    # B_curr = rbp + rax
    
    # Let's re-do the pointer setup inside the row loop properly.
    
    # I will rewrite the logic inside the code block below to be precise.
    
    # Current state in L_col_loop_AB:
    # r9 = j
    # r8 = j+1
    # r15 = n-1
    # rax = i*n*8
    # rbx = A
    # rbp = B
    
    # Let's compute pointers.
    # stride = n*8. We need n. r14 = n-1. So n = r14+1.
    # stride = (r14+1)*8.
    # Let's compute stride in r10.
    leaq    1(%r14), %r10
    imulq   $8, %r10, %r10         # r10 = n * 8
    
    # A_curr = rbx + rax
    # A_prev = rbx + rax - r10
    # A_next = rbx + rax + r10
    # B_curr = rbp + rax
    
    # We need to access:
    # For j:
    #   Center: A[i][j] = A_curr + j*8
    #   Left:   A[i][j-1] = A_curr + (j-1)*8
    #   Right:  A[i][j+1] = A_curr + (j+1)*8
    #   Up:     A[i-1][j] = A_prev + j*8
    #   Down:   A[i+1][j] = A_next + j*8
    #
    # For j+1:
    #   Center: A[i][j+1]
    #   Left:   A[i][j]
    #   Right:  A[i][j+2]
    #   Up:     A[i-1][j+1]
    #   Down:   A[i+1][j+1]
    
    # We can load packed pairs [j, j+1] from:
    #   Center: A[i][j..j+1] -> Address A_curr + j*8
    #   Left:   A[i][j-1..j] -> Address A_curr + (j-1)*8
    #   Right:  A[i][j+1..j+2] -> Address A_curr + (j+1)*8
    #   Up:     A[i-1][j..j+1] -> Address A_prev + j*8
    #   Down:   A[i+1][j..j+1] -> Address A_next + j*8
    
    # Let's compute the base offsets.
    # j_offset = j * 8
    imulq   $8, %r9, %r8           # r8 = j * 8
    
    # A_curr_ptr = rbx + rax
    # A_prev_ptr = rbx + rax - r10
    # A_next_ptr = rbx + rax + r10
    # B_curr_ptr = rbp + rax
    
    # We will use r11 for A_curr_ptr?
    # Let's just use effective addresses in the instructions if possible, 
    # or load pointers into registers.
    
    # Let's use:
    # r11 = A_curr_ptr
    # r12 is tsteps, so we can't use it.
    # Let's use rdx for A_prev_ptr? Caller saved.
    # rsi for A_next_ptr? Caller saved.
    # rdi for B_curr_ptr? Caller saved.
    
    leaq    (%rbx,%rax), %r11      # r11 = A_curr
    leaq    -(%r10)(%rbx,%rax), %rdx  # rdx = A_prev
    leaq    (%r10)(%rbx,%rax), %rsi   # rsi = A_next
    leaq    (%rbp,%rax), %rdi        # rdi = B_curr
    
    # Now we have:
    # r11 = A_curr
    # rdx = A_prev
    # rsi = A_next
    # rdi = B_curr
    # r8 = j*8
    
    # Load packed doubles
    # xmm0: Center [A[j], A[j+1]]
    movupd  (%r11,%r8), %xmm0
    # xmm1: Left [A[j-1], A[j]]
    # Address: A_curr + (j-1)*8 = r11 + r8 - 8
    movupd  -8(%r11,%r8), %xmm1
    # xmm2: Right [A[j+1], A[j+2]]
    # Address: A_curr + (j+1)*8 = r11 + r8 + 8
    movupd  8(%r11,%r8), %xmm2
    # xmm3: Up [A_prev[j], A_prev[j+1]]
    # Address: A_prev + j*8 = rdx + r8
    movupd  (%rdx,%r8), %xmm3
    # xmm4: Down [A_next[j], A_next[j+1]]
    # Address: A_next + j*8 = rsi + r8
    movupd  (%rsi,%r8), %xmm4
    
    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    
    # Multiply by 0.2
    mulpd   %xmm7, %xmm0
    
    # Store to B_curr + j*8
    movupd  %xmm0, (%rdi,%r8)
    
    # Increment j by 2
    addq    $2, %r9
    
    # Loop back to check if we can do another pair
    jmp     L_col_loop_AB

L_col_tail_AB:
    # If we got here, it means j+1 >= n-1, so j is the last interior column (j = n-2).
    # We need to handle this single element scalarly.
    # Check if j < n-1 (i.e., j == n-2).
    cmpq    %r15, %r9
    jge     L_row_increment_AB     # If j >= n-1, we are done with this row.
    
    # Compute scalar value for B[i][j]
    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    # Addresses:
    # A_curr = r11
    # A_prev = rdx
    # A_next = rsi
    # j_offset = j*8. We need to calculate this.
    imulq   $8, %r9, %r8           # r8 = j*8
    
    # Load scalar doubles
    # A[i][j]
    movsd   (%r11,%r8), %xmm0
    # A[i][j-1]
    addsd   -8(%r11,%r8), %xmm0
    # A[i][j+1]
    addsd   8(%r11,%r8), %xmm0
    # A[i-1][j]
    addsd   (%rdx,%r8), %xmm0
    # A[i+1][j]
    addsd   (%rsi,%r8), %xmm0
    
    # Multiply by 0.2
    # xmm7 contains [0.2, 0.2]. We can use mulsd with xmm7.
    mulsd   %xmm7, %xmm0
    
    # Store to B[i][j]
    movsd   %xmm0, (%rdi,%r8)
    
L_row_increment_AB:
    # i++
    incq    %r13
    jmp     L_row_loop_AB

L_row_done_AB:
    # Pass 2: Update A from B
    # Swap roles: A becomes destination, B becomes source.
    # So now:
    # Source matrix: B (rbp)
    # Destination matrix: A (rbx)
    # 
    # i = 1; i < n - 1; i++
    movq    $1, %r13

L_row_loop_BA:
    cmpq    %r15, %r13
    jge     L_time_loop_increment  # If i >= n-1, exit to time loop increment

    # Pointers for row i in B (source) and A (dest)
    # rax = i * n * 8
    imulq   $8, %r13, %rax
    # We need n*8 for stride.
    leaq    1(%r14), %r10
    imulq   $8, %r10, %r10         # r10 = n * 8
    
    # B_curr = rbp + rax (Source current)
    # B_prev = rbp + rax - r10 (Source prev)
    # B_next = rbp + rax + r10 (Source next)
    # A_curr = rbx + rax (Dest current)
    
    leaq    (%rbp,%rax), %r11      # r11 = B_curr (Source)
    leaq    -(%r10)(%rbp,%rax), %rdx  # rdx = B_prev
    leaq    (%r10)(%rbp,%rax), %rsi   # rsi = B_next
    leaq    (%rbx,%rax), %rdi        # rdi = A_curr (Dest)
    
    # Inner Loop: j = 1; j < n - 1; j += 2
    movq    $1, %r9

L_col_loop_BA:
    leaq    1(%r9), %r8
    cmpq    %r15, %r8
    jge     L_col_tail_BA
    
    # j_offset = j*8
    imulq   $8, %r9, %r8
    
    # Load from B (Source) into XMM registers
    # Same pattern as before, but using r11 (B_curr), rdx (B_prev), rsi (B_next)
    movupd  (%r11,%r8), %xmm0      # Center
    movupd  -8(%r11,%r8), %xmm1    # Left
    movupd  8(%r11,%r8), %xmm2     # Right
    movupd  (%rdx,%r8), %xmm3      # Up
    movupd  (%rsi,%r8), %xmm4      # Down
    
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    
    mulpd   %xmm7, %xmm0
    
    # Store to A (Dest)
    movupd  %xmm0, (%rdi,%r8)
    
    addq    $2, %r9
    jmp     L_col_loop_BA

L_col_tail_BA:
    cmpq    %r15, %r9
    jge     L_row_increment_BA
    
    imulq   $8, %r9, %r8
    
    movsd   (%r11,%r8), %xmm0      # B[i][j]
    addsd   -8(%r11,%r8), %xmm0    # B[i][j-1]
    addsd   8(%r11,%r8), %xmm0     # B[i][j+1]
    addsd   (%rdx,%r8), %xmm0      # B[i-1][j]
    addsd   (%rsi,%r8), %xmm0      # B[i+1][j]
    
    mulsd   %xmm7, %xmm0
    
    movsd   %xmm0, (%rdi,%r8)      # Store to A[i][j]

L_row_increment_BA:
    incq    %r13
    jmp     L_row_loop_BA

L_time_loop_increment:
    # t++
    incq    %r12
    # Check t < tsteps
    cmpq    %r12, %r12  # No, compare t with tsteps?
    # r12 is t? No, r12 is tsteps.
    # Wait, I used r12 for tsteps in the prologue: movq %rdi, %r12.
    # But in the loop, I need a counter.
    # I didn't have a separate register for t!
    # I reused r12 for tsteps, but I need to count t.
    # Let's fix this.
    # I need a register for t.
    # I have r12 = tsteps.
    # I can use r8, r9, r10, r11, r13, r14, r15...
    # r13, r14, r15, rbx, rbp are callee saved.
    # r12 is callee saved and holds tsteps.
    # I need a new register for t.
    # Let's use r11? No, r11 is used in inner loops but is caller saved.
    # I can use r11 for t? 
    # But I used r11 for pointers in inner loops.
    # I can save t in a stack slot? Or use another caller saved reg.
    # Let's use rsi? No, rsi is used for pointers.
    # Let's just reload t from a register.
    # Actually, I can just decrement tsteps in r12 and loop while > 0.
    # That saves me a separate counter register!
    
    # Let's change the loop structure.
    # Instead of t from 0 to tsteps-1, 
    # Let's do:
    # While r12 > 0:
    #   ... body ...
    #   r12--
    
    # I already entered the loop with r12 = tsteps.
    # At L_time_loop_increment, I just need to decrement r12 and check if it's > 0.
    # But wait, I jumped here after finishing the body.
    # So:
    decq    %r12
    cmpq    $0, %r12
    jg      L_time_loop
    
L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d

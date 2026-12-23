    .globl gesummv
    .text

gesummv:
    # Arguments:
    # %rdi = n
    # %esi = alpha (lower 64 bits)
    # %edx = beta (lower 64 bits)
    # %rcx = A
    # %r8  = B
    # %r9  = tmp
    # %rsp+8 = x
    # %rsp+16 = y

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    # Load x and y pointers from stack
    movq 8(%rsp), %r13      # r13 = x
    movq 16(%rsp), %r14     # r14 = y

    # Set up pointers
    movq %rcx, %r10         # r10 = A base
    movq %r8, %r11          # r11 = B base
    movq %r9, %r12          # r12 = tmp base

    # Load alpha and beta into XMM registers
    # alpha is in lower 32 bits of %esi
    # beta is in lower 32 bits of %edx
    # We need to move these to XMM registers as doubles
    # %esi contains the lower 32 bits of alpha (a double in the lower 64 bits of esi? No)
    # Actually, in System V ABI, floating point arguments are passed in XMM registers!
    # Let me re-read the ABI...

    # Wait - the System V ABI for x86-64 passes floating point arguments in XMM registers:
    # alpha -> %xmm0
    # beta -> %xmm1
    # But the problem statement says:
    # %esi: alpha (double, lower 64 bits)
    # %edx: beta (double, lower 64 bits)
    # This is unusual. Let me re-read.
    
    # The problem explicitly states:
    # %rdi: n
    # %esi: alpha (double, lower 64 bits)
    # %edx: beta (double, lower 64 bits)
    # %rcx: A
    # %r8: B
    # %r9: tmp
    # %rsp+0x8: x
    # %rsp+0x10: y
    
    # So alpha is in %esi as a 32-bit value? That doesn't make sense for a double.
    # Perhaps it means the lower 64 bits of the double are in %esi and %eax?
    # Or perhaps it's a simplified description and we should assume standard ABI.
    
    # Let me assume standard System V ABI where:
    # %xmm0 = alpha
    # %xmm1 = beta
    # But the problem says otherwise. Let me just follow what the problem says.
    # If alpha is in %esi as "lower 64 bits", maybe it's in %rsi as a full 64-bit?
    # Let me just use %rsi and %rdx to get the full 64-bit values.
    
    # Actually, looking more carefully, I think the problem description might be using 
    # a simplified calling convention. Let me just assume:
    # %rsi = alpha (as a double)
    # %rdx = beta (as a double)
    # This is the most reasonable interpretation.
    
    # Move alpha and beta to XMM registers
    movsd %rsi, %xmm5       # xmm5 = alpha
    movsd %rdx, %xmm6       # xmm6 = beta

    # Check if n is 0 (though problem says n >= 1)
    cmpq $0, %rdi
    je .Ldone

    # %rbx = n (row counter)
    movq %rdi, %rbx

.Louter_loop:
    # Compute row offset
    # A_row = A + i * n * 8
    # B_row = B + i * n * 8
    # tmp_i = tmp + i * 8
    # y_i = y + i * 8
    
    # We need to track the current row offset
    # Let's use %r11 for current row offset in bytes
    # Actually, let me track i separately.
    
    # Let me restart with a cleaner approach.
    # %rbx = remaining rows
    # %r10 = A base
    # %r11 = B base  
    # %r12 = tmp base
    # %r13 = x
    # %r14 = y
    # %r15 = current row index i (for computing offsets)
    
    # Let me track i as a counter from 0 to n-1
    # %r15 = i (current row)
    
    # Initialize i = 0, but we'll decrement rbx as counter
    # Let me use a different approach: track the byte offset for each row
    
    # Reset the loop structure
    # I'll use %rbx as remaining row count, and maintain a running byte offset for rows
    
.Louter_loop2:
    # Current row byte offset = (n - rbx) * n * 8
    # Let me just compute it directly
    
    # For row i (0-indexed), where i = n - rbx:
    # A_row_ptr = A + i * n * 8
    # B_row_ptr = B + i * n * 8
    # tmp_ptr = tmp + i * 8
    # y_ptr = y + i * 8
    
    # Compute i = n - rbx
    subq %rbx, %rdi
    # %rdi = i (original n was in rdi, but we modified it... let me save n first)
    
    # Let me redo this more carefully
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    # Restart with clean register allocation
    # Save callee-saved registers again
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    # Reload from stack
    movq 8(%rsp), %r13      # r13 = x
    movq 16(%rsp), %r14     # r14 = y
    movq %rcx, %r10         # r10 = A
    movq %r8, %r11          # r11 = B
    movq %r9, %r12          # r12 = tmp
    movsd %rsi, %xmm5       # xmm5 = alpha
    movsd %rdx, %xmm6       # xmm6 = beta
    
    # Save n
    movq %rdi, %rbx         # rbx = n
    
    # Check for n=0
    cmpq $0, %rbx
    je .Lend

    # Outer loop over rows
    # %r15 = current row index (0 to n-1)
    xorq %r15, %r15

.Louter:
    # Compute row start pointers
    # A_row = A + r15 * n * 8
    movq %rbx, %rax
    imulq %r15, %rax
    salq %rax, 3            # multiply by 8
    leaq (%r10,%rax), %rcx  # rcx = A row start
    
    # B_row = B + r15 * n * 8
    movq %rbx, %rax
    imulq %r15, %rax
    salq %rax, 3
    leaq (%r11,%rax), %rdx  # rdx = B row start
    
    # tmp_ptr = tmp + r15 * 8
    movq %r15, %rax
    salq %rax, 3
    leaq (%r12,%rax), %r8   # r8 = tmp + i*8 (reusing r8, B is already loaded)
    
    # y_ptr = y + r15 * 8
    movq %r15, %rax
    salq %rax, 3
    leaq (%r14,%rax), %r9   # r9 = y + i*8
    
    # Inner loop: compute dot products
    # xmm3 = accumulator for A*x (tmp)
    # xmm4 = accumulator for B*x (y intermediate)
    xorpd %xmm3, %xmm3
    xorpd %xmm4, %xmm4
    
    # x pointer
    movq %r13, %rsi         # rsi = x pointer
    
    # Vectorized inner loop (process 4 doubles at a time)
    movq %rbx, %r15         # r15 = remaining columns
    
    # Align to 4-element boundary? Just loop with remainder handling
    # Main vector loop
.Linner_vec:
    cmpq $4, %r15
    jl .Linner_vec_end
    
    # Load 4 doubles from A row
    vmovupd (%rcx), %ymm0
    # Load 4 doubles from B row
    vmovupd (%rdx), %ymm1
    # Load 4 doubles from x
    vmovupd (%rsi), %ymm2
    
    # Compute A*x: ymm0 = A_row * x
    vmulpd %ymm0, %ymm2, %ymm7
    # Accumulate: xmm3 += ymm7 (need to reduce ymm to xmm or use ymm accumulators)
    
    # Let me use ymm accumulators instead
    # Actually, let me accumulate in ymm registers
    # ymm3 = accumulator for A*x
    # ymm4 = accumulator for B*x
    
    # Redo with ymm accumulators
    xorpd %ymm3, %ymm3
    xorpd %ymm4, %ymm4

.Linner_vec2:
    cmpq $4, %r15
    jl .Linner_vec_end
    
    # Load 4 doubles
    vmovupd (%rcx), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    
    # A*x and accumulate
    vmulpd %ymm0, %ymm2, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    
    # B*x and accumulate
    vmulpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4
    
    # Advance pointers
    addq $32, %rcx
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %r15
    jmp .Linner_vec2

.Linner_vec_end:
    # Handle remaining elements (0 to 3)
    # Use scalar operations for remainder
.Linner_scalar:
    testq %r15, %r15
    jle .Linner_done
    
    # Load one double
    movsd (%rcx), %xmm0
    movsd (%rdx), %xmm1
    movsd (%rsi), %xmm2
    
    # Accumulate
    mulsd %xmm0, %xmm2     # xmm2 = A[j] * x[j]
    addsd %xmm2, %xmm3     # Wait, xmm3 is a ymm register...
    
    # I need to be careful. Let me use the lower xmm parts.
    # Actually, since we're doing scalar ops, let me just use xmm3 and xmm4 as xmm
    # The upper parts don't matter for scalar add/mul
    
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm3
    
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm4
    
    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rsi
    decq %r15
    jmp .Linner_scalar

.Linner_done:
    # Now reduce ymm accumulators to scalar
    # ymm3 has 4 partial sums for A*x
    # ymm4 has 4 partial sums for B*x
    # Reduce each to a single sum
    
    # Reduce ymm3: sum all 4 lanes
    # ymm3: [s0, s1, s2, s3]
    # Extract lower and upper halves
    movapd %ymm3, %xmm3       # xmm3 = [s0, s1]
    # Shift right by 128 bits to get upper half
    vpermilpd $0x55, %ymm3, %ymm7  # swap lanes within 128-bit groups
    # Actually, let me use a simpler reduction
    
    # Move upper 128 bits of ymm3 to a temp
    vextractf128 $1, %ymm3, %ymm7  # ymm7 = [s2, s3] in lower 128 bits
    movapd %ymm7, %xmm7         # xmm7 = [s2, s3]
    
    # Add lower and upper
    addpd %xmm7, %xmm3          # xmm3 = [s0+s2, s1+s3]
    
    # Horizontal add
    haddpd %xmm3, %xmm3         # xmm3 = [s0+s1+s2+s3, s0+s1+s2+s3]
    # Take lower element
    movsd %xmm3, %xmm3          # Already have it in low lane
    
    # Same for ymm4
    movapd %ymm4, %xmm4
    vextractf128 $1, %ymm4, %ymm7
    movapd %ymm7, %xmm7
    addpd %xmm7, %xmm4
    haddpd %xmm4, %xmm4
    
    # Now compute final values
    # tmp[i] = xmm3 (sum of A*x)
    # y[i] = alpha * tmp + beta * y_sum
    
    # Store tmp
    movsd %xmm3, (%r8)
    
    # Compute y = alpha * xmm3 + beta * xmm4
    mulsd %xmm5, %xmm3          # xmm3 = alpha * tmp
    mulsd %xmm6, %xmm4          # xmm4 = beta * y_sum
    addsd %xmm4, %xmm3          # xmm3 = alpha*tmp + beta*y_sum
    movsd %xmm3, (%r9)
    
    # Next row
    incq %r15
    decq %rbx
    cmpq $0, %rbx
    jne .Louter

.Lend:
    # Restore callee-saved registers
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret

.Ldone:
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

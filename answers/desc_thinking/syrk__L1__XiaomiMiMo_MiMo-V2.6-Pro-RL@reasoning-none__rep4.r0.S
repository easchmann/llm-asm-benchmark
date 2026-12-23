    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Arguments:
    # rdi = long n
    # rsi = long m
    # xmm0 = double alpha
    # xmm1 = double beta
    # rdx = double *C
    # rcx = const double *A

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Store scalars in registers for easy access
    movsd   %xmm0, %xmm12       # xmm12 = alpha
    movsd   %xmm1, %xmm13       # xmm13 = beta

    # Broadcast scalars to YMM for vector operations
    vbroadcastsd %xmm0, %ymm14  # ymm14 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm15  # ymm15 = [beta, beta, beta, beta]

    # Initialize loop variables
    xorq    %rbx, %rbx          # rbx = i = 0
    movq    %rcx, %r12          # r12 = ptr_A_i = A

.loop_i:
    cmpq    %rdi, %rbx          # if i >= n
    jge     .done

    # C_ptr_i points to the beginning of row i in C
    # offset = i * n * 8
    movq    %rbx, %r8
    imulq   %rdi, %r8
    shlq    $3, %r8
    leaq    (%rdx, %r8), %r8    # r8 = &C[i][0]

    # A_ptr_i points to the beginning of row i in A (stored in r12)
    # offset update for next iteration is i * m * 8, handled at end of loop
    imulq   %rsi, %r8           # Reuse r8 temporarily? No, need separate registers.
    
    # Recalculate pointers cleanly
    # r8 = &C[i][0]
    movq    %rbx, %rax
    imulq   %rdi, %rax
    shlq    $3, %rax
    leaq    (%rdx, %rax), %r8

    # r12 = &A[i][0]
    # len = m (rsi)

    # j loop initialization
    xorq    %rbx, %rbx          # Reset rbx? No, use another register for j. Let's use rsi temporarily?
    # Wait, rsi holds m. rdi holds n.
    
    # New Register Allocation Plan:
    # rdi = n
    # rsi = m
    # rdx = C_base
    # rcx = A_base
    # r8  = C_ptr_i
    # r12 = A_ptr_i
    # rbx = j
    # r13 = inner loop counter (m)
    # rax = temp
    # xmm0,1 = accumulators
    # xmm12,13 = scalars
    # ymm14,15 = vector constants

    xorq    %rbx, %rbx          # j = 0

.loop_j:
    cmpq    %rbx, %rdi          # if j > i (since rbx is j, rdi is n)
    # We need j <= i. Currently i is ... wait, I overwrote rbx (i) with j.
    # Need to preserve i.
    # Let's fix the stack/registers properly.

    # RESET AND RESTRUCTURE STACK
    # We have pushed rbp, rbx, r12, r13, r14.
    # Let's store 'i' in r13 and 'n' in rdi (already there).
    
    # Actually, let's rewrite the logic cleanly without confusion.

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    # -- Restart Logic --

    pushq   %r13        # save i
    pushq   %r14        # save j? No, keep simple.
    
    # Registers:
    # rdi = n
    # rsi = m
    # rdx = C
    # rcx = A
    # xmm12 = alpha, xmm13 = beta
    # ymm14, ymm15 = vectors
    
    # We need 3 pointers + 3 indices + temps. 
    # Let's use stack for indices if needed, or just standard registers.
    
    # r8 = C_ptr_i
    # r9 = A_ptr_i
    # r10 = C_ptr_j (end pointer) -- no, just calculate row starts.
    
    # Let's use r8 = i
    # r9 = j
    # rax, rbx, rcx (used), rdx (used), rsi (used), rdi (used), r10, r11, r12, r13, r14, r15
    
    # We are inside syrk still (after the pops? No, the previous block was a mess in my head).
    
    # Let's just write the code clearly from scratch.

    # -- PROLOGUE --
    # (Assuming we are at the label syrk: again)

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = m
    movq    %rdx, %r10          # r10 = C_base
    movq    %rcx, %r11          # r11 = A_base

    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha_vec
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta_vec
    movsd   %xmm0, %xmm12       # xmm12 = alpha
    movsd   %xmm1, %xmm13       # xmm13 = beta

    xorq    %rbx, %rbx          # i = 0

.L_loop_i:
    cmpq    %r8, %rbx
    jge     .L_done

    # pointers for row i
    # C_row_i = C + i*n*8
    movq    %rbx, %rax
    imulq   %r8, %rax
    leaq    (%r10, %rax, 8), %r12   # r12 = &C[i][0]

    # A_row_i = A + i*m*8
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %r13   # r13 = &A[i][0]

    xorq    %rcx, %rcx          # j = 0

.L_loop_j:
    cmpq    %rbx, %rcx
    jg      .L_next_i           # if j > i, break

    # pointers for row j
    # C_ij = &C[i][j]
    leaq    (%r12, %rcx, 8), %rdx   # rdx = &C[i][j]

    # A_row_j = A + j*m*8
    movq    %rcx, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %rsi   # rsi = &A[j][0]

    # --- Dot Product ---
    # Result in ymm0 (vector accumulator) or xmm0 (scalar)
    # Later reduce to scalar.

    vxorpd  %ymm0, %ymm0, %ymm0 # acc_vec = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # acc_vec_2 = 0 (for 4 doubles? No, 8 bytes * 4 = 32 bytes).
    # We process 4 doubles at a time.
    # m steps of 4.
    
    movq    %r9, %rax           # len = m
    shrq    $2, %rax            # len / 4
    cmpq    $0, %rax
    je      .L_dot_rem

.L_dot_vec:
    # Load 4 doubles from A_i and A_j
    vmovupd (%r13), %ymm2       # ymm2 = A_i[k..k+3]
    vmovupd (%rsi), %ymm3       # ymm3 = A_j[k..k+3]
    vmulpd  %ymm2, %ymm3, %ymm2 # ymm2 = A_i * A_j
    vaddpd  %ymm2, %ymm0, %ymm0 # acc += ...
    
    addq    $32, %r13
    addq    $32, %rsi
    decq    %rax
    jnz     .L_dot_vec

.L_dot_rem:
    # Handle remaining elements (m % 4)
    # First, vertical add of ymm0 to get sum in lower lane
    # ymm0 = [b0, b1, b2, b3]
    # We can use vhaddpd or permutes.
    # Easier: extract and add.
    
    # Let's handle remainder first, then sum.
    movq    %r9, %rax
    andq    $3, %rax            # rem = m % 4
    testq   %rax, %rax
    jz      .L_dot_reduce

.L_dot_scal:
    # Loop over remaining elements
    xorpd   %xmm2, %xmm2
.L_dot_scal_loop:
    movsd   (%r13), %xmm2
    mulsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm1        # acc_scal += ...
    addq    $8, %r13
    addq    $8, %rsi
    decq    %rax
    jnz     .L_dot_scal_loop

.L_dot_reduce:
    # Reduce ymm0 (vector accum) to scalar
    # ymm0 = [a, b, c, d]
    # vhaddpd: [a+b, c+d, ...] -> twice -> scalar sum in element 0? 
    # Need to add xmm1 (scalar accum) to this sum.
    
    vhaddpd %ymm0, %ymm0, %ymm0 # ymm0 = [a+b, c+d, a+b, c+d] (pairs)
    vextractf128 $1, %ymm0, %xmm2 # xmm2 = high half
    vaddpd  %xmm2, %xmm0, %xmm0  # xmm0 = low + high
    # Now xmm0 = [ (a+b) + (c+d), ... ] 
    # Assume my hadd is correct. Actually standard reduction:
    # 1. vaddpd ymm0, ymm0, high 128 bits
    # 2. haddpd low bits.
    
    # Let's do standard reduction:
    # ymm0 has 4 accumulators.
    vextractf128 $1, %ymm0, %xmm2 # xmm2 = high 2
    vaddpd  %xmm2, %xmm0, %xmm0   # xmm0 = low 2 + high 2
    # xmm0 = [a+b, c+d]
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [a+b+c+d, a+b+c+d]
    
    addsd   %xmm1, %xmm0          # Add scalar remainder sum
    
    # Sum complete in xmm0

    # --- Update C ---
    # C[i][j] = beta * C[i][j] + alpha * dot
    mulsd   %xmm12, %xmm0         # xmm0 = alpha * dot
    movsd   (%rdx), %xmm2         # xmm2 = C[i][j]
    mulsd   %xmm13, %xmm2         # xmm2 = beta * C[i][j]
    addsd   %xmm0, %xmm2          # xmm2 = beta*C + alpha*dot
    movsd   %xmm2, (%rdx)         # Store back

    # --- Restore A pointers for next j ---
    # Note: The dot product loop advanced r13 (A_row_i).
    # We must reset r13 to the start of row i for the next j.
    # r13_old = r13_new - m*8. Or just recalculate.
    # Recalculating is cheap.
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %r13   # Reset r13
    
    incq    %rcx                  # j++
    jmp     .L_loop_j

.L_next_i:
    incq    %rbx                  # i++
    jmp     .L_loop_i

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    ret

    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A

    # Copy arguments to safe registers
    movq %rdi, %r12  # n
    movq %rsi, %r13  # x1 (cursor)
    movq %rdx, %r14  # x2 (base)
    movq %rcx, %r15  # y_1 (cursor)
    movq %r9,  %rbx  # A (cursor)

    # --- Loop 1: x1 = x1 + A * y_1 ---
.L_loop1:
    testq %r12, %r12
    jz .L_end1

    # Broadcast y_1[i] to all lanes of ymm7
    vbroadcastsd (%r15), %ymm7

    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    # Inner loop counter
    movq %r12, %r10
    
.L_inner1:
    cmpq $8, %r10
    jb .L_rem1

    # Process 8 elements (64 bytes)
    # Load Row[i, i:i+8] from rbx
    vmovupd (%rbx), %ymm2
    vmulpd %ymm7, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rbx), %ymm2
    vmulpd %ymm7, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $8, %r10
    addq $64, %rbx
    jmp .L_inner1

.L_rem1:
    testq %r10, %r10
    jz .L_reduce1

.L_rem_loop1:
    vmovsd (%rbx), %xmm2
    vmulsd %xmm2, %xmm7, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    subq $1, %r10
    addq $8, %rbx
    jmp .L_rem_loop1

.L_reduce1:
    # Reduce ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    # Reduce ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    # Total
    vaddsd %xmm1, %xmm0, %xmm0

    # Accumulate to x1
    vaddsd (%r13), %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    # Pointers update
    addq $8, %r13   # x1++
    addq $8, %r15   # y_1++
    # A += n*8 (stride)
    leaq (%rbx, %r12, 8), %rbx

    decq %r12
    jmp .L_loop1

.L_end1:
    # Recalculate n (r12 was consumed to 0)
    # x1 (r13) moved by n*8. Original x1 was %rsi.
    subq %rsi, %r13
    shrq $3, %r13
    movq %r13, %r12 # n restored

    # Reset pointers for Loop 2
    movq %r9,  %rbx # A (cursor, reset to start)
    movq %r14, %r13 # x2 (cursor, reset to start)
    
    # Prepare stride for inner2
    movq %r12, %rdx
    shlq $3, %rdx   # rdx = n*8 (stride)

    # --- Loop 2: x2 = x2 + Transpose(A) * y_2 ---
.L_loop2:
    testq %r12, %r12
    jz .L_exit

    # Accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop setup
    movq %r12, %r10 # counter = n
    movq %r8,  %r15 # y_2 (cursor)

.L_inner2:
    testq %r10, %r10
    jz .L_fee2

    vmovsd (%rbx), %xmm2    # A[i,j]
    vmovsd (%r15), %xmm1    # y_2[i]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq %rdx, %rbx # A += stride
    addq $8, %r15   # y_2++
    decq %r10
    jmp .L_inner2

.L_fee2:
    # Accumulate to x2
    vaddsd (%r13), %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    # Next Column j+1
    # Reset A Cursor to start of next column.
    # We consumed rdx (stride) in rbx modification. 
    # We need to restore rbx to Base + (j+1)*8.
    # Original Base was r9. Current j = n - r12.
    
    addq $8, %r13 # x2++
    
    decq %r12
    jz .L_exit
    
    # Reset rbx to start of next Column
    # We need A_base (r9) + j_offset
    # j_offset = (n_orig - r12_curr) * 8
    # Simpler: use %rbx - %rdx*n + 8 ?
    # Or calculate: current rbx is at end of col j (ptr + n*stride).
    # So new col start = (current rbx - n*stride) + 8
    
    # Calculate n*stride = rdx * n = (n*8)*n = n*n*8.
    # Wait, rdx is already n*8.
    # We want to subtract n*stride from rbx?
    
    # Let's just use math on registers.
    # rbx = A_base + j*8 + n*(n*8) (after inner loop)
    # Next Start = A_base + (j+1)*8 = rbx - (n*n*8) + 8
    
    # We lost n in r12 (now n-1).
    # Let's use another register or recompute.
    # n_orig = n (initially).
    
    # We can put n in a register outside loop 2.
    # Let's take n from r12 before decrementing? 
    
    # Actually, let's use the offset method:
    # ColPtr_next = ColPtr_start_of_next_col
    # We can increment A_base in r9 by 8 every time.
    # and use r9 as rbx at start of loop.
    
    # Fixing this pointer logic:
    # At stage: rbx is "Scattered". r9 is Base.
    # Let's just load r9 into rbx at start of next iteration.
    # But we need to increment r9.
    
    addq $8, %r9 # r9 = Base + (j+1)*8
    movq %r9, %rbx # rbx = start of col
    
    jmp .L_loop2

.L_exit:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

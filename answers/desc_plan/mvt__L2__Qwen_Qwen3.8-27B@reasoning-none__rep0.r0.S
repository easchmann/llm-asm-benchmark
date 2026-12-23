    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Arguments:
    # RDI: n
    # RSI: x1 (double*)
    # RDX: x2 (double*)
    # RCX: y_1 (const double*)
    # R8: y_2 (const double*)
    # R9: A (const double*)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12  # n
    movq %rsi, %r13  # x1
    movq %rdx, %r14  # x2
    movq %rcx, %r15  # y_1
    movq %r8, %rbx   # y_2
    # A is in r9, let's keep it in r9 or move to another register
    # Let's use r10 for A pointer to free up r9 if needed
    # Actually, let's keep A in r10
    movq %r9, %r10   # A

    # Check if n is 0 (though problem says n >= 1)
    cmpq $0, %r12
    jle .Ldone

    # ------------------------------------------------------------------
    # Pass 1: x1[i] += dot(A[i], y_1) for i = 0 to n-1
    # ------------------------------------------------------------------
    # We will loop over i. For each i, compute the dot product of row i of A with y_1.
    # A row i starts at A + i*n.
    
    # Precompute n*8 for pointer arithmetic? No, we can multiply each time or keep a running offset.
    # Let's use a counter i from 0 to n-1.
    xorq %r11, %r11  # i = 0
.Lpass1_outer:
    cmpq %r12, %r11
    jge .Lpass2_start

    # Pointer to row i of A: A + i * n * 8
    movq %r12, %rax
    movq %r11, %rcx
    mulq %rax         # rcx = i * n
    movq %r10, %rax
    shlq $3, %rcx     # rcx = i * n * 8
    addq %rcx, %rax   # rax = A + i * n * 8  (pointer to start of row i)
    movq %rax, %r11   # Wait, I used r11 for i. Let's use a different register.
    # Let's re-evaluate register usage.
    # r12: n
    # r13: x1
    # r14: x2
    # r15: y_1
    # rbx: y_2
    # r10: A
    # We need a loop counter for i. Let's use r11 for i.
    # We need a pointer to the current row of A. Let's use rax.
    # We need a pointer to y_1. That's r15.
    # We need an accumulator. Let's use ymm0.

    # Recalculate row pointer
    movq %r11, %rax
    imulq %r12, %rax  # rax = i * n
    shlq $3, %rax     # rax = i * n * 8
    addq %r10, %rax   # rax = A + i * n * 8 (current row pointer)
    
    # Inner loop: dot product of A_row and y_1
    # Length is n.
    # Vectorize by 4 doubles (32 bytes).
    # n is in r12.
    
    xorq %r8, %r8     # j = 0 (offset in elements)
    vmovapd (%rip + .Lzero), %ymm0  # Initialize accumulator to 0
    # Wait, I need a zero constant. I can use vpxor.
    vpxor %ymm1, %ymm1
    vmovapd %ymm1, %ymm0
    
    movq %r12, %rax   # rax = n
    shrq $2, %rax     # rax = n / 4
    # Store n/4 in a register for the loop
    movq %rax, %r9    # r9 = num_vec

.Lpass1_inner_vec:
    cmpq $0, %r9
    jle .Lpass1_inner_rem

    # Load 4 doubles from A_row + j*8
    # Pointer: rax + r8*8
    # We have rax = A_row_ptr. r8 = j (element offset).
    # Let's use a dedicated pointer for A_row. Let's reuse r11? No, r11 is i.
    # Let's use a local variable. Actually, I can just calculate.
    # Let's point r11 to the current element in A_row? No, r11 is loop counter i.
    # Let's use a temporary. 
    # Current A pointer = rax (start of row). 
    # Offset = r8 * 8.
    # Let's compute address in a register.
    
    # To avoid extra calculation, let's maintain a pointer to current A element.
    # At start of inner loop, A_ptr = rax.
    # y1_ptr = r15.
    
    # But I overwrote rax with n/4. Let's fix.
    # I need to keep A_row_ptr. Let's move it to a callee-saved reg? 
    # I used r12-r15, rbx. 
    # Let's save A_row_ptr in r11? No, r11 is i.
    # Let's use a different strategy. 
    # I will store A_row_ptr in a local memory or use a register I haven't used.
    # I have used: rbp, rbx, r12, r13, r14, r15. 
    # Free: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # r10 is A base. 
    # Let's use r8 for j counter? No, I used r8 for j above but then reused it.
    # Let's restart register allocation for the inner loops carefully.

    # Reset registers for clarity
    # r12: n
    # r13: x1
    # r14: x2
    # r15: y_1
    # rbx: y_2
    # r10: A base
    # r11: outer loop i
    # rax: A_row_ptr (computed at start of outer loop iteration)
    # rcx: y_1_ptr (starts at r15, moves forward)
    # rdx: counter for vector iterations (n/4)
    # r8: remainder counter (n%4)
    # r9: scratch
    # xmm/ymm: accumulators

    # Back to outer loop iteration i
    # Calculate A_row_ptr
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r10, %rax   # rax = A + i*n*8

    # Initialize accumulator
    vpxor %ymm0, %ymm0

    # y_1 pointer
    movq %r15, %rcx  # rcx = y_1

    # Number of vector iterations
    movq %r12, %rdx  # rdx = n
    shrq $2, %rdx    # rdx = n/4

.Lp1_vec_loop:
    cmpq $0, %rdx
    jle .Lp1_rem

    # Load A[j..j+3]
    vmovupd (%rax), %ymm1
    # Load y_1[j..j+3]
    vmovupd (%rcx), %ymm2
    # Multiply and add
    vfmadd231pd %ymm2, %ymm1, %ymm0
    # Advance pointers
    addq $32, %rax
    addq $32, %rcx
    decq %rdx
    jmp .Lp1_vec_loop

.Lp1_rem:
    # Handle remainder n%4
    movq %r12, %r8
    andq $3, %r8     # r8 = n % 4

.Lp1_rem_loop:
    cmpq $0, %r8
    jle .Lp1_end_acc

    # Scalar multiply-add
    vmovsd (%rax), %xmm1
    vmovsd (%rcx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %ymm0  # Wait, ymm0 has 4 lanes. Adding scalar to one lane?
    # vaddsd adds to the low 64 bits of the YMM register? No, vaddsd is scalar (64-bit) and operates on the low element?
    # Actually, vaddsd ymm, xmm/m64, xmm adds the scalar to the first element of the YMM?
    # No, vaddsd is for XMM. For YMM, there is no vaddsd.
    # We need to extract, add, and insert? Or use vector add with a broadcast?
    # Simpler: convert ymm0 to scalar? No, we have 4 lanes of accumulation.
    # The remainder elements should be added to the corresponding lanes?
    # No, the dot product is sum of all elements.
    # My vector loop accumulated 4 values per iteration into the 4 lanes of ymm0.
    # At the end, I need to sum the 4 lanes of ymm0.
    # For the remainder, I can just accumulate into a separate scalar or add to one of the lanes.
    # Let's just use a scalar accumulator for the remainder?
    # No, let's stick to vector if possible.
    # Since n%4 is small, let's just do scalar math into a temporary and add to the sum.
    
    # Let's change strategy: After the vector loop, ymm0 has [s0, s1, s2, s3].
    # I need sum = s0+s1+s2+s3.
    # The remainder elements should be added to this sum.
    # Let's compute the scalar remainder sum and add it to one of the lanes, say lane 0.
    
    # For remainder element k:
    # load a = A[rax+k]
    # load b = y1[rcx+k]
    # acc_lane0 += a*b
    
    # But ymm0 lane 0 is not a scalar.
    # Let's extract lane 0, add, then insert back?
    # Or, let's just use a separate scalar register for the total sum.
    
    # Revised strategy for Pass 1:
    # Use a scalar accumulator? No, vector is faster for the main loop.
    # Let's finish the vector loop, then reduce ymm0 to a scalar, then add remainder scalars.
    
    # Let's restart the remainder handling.
    # I will store the current A pointer and y1 pointer.
    # I will use a scalar accumulator for the remainder.
    
    # Actually, let's just do the remainder in scalar fashion and add to the final sum.
    
.Lp1_rem_loop:
    cmpq $0, %r8
    jle .Lp1_reduce
    
    vmovsd (%rax), %xmm1
    vmovsd (%rcx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    # Add to a scalar accumulator? 
    # Let's use xmm3 as scalar accumulator for remainder?
    # But I need to add this to the vector sum.
    # Let's just add to ymm0 lane 0.
    vextractf128 $0, %ymm0, %xmm3
    vaddsd %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    
    addq $8, %rax
    addq $8, %rcx
    decq %r8
    jmp .Lp1_rem_loop

.Lp1_reduce:
    # Sum the 4 lanes of ymm0
    # ymm0 = [a, b, c, d]
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm1
    # Add high to low
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 = [a+c, b+d]
    # Use hadd or just extract and add
    # Extract upper 64 bits of xmm0
    vextractf128 $0, %xmm0, %xmm0  # No, xmm is already 128.
    # Let's use shufpd or extract.
    # Moveupperpd
    movhlps %xmm0, %xmm1  # xmm1 = [b+d]
    vaddsd %xmm1, %xmm0, %xmm0  # xmm0 = [a+c + b+d]
    # Now xmm0 lane 0 is the sum.
    
    # Add to x1[i]
    # x1 pointer: r13 + i*8
    movq %r11, %rax
    shlq $3, %rax
    addq %r13, %rax  # rax = x1 + i*8
    
    vmovsd (%rax), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)

    # Next i
    incq %r11
    jmp .Lpass1_outer

.Lpass2_start:
    # ------------------------------------------------------------------
    # Pass 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Implemented as:
    # For j = 0 to n-1:
    #   scalar = y_2[j]
    #   For i = 0 to n-1:
    #     x2[i] += A[j*n + i] * scalar
    # ------------------------------------------------------------------
    # Outer loop j
    xorq %r11, %r11  # j = 0
.Lpass2_outer:
    cmpq %r12, %r11
    jge .Ldone

    # Load y_2[j]
    movq %rbx, %rax  # rax = y_2
    movq %r11, %rcx
    shlq $3, %rcx
    addq %rax, %rcx  # rcx = y_2 + j*8
    
    vmovsd (%rcx), %xmm0
    # Broadcast to ymm
    vbroadcastsd (%rcx), %ymm1

    # Pointer to row j of A: A + j*n*8
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %r10, %rax  # rax = A + j*n*8

    # Inner loop over i
    # x2 pointer starts at r14
    movq %r14, %rcx  # rcx = x2 + i*8 (starts at i=0)
    
    # Number of vector iterations
    movq %r12, %rdx  # rdx = n/4
    shrq $2, %rdx

.Lp2_vec_loop:
    cmpq $0, %rdx
    jle .Lp2_rem

    # Load A[j*n + i..i+3]
    vmovupd (%rax), %ymm2
    # Load x2[i..i+3]
    vmovupd (%rcx), %ymm3
    # Multiply A by scalar (ymm1)
    # vfmadd231pd %ymm1, %ymm2, %ymm3  # x2 += A * y2[j]
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    # Store back
    vmovupd %ymm3, (%rcx)
    
    addq $32, %rax
    addq $32, %rcx
    decq %rdx
    jmp .Lp2_vec_loop

.Lp2_rem:
    # Handle remainder
    movq %r12, %r8
    andq $3, %r8

.Lp2_rem_loop:
    cmpq $0, %r8
    jle .Lp2_next_j

    vmovsd (%rax), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2  # A * y2[j]
    vmovsd (%rcx), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx)
    
    addq $8, %rax
    addq $8, %rcx
    decq %r8
    jmp .Lp2_rem_loop

.Lp2_next_j:
    incq %r11
    jmp .Lpass2_outer

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    # Align this label to 16 bytes? Not strictly necessary for local labels.
    .align 16
    .Lzero:
    .quad 0, 0, 0, 0
    .size mvt, .-mvt

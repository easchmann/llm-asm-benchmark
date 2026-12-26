.text
.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # y_2 in r8, A in r9

    # Compute 8*n for row stride
    leaq    (%r12, %r12, 7), %r10   # 8*n = n*(8)
    
    # Compute n & -4 for vector loop limit
    movq    %r12, %rax
    andq    $-4, %rax
    movq    %rax, %r11           # r11 = n & -4

    # Start row loop: i from 0 to n-1
    xorq    %r10, %r10           # Wait, r10 is already 8*n. Let's use different regs.
    
    # Let's reorganize registers to be clearer.
    # We need a pointer to current row of A. Let's use rax for that.
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y1
    # r8 = y2
    # r9 = A
    
    # We need to iterate over rows i = 0..n-1
    # For each row i:
    #   1. Compute dot product of A[i,:] with y1 -> add to x1[i]
    #   2. For each column j, x2[j] += A[i][j] * y2[i]
    
    # It is more efficient to iterate over j inside i, but we need to be careful with x2 updates.
    # The operation for x2 is: x2[j] += A[i][j] * y2[i]. This is an outer product contribution.
    # We can do the whole row of A, multiply by y2[i], and add to the entire x2 vector.
    
    # Let's use:
    # rbx = current row index i
    # r10 = 8 * n (row stride in bytes)
    
    leaq    (%r12, %r12, 7), %r10   # r10 = 8*n
    
    xorl    %ebx, %ebx            # rbx = i = 0

.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # i = rbx
    # Base address of row i in A: A + i * 8 * n
    # We have r9 = A, r10 = 8*n, rbx = i
    # leaq (%r9, %rbx, 8*?) No, we can't multiply index by 8 in lea if the multiplier is not a power of 2?
    # Actually, r10 is 8*n. So address = r9 + rbx * r10.
    # This requires an imul or a sequence of leas if possible.
    # Since r10 is a runtime value, we need: mov r10, rax; imul rbx, rax; lea (r9, rax), rax
    
    movq    %r10, %rax
    imulq   %rbx, %rax
    leaq    (%r9, %rax), %rax      # %rax = pointer to start of row i in A

    # Broadcast y2[i] into a YMM register for the outer product part
    # y2 is in r8. Index is rbx.
    vmovsd  (%r8, %rbx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm3      # %ymm3 = [y2[i], y2[i], y2[i], y2[i]]

    # Accumulator for dot product (x1 update)
    vpxor   %ymm2, %ymm2, %ymm2    # %ymm2 = 0.0

    # Pointer to current element in row A
    movq    %rax, %rsi             # %rsi = current A pointer (temporary, careful: rsi was x1, but we saved x1 in r13)
    
    # Vector part of the inner loop: j from 0 to (n & -4)
    # We will process 4 doubles at a time.
    movq    %r11, %rcx             # %rcx = limit (n & -4), counting elements
    shrq    $2, %rcx               # number of 4-double chunks? No, let's just use byte offset or element index.
    
    # Let's use a counter for the number of elements processed in vector steps.
    # Limit is r11 (n & -4).
    # Start j = 0.
    movq    $0, %rdx               # %rdx = j (element index), note: rdx was x2, saved in r14.
    
.Lvec_loop:
    cmpq    %r11, %rdx
    jge     .Lvec_done

    # Load A[i, j..j+3]
    # rsi points to A[i,0]. We need A[i, j].
    # Address = rsi + j * 8
    # But rsi is set to start of row. j is in rdx.
    vmovupd (%rsi, %rdx, 8), %ymm0   # %ymm0 = A[i, j..j+3]
    
    # Load y1[j..j+3]
    vmovupd (%r15, %rdx, 8), %ymm1   # %ymm1 = y1[j..j+3]
    
    # Dot product accumulation
    vmulpd  %ymm1, %ymm0, %ymm4      # %ymm4 = A[i, j..j+3] * y1[j..j+3]
    vaddpd  %ymm4, %ymm2, %ymm2      # %ymm2 += %ymm4
    
    # Outer product part: x2[j..j+3] += A[i, j..j+3] * y2[i]
    # %ymm3 holds y2[i] broadcast.
    vmulpd  %ymm3, %ymm0, %ymm4      # %ymm4 = A[i, j..j+3] * y2[i]
    vmovupd (%r14, %rdx, 8), %ymm5   # %ymm5 = x2[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5      # %ymm5 += %ymm4
    vmovupd %ymm5, (%r14, %rdx, 8)   # store back to x2[j..j+3]
    
    addq    $4, %rdx                 # j += 4
    jmp     .Lvec_loop

.Lvec_done:
    # Handle scalar tail for dot product and outer product
    # j is currently at r11 (which is n & -4). We need to go up to n (r12).
    cmpq    %r12, %rdx
    je      .Lrow_dot_done

.Lscalar_tail:
    # Load A[i, j]
    vmovsd  (%rsi, %rdx, 8), %xmm0
    # Load y1[j]
    vmovsd  (%r15, %rdx, 8), %xmm1
    
    # Dot product
    vmulsd  %xmm1, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     # Wait, xmm0 holds A[i,j]. We want to add to accumulator.
    # The accumulator is in ymm2. We need to add the scalar to one lane.
    # It's easier to just do:
    # vaddsd %xmm4, (low lane of ymm2)? No, we can extract, add, insert? 
    # Or just do: 
    # vextractf128 $0, ymm2, xmm5
    # vaddsd xmm4, xmm5, xmm5
    # vinsertf128 $0, xmm5, ymm2, ymm2 ?
    # This is getting complex. Let's just accumulate the scalar tail separately and add at the end.
    
    # Let's use xmm5 as a scalar accumulator for the tail.
    # But we haven't initialized it. Let's just add to the lowest element of ymm2?
    # Actually, since n is small for the tail (0 to 3 elements), we can just do:
    # 1. Compute product
    # 2. Add to a scalar temp
    # And for x2, do the update.
    
    # Let's re-evaluate. The vector part handled up to r11.
    # The tail is from r11 to r12.
    # We can just handle the tail by adding to the accumulator lanes.
    # But it's simpler to just have a scalar sum for the tail and add it to the final reduced sum.
    
    # Let's use %xmm5 for tail dot product sum.
    vxorpd  %xmm5, %xmm5, %xmm5     # Initialize tail sum to 0
    
.Lscalar_tail_loop:
    # Load A[i, j]
    vmovsd  (%rsi, %rdx, 8), %xmm0
    # Load y1[j]
    vmovsd  (%r15, %rdx, 8), %xmm1
    
    # Dot product: tail_sum += A[i,j] * y1[j]
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    
    # Outer product: x2[j] += A[i,j] * y2[i]
    # y2[i] is in %xmm0 (from vbroadcastsd earlier, but we overwrote it? No, ymm3 has it. We can use ymm3 or extract).
    # Let's use the y2[i] value. We can get it from ymm3's first element.
    # Or just reload it? No, we have it in ymm3.
    # vmulsd with ymm? We need to convert.
    # Let's just use the broadcasted value. 
    # ymm3 = [y2i, y2i, y2i, y2i].
    # We can do: vpermilpd or just use xmm0 which was overwritten.
    # Let's broadcast y2[i] to xmm again? Or use a scalar load.
    # Actually, we can just use the scalar y2[i] by loading it.
    vmovsd  (%r8, %rbx, 8), %xmm2   # y2[i]
    vmulsd  %xmm2, %xmm0, %xmm2     # A[i,j] * y2[i]
    vaddsd  (%r14, %rdx, 8), %xmm2, %xmm2  # x2[j] + product
    vmovsd  %xmm2, (%r14, %rdx, 8)   # store
    
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lscalar_tail_loop

    # Add tail sum to ymm2 accumulator
    # ymm2 has 4 lanes. We can just add the tail sum to the first lane (lowest).
    # The reduction will sum all lanes anyway.
    # vaddsd %xmm5, %ymm2, %ymm2 ? No, vaddsd only adds to the lowest element.
    # That's fine, because we will sum all 4 lanes at the end.
    vaddsd  %xmm5, %ymm2, %ymm2

.Lrow_dot_done:
    # Reduce ymm2 to a scalar sum
    vextractf128 $0, %ymm2, %xmm0   # %xmm0 = [a0, a1]
    vextractf128 $1, %ymm2, %xmm1   # %xmm1 = [a2, a3]
    vaddpd    %xmm1, %xmm0, %xmm0   # %xmm0 = [a0+a2, a1+a3]
    vpermilpd $0x5, %xmm0, %xmm1    # %xmm1 = [a1+a3, a0+a2]
    vaddsd    %xmm0, %xmm1, %xmm1   # %xmm1 = total sum

    # Update x1[i]
    vaddsd  (%r13, %rbx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rbx, 8)

    # Next row
    addq    $1, %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt

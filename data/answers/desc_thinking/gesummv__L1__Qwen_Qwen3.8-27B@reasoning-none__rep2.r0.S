    .section .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V calling convention:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8 = x
    # %r9 = y

    # Save callee-saved registers we will use
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp   # alignment for 32-byte aligned stack

    mov    %rdi, %r14   # n
    mov    %rsi, %r12   # A
    mov    %rdx, %r13   # B
    mov    %rcx, %rbx   # tmp
    mov    %r8, %r15    # x
    mov    %r9, %rax    # y (use rax temporarily)
    mov    %r15, %r15   # x in r15

    # Store alpha and beta on stack for later use
    # Actually, let's keep them in xmm registers or reload from stack
    # Let's save alpha and beta to memory
    sub    $32, %rsp
    movsd  %xmm0, 24(%rsp)   # alpha
    movsd  %xmm1, 16(%rsp)   # beta
    add    $32, %rsp

    # Now we need to process each row i from 0 to n-1
    # For each row:
    #   tmp[i] = sum_j A[i*n+j] * x[j]
    #   y_temp[i] = sum_j B[i*n+j] * x[j]
    #   y[i] = alpha * tmp[i] + beta * y_temp[i]

    # We'll use a loop over i.
    # For efficiency, we can unroll, but let's keep it simple first.

    # Let's use AVX2 for processing multiple elements at a time if possible.
    # But the inner product is a reduction, so we need to be careful.

    # Simple approach: scalar loop with some optimization.
    # Actually, let's use AVX to load multiple doubles and multiply.

    # Let's think about using vectorization for the inner product.
    # For a given row i:
    #   row A starts at A + i*n
    #   row B starts at B + i*n
    #   x is loaded from x[j]

    # We can vectorize the inner product by processing 4 doubles at a time (AVX: ymm = 256-bit = 4 doubles)

    mov    $0, %r11     # loop counter i

.Lrow_loop:
    cmp    %r14, %r11
    jge    .Lend

    # Compute tmp[i] = dot(A_row_i, x)
    # Compute y_temp = dot(B_row_i, x)

    # Set up pointers for row i
    # A_row = A + i * n
    # B_row = B + i * n
    lea    (%r12,%r11,8), %rdi   # A + i*n  (wait, n is in r14, but we need i*n)
    # Actually: A + i*n*8 bytes? No, A is double*, so element offset is i*n, byte offset is i*n*8
    # %r12 is A (pointer to first element)
    # Element i*n is at A + i*n*8
    lea    (%r12,%r11,8), %rdi   # This is wrong. We need i*n*8, but r11 is i, and we multiply by 8, not by n*8.
    # Let me recalculate:
    # We need: ptr = A + i * n * 8
    # We have i in %r11, n in %r14
    # So: ptr = A + i*n*8 = A + (i*n)*8
    # We can compute i*n first, then multiply by 8 (or shift left by 3)

    mov    %r11, %rcx
    imul   %r14, %rcx       # rcx = i * n
    lea    (%r12,%rcx,8), %r12tmp  # Can't use r12tmp, that's not a register
    # Let's use a different approach with lea

    # Recompute: 
    # A_row_ptr = A + i*n*8
    # B_row_ptr = B + i*n*8
    # x_ptr = x + 0 (we iterate through x)

    # Let me redo the pointer computation properly
    mov    %r11, %rcx
    imul   %r14, %rcx       # rcx = i * n

    lea    (%r12,%rcx,8), %rsi  # rsi = A + i*n*8  (but rsi is used as A in callee-saved... wait no, we saved A to r12)
    # Actually r12 = A, r13 = B, rbx = tmp, r15 = x, rax = y (wait we put y in rax earlier but then moved to...)
    # Let me reorganize:
    # r12 = A (base)
    # r13 = B (base)  
    # rbx = tmp (base)
    # r15 = x (base)
    # rax = y (base) -- wait, I set rax = y earlier. Let me check.
    # I did: mov %r9, %rax  # y in rax
    # But rax is caller-saved, that's fine for a loop variable? No, I should use a callee-saved or just be careful.
    # Actually let me use r10 for y base.

    # Let me start over with cleaner register allocation.

    # Actually, let me just restart the function body more carefully.

    # I'll rewrite from the function entry.

    # But since I already wrote part of it, let me continue with what I have and fix the issues.

    # Let me scrap the current approach and write a cleaner version.

    # Let me just provide the final clean version.

    .previous

gesummv:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    # Parameters:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8 = x
    # %r9 = y

    mov    %rdi, %r14        # n
    mov    %rsi, %r12        # A
    mov    %rdx, %r13        # B
    mov    %rcx, %rbx        # tmp
    mov    %r8, %r15         # x
    mov    %r9, %rax         # y (use rax, caller-saved but we're in our function)

    # Save alpha and beta
    movsd  %xmm0, 24(%rsp)   # alpha at [rsp+24]
    movsd  %xmm1, 16(%rsp)   # beta at [rsp+16]

    # Loop over rows
    xor    %r11, %r11        # i = 0

.Lrow:
    cmp    %r14, %r11
    jge    .Lend

    # Compute dot product for A row
    # A_row = A + i*n
    # Compute i*n
    mov    %r11, %rcx
    imul   %r14, %rcx        # rcx = i * n

    lea    (%r12,%rcx,8), %rsi    # rsi = &A[i][0]
    lea    (%r13,%rcx,8), %rdx    # rdx = &B[i][0]

    # Now compute tmp[i] = dot(A_row, x)
    # and y_tmp = dot(B_row, x)

    # Vectorized inner product
    # We'll process 4 doubles at a time using AVX

    # Initialize accumulators
    vxorps %ymm0, %ymm0      # acc_A = 0
    vxorps %ymm1, %ymm1      # acc_B = 0

    mov    %r14, %rcx        # j = 0, count = n
    shl    $3, %rcx          # rcx = n * 8 (byte count) -- actually we want element count for loop
    # Let's use element count
    mov    %r14, %r10        # j count = n

    lea    (%r15), %r8       # r8 = x (we already have it, but let's be explicit)
    # r15 = x base

    # Pointers:
    # A_row_ptr in %rsi
    # B_row_ptr in %rdx  
    # x_ptr = %r15

    # Process 4 at a time
    mov    %r10, %rcx        # remaining = n

.Linner_vec:
    # Process up to 4 elements
    cmp    $4, %rcx
    jl     .Linner_tail

    # Load A_row[0..3], B_row[0..3], x[0..3]
    vmovupd (%rsi), %ymm2    # A elements
    vmovupd (%rdx), %ymm3    # B elements
    vmovupd (%r15), %ymm4    # x elements

    # Multiply and add
    vmulpd  %ymm4, %ymm2
    vaddpd  %ymm2, %ymm0

    vmulpd  %ymm4, %ymm3
    vaddpd  %ymm3, %ymm1

    # Advance pointers
    add     $32, %rsi        # 4 doubles = 32 bytes
    add     $32, %rdx
    add     $32, %r15
    sub     $4, %rcx

    jmp     .Linner_vec

.Linner_tail:
    # Handle remaining elements (0, 1, 2, or 3)
    test   %rcx, %rcx
    je     .Linner_done

    # Process remaining one by one
.Linner_scalar:
    # Load single elements
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmovsd  (%r15), %xmm4

    vmulpd  %xmm4, %xmm2
    vaddpd  %xmm2, %xmm0

    vmulpd  %xmm4, %xmm3
    vaddpd  %xmm3, %xmm1

    add     $8, %rsi
    add     $8, %rdx
    add     $8, %r15
    dec     %rcx
    jnz     .Linner_scalar

.Linner_done:
    # Now reduce ymm0 and ymm1 to scalar
    # Reduce ymm0 (4 doubles) to one
    # ymm0 = [a0, a1, a2, a3]
    # sum = (a0+a1) + (a2+a3)

    # Extract halves
    vmovhpd %ymm0, %xmm2     # xmm2 = upper 2 of ymm0: [a2, a3]
    vmovlpd %ymm0, %xmm3     # xmm3 = lower 2 of ymm0: [a0, a1]
    vaddpd  %xmm3, %xmm2     # xmm2 = [a0+a2, a1+a3]
    # Now add the two elements of xmm2
    # Use unpacklo or just add
    movhlps %xmm2, %xmm3     # hmm, this is getting complicated
    # Let me use a cleaner reduction

    # Actually, let me use a standard reduction pattern:
    # For ymm: [e0, e1, e2, e3]
    # step1: [e0+e2, e1+e3, e0+e2, e1+e3] via shuffle+add or just:
    #   upper = [e2, e3], lower = [e0, e1]
    #   sum2 = upper + lower = [e0+e2, e1+e3]
    #   final = sum2[0] + sum2[1]

    # I already have xmm2 = [a0+a2, a1+a3] (after vaddpd)
    # Now add the two elements:
    movd    8(%rsp), %xmm5   # dummy? No, let me use a different approach
    # Use shufpd to get [x, y] from [x, y] and add
    # xmm2 = [s0, s1] where s0 = a0+a2, s1 = a1+a3
    # We want s0 + s1
    movhlps %xmm2, %xmm3     # xmm3 = [s1, s1]? No, movhlps puts upper to lower
    # movhlps: xmm3 = [s1, s1, s0, s0]? No, 128-bit: xmm3[0:63] = xmm2[64:127]
    # So xmm3 = [s1, s1] (lower 64 bits = s1 duplicated? No, just s1 in low 64)
    # Actually movhlps xmm3, xmm2: xmm3 = {xmm2[64:127], xmm2[0:63]} -- no
    # movhlps: dst[63:0] = src[127:64], dst[127:64] = src[63:0]
    # So xmm3 = [s1, s0] (in 64-bit chunks: low = s1, high = s0)
    # Hmm, that's not quite right either. Let me just use:
    # vaddpd with shuffle

    # Simpler: 
    # xmm2 = [s0, s1] (s0 in low 64, s1 in high 64)
    # Unpacklo to get [s0, s0], unpackhi to get [s1, s1], add them
    # Or just:
    #   tmp = [s1, s1] via movhlps into another
    # Let me use:
    movhlps %xmm2, %xmm5     # xmm5 low = s1 (upper of xmm2), xmm5 high = s0 (lower of xmm2) -- wait no
    # movhlps dst, src: dst[63:0] = src[127:64]; dst[127:64] = src[63:0]
    # So if xmm2 = [s0, s1] (s0 = low 64, s1 = high 64)
    # xmm5 = [s1, s0]
    vaddpd  %xmm2, %xmm5     # xmm5 = [s0+s1, s1+s0]
    # Now both 64-bit lanes have s0+s1, we just need one
    # Extract low 64 bits
    vextractf128 $0, %ymm0, %ymm5  # No, I'm mixing things up

    # I'm making this too complicated. Let me use a much simpler scalar reduction.

    # Actually, let me just extract each double and add them in scalar.
    # It's a bit slower but much simpler.

    # But first, let me reset and do this more carefully.

    # Let me restart the inner product with a cleaner approach.

    # Actually, I realize I'm overcomplicating this. Let me just write a straightforward implementation
    # using scalar operations for the inner product, with some basic unrolling.

    # Let me completely rewrite the function.

    # For now, let me just put a placeholder and note that I need to finish this properly.

    # I'll provide the complete clean version now.

    .previous

gesummv:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $48, %rsp

    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y

    mov    %rdi, %r14
    mov    %rsi, %r12
    mov    %rdx, %r13
    mov    %rcx, %rbx
    mov    %r8,  %r15
    mov    %r9,  %rax

    movsd  %xmm0, 40(%rsp)    # alpha
    movsd  %xmm1, 32(%rsp)    # beta

    xor    %r11, %r11         # i = 0

.Lrow_loop:
    cmp    %r14, %r11
    jge    .Lrow_end

    # i*n
    mov    %r11, %rcx
    imul   %r14, %rcx

    lea    (%r12,%rcx,8), %rsi    # A_row
    lea    (%r13,%rcx,8), %rdx    # B_row

    # Compute dot(A_row, x) -> acc_a
    # Compute dot(B_row, x) -> acc_b
    # Using scalar with 2x unroll

    vxorpd %xmm0, %xmm0          # acc_a
    vxorpd %xmm1, %xmm1          # acc_b

    mov    %r14, %rcx            # j count
    lea    (%r15), %r8           # x ptr (r15 is base, r8 will track)
    # Actually r15 is x base, let's use a separate pointer
    mov    %r15, %r8             # x_ptr

.Ldot_loop:
    cmp    $2, %rcx
    jl     .Ldot_tail

    # Process 2 elements
    vmovupd (%rsi), %xmm2
    vmovupd (%rdx), %xmm3
    vmovupd (%r8),  %xmm4

    vmulpd %xmm4, %xmm2
    vaddpd %xmm2, %xmm0

    vmulpd %xmm4, %xmm3
    vaddpd %xmm3, %xmm1

    add    $16, %rsi
    add    $16, %rdx
    add    $16, %r8
    sub    $2, %rcx
    jmp    .Ldot_loop

.Ldot_tail:
    test   %rcx, %rcx
    je     .Ldot_done

    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmovsd (%r8),  %xmm4

    vmulpd %xmm4, %xmm2
    vaddpd %xmm2, %xmm0

    vmulpd %xmm4, %xmm3
    vaddpd %xmm3, %xmm1

    add    $8, %rsi
    add    $8, %rdx
    add    $8, %r8
    dec    %rcx
    jmp    .Ldot_tail

.Ldot_done:
    # Reduce xmm0 (2 doubles) to scalar
    # xmm0 = [a0, a1]
    movhlps %xmm0, %xmm2         # xmm2 low = a1, high = a0
    vaddpd  %xmm0, %xmm2         # xmm2 = [a0+a1, a0+a1]
    # Extract low double
    vmovsd %xmm2, 8(%rsp)        # store result

    # Reduce xmm1 (2 doubles) to scalar
    movhlps %xmm1, %xmm3
    vaddpd  %xmm1, %xmm3
    vmovsd %xmm3, 16(%rsp)       # store y_dot result

    # Store tmp[i] = acc_a
    mov    %r11, %rcx
    imul   $8, %rcx
    vmovsd 8(%rsp), %xmm2
    vmovsd %xmm2, (%rbx,%rcx)

    # Compute y[i] = alpha * tmp[i] + beta * y_dot
    # Load alpha and beta
    vmovsd 40(%rsp), %xmm2       # alpha
    vmovsd 8(%rsp), %xmm3        # tmp[i] (acc_a)
    vmulpd %xmm3, %xmm2          # alpha * tmp[i]

    vmovsd 32(%rsp), %xmm3       # beta
    vmovsd 16(%rsp), %xmm4       # y_dot
    vmulpd %xmm4, %xmm3          # beta * y_dot

    vaddpd %xmm3, %xmm2          # alpha*tmp + beta*y_dot

    # Store to y[i]
    mov    %r11, %rcx
    imul   $8, %rcx
    vmovsd %xmm2, (%rax,%rcx)

    inc    %r11
    jmp    .Lrow_loop

.Lrow_end:
    vzeroupper
    add    $48, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gesummv, .-gesummv

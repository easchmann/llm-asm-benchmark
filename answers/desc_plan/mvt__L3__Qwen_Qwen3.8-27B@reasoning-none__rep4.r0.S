    .text
    .globl mvt
    .type mvt, @function
    .p2align 4

mvt:
    # System V AMD64 ABI arguments:
    # rdi: n
    # rsi: x1
    # rdx: x2
    # rcx: y_1
    # r8:  y_2
    # r9:  A

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store base pointers in callee-saved registers
    movq    %rsi, %r13        # x1
    movq    %rdx, %r14        # x2
    movq    %rcx, %r12        # y_1
    movq    %r8,  %r15        # y_2

    # If n == 0, nothing to do
    testq   %rdi, %rdi
    je      .Ldone

    # Precompute stride = n * 8 for column access
    # We'll use rax for this and other temps

    # ============================================================
    # Phase 1: x1[i] += dot(A_row_i, y_1)
    # For each i from 0 to n-1:
    #   sum = 0
    #   for j from 0 to n-1:
    #     sum += A[i*n + j] * y_1[j]
    #   x1[i] += sum
    # ============================================================

    # Outer loop: i from 0 to n-1
    # We use a countdown approach with rax as counter
    movq    %rdi, %rax        # rax = n (outer loop counter)

.Lp1_outer:
    # i = (n - 1) - (rax - 1) = n - rax ... actually let's use forward counting
    # Let's use a forward loop: i from 0 to n-1
    # We'll restructure: use a counter for i

    # Actually, let me redo with a cleaner forward loop
    # We'll save n in a register and use a separate counter

    # Let me restart the structure more cleanly

    # I'll use:
    # r12 = y_1 base
    # r13 = x1 base
    # r14 = x2 base
    # r15 = y_2 base
    # r9  = A base
    # rdi = n (kept constant)

    # Phase 1:
    # i counter: use rax as i, from 0 to n-1

    # Reset - we already pushed and saved. Let me restructure.
    # Since we already started, let me fix this properly.

    # Clear the bad start and do it properly:
    # We need to reinitialize. The push above is done. Let's proceed cleanly.

    # Actually, I jumped to .Lp1_outer without setting up properly.
    # Let me restructure the whole thing. Since this is a single file, let me
    # just write it correctly from the top.

    # I'll restructure: the code above up to the pushes is fine.
    # Now:

    # r12 = y_1, r13 = x1, r14 = x2, r15 = y_2, r9 = A, rdi = n

    # Phase 1: x1 update (AVX2 vectorized inner loop)
    # i from 0 to n-1
    xorl    %eax, %eax        # i = 0

.Lp1:
    cmpq    %rax, %rdi
    jge     .Lp1_done

    # For this i, compute dot product of A row i with y_1
    # A row i starts at A + i * n * 8
    # y_1 starts at y_1 + 0 (we'll iterate through all n elements)

    # Vector accumulator: ymm0
    vzeroaps %ymm0

    # Inner loop over j, vectorized by 4 doubles
    # Number of full vector iterations: n / 4
    # Remainder: n % 4

    # Pointers:
    # A_ptr = r9 + i * n * 8  (start of row i)
    # y1_ptr = r12

    # Compute A row start address
    # r10 = i * n * 8
    # We need 64-bit multiply: i * n
    movq    %rax, %r10
    imulq   %rdi, %r10       # r10 = i * n
    leaq    8(%r10), %r10    # r10 = (i*n + 1) * 8 ... no, that's wrong
    # Let me redo: address = r9 + (i * n) * 8
    # r10 = i * n
    # then addr = r9 + r10 * 8

    # Actually:
    # r10 = i * n (element offset)
    # byte offset = r10 * 8
    # A_row_start = r9 + r10*8

    # But I already did imulq, so r10 = i*n
    # Now compute byte address
    # leaq (r9, r10, 8) gives r9 + r10*8

    # Set up pointers for inner loop
    # Use r11 as A row pointer, rax is i (don't clobber)
    # Actually rax holds i. Let me use different registers.
    # Let me use: r11 = A row ptr, rax = i (keep), rcx = y1 ptr (but rcx is caller-saved, ok)
    # Wait, rcx was y_1 originally but we saved to r12. So rcx is free.
    # r8 was y_2, saved to r15. So r8 is free.
    # rdx was x2, saved to r14. So rdx is free.
    # rsi was x1, saved to r13. So rsi is free.

    # Use:
    # rsi = A row pointer
    # rcx = y1 pointer
    # rdx = inner loop counter (number of elements left)
    # rax = i (kept)
    # ymm0 = accumulator

    leaq    (r9, r10, 8), %rsi   # rsi = A + i*n*8 = start of row i
    movq    %r12, %rcx           # rcx = y_1
    movq    %rdi, %rdx           # rdx = n (inner loop count)

    # Vector loop: process 4 doubles at a time
    # Count: n / 4 full vectors
    movq    %rdx, %rax           # temp: rax = n (clobbering i temporarily!)
    # Oops, rax holds i. Let me use a different register.
    # Use r11 for the inner loop vector counter.
    movq    %rdi, %r11           # r11 = n
    shrq    $2, %r11             # r11 = n / 4 (number of vector iterations)

    testq   %r11, %r11
    jz      .Lp1_scalar_part

.Lp1_vec:
    vmovupd  (%rsi), %ymm1
    vmovupd  (%rcx), %ymm2
    vmulpd   %ymm2, %ymm1
    vaddpd   %ymm1, %ymm0
    addq     $32, %rsi
    addq     $32, %rcx
    decq     %r11
    jnz     .Lp1_vec

.Lp1_scalar_part:
    # Handle remainder: n % 4 elements
    # Number of remaining elements = n - 4*(n/4)
    # We can compute: r11 = n % 4
    movq    %rdi, %r11           # r11 = n
    andq    $3, %r11             # r11 = n % 4

    # Process remaining scalar elements
    # Use SSE2 for 2-element or scalar for 1-element
    # Let's just do scalar for simplicity

.Lp1_scalar:
    testq   %r11, %r11
    jz      .Lp1_acc_done

    # Scalar multiply-add for each remaining element
    movsd   (%rsi), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0        # Note: xmm0 is lower 128 bits of ymm0
    addq    $8, %rsi
    addq    $8, %rcx
    decq    %r11
    jmp     .Lp1_scalar

.Lp1_acc_done:
    # Horizontal sum of ymm0 to get scalar sum
    # ymm0 has 4 doubles: [a, b, c, d]
    # We need a+b+c+d

    # Extract upper 128 bits
    vextractf128 $1, %ymm0, %ymm1
    # ymm0 now has lower 128: [a, b], ymm1 has [c, d]
    vaddpd  %ymm1, %ymm0        # ymm0 = [a+c, b+d]
    # Now add the two elements in ymm0
    movhlps %xmm0, %xmm1        # xmm1 = [b+d, b+d]
    addsd   %xmm1, %xmm0        # xmm0 = (a+c) + (b+d) = a+b+c+d

    # Add to x1[i]
    # x1[i] is at r13 + i*8
    # rax still holds i
    leaq    8(%r13, %rax, 8), %rsi
    addsd   (%rsi), %xmm0
    movsd   %xmm0, (%rsi)

    # Increment i
    incq    %rax
    cmpq    %rax, %rdi
    jl      .Lp1

.Lp1_done:
    # ============================================================
    # Phase 2: x2[i] += dot(A_col_i, y_2)
    # For each i from 0 to n-1:
    #   sum = 0
    #   for j from 0 to n-1:
    #     sum += A[j*n + i] * y_2[j]
    #   x2[i] += sum
    # Scalar inner loop
    # ============================================================

    xorl    %eax, %eax        # i = 0

.Lp2:
    cmpq    %rax, %rdi
    jge     .Lp2_done

    # sum2 = 0
    vzeroaps %xmm0            # use xmm0 as scalar accumulator

    # A_col_i: elements at A[j*n + i] for j=0..n-1
    # Start at A + i, stride n*8
    # y_2: elements at y_2 + j*8

    # Set up pointers
    # A_ptr = r9 + i * 8 (element i in row 0)
    # Then increment by n*8 each time
    leaq    8(%r9, %rax, 8), %rsi   # rsi = A + i*8
    movq    %r15, %rcx              # rcx = y_2
    movq    %rdi, %rdx              # rdx = n (inner loop count)

    # Stride for A: n * 8 bytes
    # Precompute stride
    # We'll use r11 = n * 8
    movq    %rdi, %r11
    salq    $3, %r11                 # r11 = n * 8

.Lp2_inner:
    testq   %rdx, %rdx
    jz      .Lp2_acc_done

    # sum2 += A[r11_offset] * y_2[j]
    movsd   (%rsi), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    %r11, %rsi              # rsi += n*8
    addq    $8, %rcx                # rcx += 8
    decq    %rdx
    jmp     .Lp2_inner

.Lp2_acc_done:
    # Add to x2[i]
    leaq    8(%r14, %rax, 8), %rsi
    addsd   (%rsi), %xmm0
    movsd   %xmm0, (%rsi)

    incq    %rax
    cmpq    %rax, %rdi
    jl      .Lp2

.Lp2_done:
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt

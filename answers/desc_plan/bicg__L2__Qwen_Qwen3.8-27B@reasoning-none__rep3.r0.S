    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load r pointer from stack
    movq    40(%rsp), %r15   # r pointer (was at +8(%rsp) before pushes)
    
    # Save m and n
    movq    %rdi, %r12       # m
    movq    %rsi, %r13       # n
    # %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # %r15 = r

    # Initialize s to zeros
    # s has m elements
    movq    %r12, %r14
    movapd  %xmm0, %xmm0
    jne     1f
    # m == 0? No, m >= 1 per problem. But let's handle generally.
    # Actually, we'll zero s and then accumulate.
    # But zeroing m doubles might be expensive if m is large. 
    # However, we need s initialized to 0 before adding.
    # Let's zero s first.
    
    # Zero s[0..m-1]
    movq    %rcx, %rbx       # s pointer
    movq    %r12, %r14       # count = m
    movapd  %xmm0, %xmm0
    je      2f
3:
    movupd  %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %r14
    jne     3b
2:
    # Now s is zeroed.

    # Outer loop: i = 0 to n-1
    # %r13 = n (remaining rows)
    je      bicg_done         # if n == 0, skip (though n>=1)
    movq    $0, %r14          # i = 0
4:
    # For row i:
    # Compute A_row = A + i*m
    # We need to update s and compute q[i]
    # Let's compute the row pointer
    # row_ptr = A + i*m*8
    # We can compute this incrementally.
    # Let's keep a pointer to current row.
    # At start of loop, row_ptr = A + i*m*8
    
    # Load r[i]
    leaq    (%r15,%r14,8), %rbx   # r + i*8
    movsd   (%rbx), %xmm0
    movapd  %xmm0, %xmm1
    punpcklqdq %xmm0, %xmm1        # broadcast r[i] to both lanes of xmm1
    # Now %xmm1 contains [r[i], r[i], 0, 0]? No, punpcklqdq interleaves.
    # %xmm0 = [ri, 0] (upper 64 bits are 0 if loaded from scalar? No, movsd loads lower 64 bits, upper is undefined? Actually upper is preserved or zero? It's undefined but typically we want to broadcast).
    # Better: use vpshufd or just use the scalar for the vector multiply later?
    # Actually, for AVX, we want to broadcast to YMM.
    # Let's just use the scalar value in %xmm0 (lower 64 bits is ri).
    # We will broadcast it when needed.
    
    # Initialize accumulator for dot product
    # We'll use %xmm2 for the dot product accumulator (scalar sum, but we can vectorize)
    # Actually, let's use a vector accumulator and reduce at the end.
    movapd  %xmm0, %xmm0   # zero acc
    # We will accumulate in %xmm2
    movapd  %xmm0, %xmm2

    # Inner loop over j, processing 2 doubles at a time (SSE2 width)
    # Since we are using SSE2 for simplicity (AVX would be similar but with YMM), let's stick to SSE2 for the core loop to be safe, or use AVX.
    # The plan said AVX. Let's use AVX for the inner loop.
    # But we already loaded ri into %xmm0. Let's broadcast to YMM.
    vzeroupper
    vmovsd  (%r15,%r14,8), %xmm0   # ri
    vbroadcastsd (%r15,%r14,8), %ymm1  # ymm1 = [ri, ri, ri, ri]
    
    # Pointer to current row of A
    # A is in %rdx. Row i is at A + i*m*8
    leaq    (%rdx,%r14,8), %r12  # Wait, %r12 is m. We need to compute i*m.
    # Let's use a separate register for the row offset.
    # We saved m in %r13? No, %r13 is n. %r12 is m.
    # Let's re-map registers to avoid confusion.
    # %r12 = m, %r13 = n
    # We need to compute A + i*m*8.
    # Let's use %r14 for i (outer loop counter).
    # Compute offset: i * m * 8
    # We can do: leaq 0(%rdx), %rbx  # temp
    # Actually, let's just compute it.
    movq    %r14, %rbx        # i
    imulq   %r12, %rbx        # rbx = i * m
    shlq    $3, %rbx          # rbx = i * m * 8
    leaq    (%rdx,%rbx), %r13 # r13 = A_row pointer (overwriting n, but we can reload or use different reg)
    # We need n for outer loop. Let's use %r11 for n? No, %r11 is caller saved.
    # Let's save n in %r11? No, we should use callee saved.
    # Let's restructure:
    # %r12 = m
    # %r13 = n (keep this)
    # Use %r11 as temp for row pointer? %r11 is caller saved, we can use it freely.
    
    # Let's restart the register allocation inside the loop to be cleaner.
    # Outside loop:
    # %r12 = m, %r13 = n
    # %rdx = A, %rcx = s, %r8 = q, %r9 = p, %r15 = r
    
    # Inner loop:
    # j = 0 to m-1
    # We will process 4 doubles at a time (AVX).
    # Pointers:
    # A_row = %rdx + i*m*8
    # s_ptr = %rcx
    # p_ptr = %r9
    # 
    # Let's compute A_row pointer once.
    # We'll use %r11 for A_row pointer (caller saved, safe to clobber).
    
    # Outer loop body:
    # i is in %r14
    # Compute A_row
    movq    %r14, %r11
    imulq   %r12, %r11      # r11 = i * m
    shlq    $3, %r11        # r11 = i * m * 8
    leaq    (%rdx,%r11), %r11 # r11 = A_row
    
    # Load r[i] and broadcast
    vmovsd  (%r15,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm1  # ymm1 = ri
    
    # Initialize dot product accumulator
    vmovapd %ymm0, %ymm0   # zero
    vmovapd %ymm0, %ymm2   # ymm2 = acc
    
    # Inner loop over j, step 4
    # We need to loop m/4 times, handle tail.
    # Let's use a scalar loop for the tail if m % 4 != 0.
    # For simplicity, let's just do a scalar inner loop? No, vectorize.
    
    # Let's set up the inner loop.
    # j = 0
    # A_row + j*8, s + j*8, p + j*8
    # We'll use %rbx as j*8 offset? Or just use the pointers.
    # Let's use %r10 as the offset (in bytes) for j.
    # Or just use the pointers and increment by 32.
    
    # Let's use %r10 = 0 (offset in elements? or bytes?)
    # Let's use bytes.
    movq    $0, %r10        # offset in bytes, step 32
    # Loop condition: r10 < m*8
    # But m*8 might not be aligned.
    # Let's compute limit = (m/4)*4 * 8
    movq    %r12, %r9       # temp m (we'll clobber p pointer? No, we need p)
    # Let's save p pointer in %r8? No, %r8 is q.
    # Let's use %r11 for p pointer? No, %r11 is A_row.
    # Let's save p in %r10? No, %r10 is offset.
    # Let's just use %r9 for p pointer and be careful.
    # Actually, let's just load p pointer into %r10 temporarily? No.
    
    # Let's simplify: use a scalar loop for the inner loop.
    # This is safer and easier to write correctly.
    # The vectorization is an optimization, but correctness is key.
    # However, the plan asked for vectorization.
    
    # Let's try a scalar inner loop first to ensure correctness.
    # Then we can optimize if needed.
    # Given the constraints, a scalar inner loop is acceptable if it's correct.
    # But let's try to vectorize the s update and dot product.
    
    # Let's do the inner loop with AVX.
    # We'll handle the main part (multiples of 4) and the tail.
    
    # Main part:
    # count = m / 4
    movq    %r12, %r9       # temp = m
    sarq    $2, %r9         # r9 = m / 4
    # Loop r9 times
    # Pointers: A_row, s, p
    # We'll use %rbx = A_row, %rcx = s, %r9 = p (wait, r9 is count)
    # Let's use different registers.
    # %rbx = A_row, %r11 = s (wait, s is %rcx), %r9 = p
    # We'll use %r10 as loop counter (in bytes)
    
    # Let's reset:
    # %r11 = A_row
    # %rcx = s
    # %r9 = p
    # %r8 = q
    # %r15 = r
    # %r12 = m
    # %r13 = n
    # %r14 = i
    
    # Inner loop:
    # We'll use %r10 as the offset in bytes, from 0 to (m/4)*32
    movq    $0, %r10
    # limit = (m/4)*32
    movq    %r12, %r11
    sarq    $2, %r11
    shlq    $5, %r11        # r11 = (m/4)*32
    # Loop
5:
    # Load A_row + r10
    vmovupd (%r11,%r10), %ymm0   # Wait, %r11 is limit, not A_row.
    # Let's use %rbx for A_row pointer.
    # We set %r11 = A_row earlier. Let's re-use %rbx.
    # Actually, let's just use the pointers directly.
    # A_row = %rdx + i*m*8. We computed it in %r11 earlier? No, we overwrote %r11.
    # Let's recompute or keep A_row in a register.
    # Let's use %rbx = A_row.
    
    # Let's redo the outer loop body with clear register usage.
    
    # This is getting messy. Let's restart the code cleanly.

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    40(%rsp), %r15   # r
    movq    %rdi, %r12       # m
    movq    %rsi, %r13       # n
    # %rdx = A, %rcx = s, %r8 = q, %r9 = p

    # Zero s[0..m-1]
    movq    %r12, %rbx       # count = m
    movapd  %xmm0, %xmm0
    je      1f
2:
    movupd  %xmm0, (%rcx,%rbx,8)
    # Wait, rcx is s. We need to zero s[0..m-1]
    # Let's use a pointer.
    movq    %rcx, %r11       # s ptr
    movq    %r12, %r14       # count
    je      1f
3:
    movupd  %xmm0, (%r11)
    addq    $8, %r11
    decq    %r14
    jne     3b
1:
    # Now s is zeroed.

    # Outer loop: i = 0 to n-1
    # %r13 = n
    je      bicg_done
    movq    $0, %r14          # i
4:
    # i = %r14
    # A_row = A + i*m*8
    movq    %r14, %r11
    imulq   %r12, %r11      # r11 = i * m
    shlq    $3, %r11        # r11 = i * m * 8
    leaq    (%rdx,%r11), %r11 # r11 = A_row

    # Load r[i] and broadcast to YMM
    vmovsd  (%r15,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm1  # ymm1 = ri

    # Initialize dot product accumulator
    vzeroupper
    vmovapd %ymm0, %ymm0
    vmovapd %ymm0, %ymm2   # ymm2 = acc

    # Inner loop over j, process 4 at a time
    # Pointers: A_row=%r11, s=%rcx, p=%r9
    # We'll use %rbx as offset in bytes
    movq    $0, %rbx
    # limit = (m/4)*32
    movq    %r12, %r10
    sarq    $2, %r10
    shlq    $5, %r10        # r10 = limit in bytes
    # Loop
5:
    # Load A_row[rbx..rbx+31]
    vmovupd (%r11,%rbx), %ymm0
    # Load s[rbx..rbx+31]
    vmovupd (%rcx,%rbx), %ymm3
    # Load p[rbx..rbx+31]
    vmovupd (%r9,%rbx), %ymm4
    # s += A_row * ri
    vmulpd  %ymm1, %ymm0, %ymm5   # ymm5 = A_row * ri
    vaddpd  %ymm5, %ymm3, %ymm3   # ymm3 = s + A_row * ri
    vmovupd %ymm3, (%rcx,%rbx)    # store s
    # dot product: acc += A_row * p
    vmulpd  %ymm0, %ymm4, %ymm6   # ymm6 = A_row * p
    vaddpd  %ymm6, %ymm2, %ymm2   # ymm2 += A_row * p
    # Advance
    addq    $32, %rbx
    cmpq    %r10, %rbx
    jl      5b
    vzeroupper

    # Handle tail: remaining m%4 elements
    # rem = m % 4
    movq    %r12, %r10
    andq    $3, %r10        # r10 = m % 4
    je      6f
    # Tail loop
    # Start at offset (m/4)*32
    movq    %r12, %r11
    sarq    $2, %r11
    shlq    $5, %r11        # r11 = (m/4)*32
    # j from 0 to rem-1
    movq    $0, %rbx
7:
    # A_row[r11 + rbx*8]
    # s[r11 + rbx*8]
    # p[r11 + rbx*8]
    # ri is in %xmm0 (lower 64 bits)
    movupd  %xmm0, %xmm3   # ri (lower 64 bits)
    # Load A
    movupd  (%r11,%r11,0), %xmm4   # This is wrong. We need A_row + r11 + rbx*8
    # Let's compute the address: A_row + (m/4)*32 + rbx*8
    # We have A_row in %r11? No, %r11 was overwritten.
    # Let's recompute or keep A_row.
    # This is getting messy. Let's just use a scalar loop for the entire inner loop.
    # It's simpler and correct.

    # Let's restart the inner loop with a scalar approach.
    
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    40(%rsp), %r15   # r
    movq    %rdi, %r12       # m
    movq    %rsi, %r13       # n
    # %rdx = A, %rcx = s, %r8 = q, %r9 = p

    # Zero s[0..m-1]
    movq    %rcx, %r11       # s ptr
    movq    %r12, %r14       # count
    movapd  %xmm0, %xmm0
    je      1f
2:
    movupd  %xmm0, (%r11)
    addq    $8, %r11
    decq    %r14
    jne     2b
1:
    # Outer loop: i = 0 to n-1
    je      bicg_done
    movq    $0, %r14          # i
4:
    # i = %r14
    # A_row = A + i*m*8
    movq    %r14, %r11
    imulq   %r12, %r11      # r11 = i * m
    shlq    $3, %r11        # r11 = i * m * 8
    leaq    (%rdx,%r11), %r11 # r11 = A_row

    # Load r[i]
    movsd   (%r15,%r14,8), %xmm0  # xmm0 = ri

    # Dot product accumulator
    movapd  %xmm1, %xmm1
    movapd  %xmm1, %xmm2   # xmm2 = acc = 0

    # Inner loop: j = 0 to m-1
    movq    $0, %rbx        # j
    movq    %r12, %r13      # temp m (we'll restore n later)
    # Wait, %r13 is n. Let's use %r10 for m temp.
    movq    %r12, %r10      # m
5:
    # A_row[j], s[j], p[j]
    # A_row = %r11, s = %rcx, p = %r9
    # offset = j*8
    leaq    (%r11,%rbx,8), %r14   # A_row + j*8
    leaq    (%rcx,%rbx,8), %r15   # s + j*8 (clobbers r ptr! Use different reg)
    # Let's use %r15 for r, so we can't clobber it.
    # Use %rbp? No, %rbp is frame.
    # Let's use %r10 for s pointer temp.
    leaq    (%rcx,%rbx,8), %r10   # s + j*8
    leaq    (%r9,%rbx,8), %r13    # p + j*8 (clobbers n! Use different reg)
    # Let's use %r12 for p pointer temp? No, %r12 is m.
    # This is getting messy. Let's just use direct addressing with index.
    
    # Let's simplify: use a single loop with j, and compute addresses directly.
    
    # Inner loop:
    # j from 0 to m-1
    # We'll use %rbx = j
    # A_row + j*8, s + j*8, p + j*8
    # ri is in %xmm0
    # acc is in %xmm2
    
    # We'll just do:
    #   a = A_row[j]
    #   s[j] += a * ri
    #   acc += a * p[j]
    
    # Let's do it.
    
    # Reset inner loop
    movq    $0, %rbx
    movq    %r12, %r10      # m
    je      6f
5:
    # Load A_row[j]
    leaq    (%r11,%rbx,8), %r14
    movupd  (%r14), %xmm3   # xmm3 = A[j]
    # s[j] += A[j] * ri
    vmulpd  %xmm0, %xmm3, %xmm4   # xmm4 = A[j] * ri
    leaq    (%rcx,%rbx,8), %r14
    movupd  (%r14), %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    vmovupd %xmm5, (%r14)
    # acc += A[j] * p[j]
    leaq    (%r9,%rbx,8), %r14
    movupd  (%r14), %xmm6
    vmulpd  %xmm3, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    # Next
    addq    $1, %rbx
    cmpq    %r10, %rbx
    jl      5b
    vzeroupper

    # Store q[i]
    # q is %r8
    leaq    (%r8,%r14,8), %r11   # q + i*8 (r14 = i)
    movsd   %xmm2, (%r11)

    # Next i
    addq    $1, %r14
    cmpq    %rsi, %r14      # n is in %rsi
    jl      4b

bicg_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg

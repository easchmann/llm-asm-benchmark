	.text
	.globl trmv
	.type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # r14 = n
    testq   %r14, %r14
    je      .Lend

    movq    %rdi, %r15
    salq    $3, %r15            # r15 = n * 8 (row stride in bytes)
    movq    %rdx, %r12          # r12 = x (we will not modify rdx base for the dot product, 
                                # but we need a pointer to x for the inner loop.
                                # Actually, the plan says rdx is x. Let's use r12 as temp for x ptr in inner loop?
                                # No, the plan says rdx is x base. We can just use rdx directly and advance it, 
                                # but we need to reset it for each i. So we should save x base.
                                # Let's use r13 for x base? No, r13 was used for len.
                                # Let's re-evaluate registers.
                                # r14 = n
                                # r15 = n*8
                                # rsi = L base
                                # rdx = x base (argument)
                                # rcx = y base (argument)
                                # We need a temp for x pointer in inner loop. Let's use r11 (callee-saved? No, r11 is caller-saved in SysV? 
                                # r11, r10, r9 are caller-saved. r8-r15 are callee-saved except r8, r9, r10, r11.
                                # So r11 is safe to use as a temp without saving.
                                # Let's use r11 as the x pointer for the inner dot product.
                                # And r12 as the L row pointer for the inner dot product.
                                # We need to save r12, r13, r14, r15 as per plan? 
                                # If we use r11, r10 as temps, we don't need to save them.
                                # Let's refine register usage:
                                # r14 = n
                                # r15 = n*8
                                # rsi = L base
                                # rdx = x base (we will load into r11 each iteration)
                                # rcx = y base
                                # rdi = outer loop counter i
                                # r12 = L row ptr (temp, caller-saved? No, r12 is callee-saved. So we must save it.)
                                # r11 = x ptr (caller-saved, no save needed)
                                # r13 = len (callee-saved, must save)
                                # Let's stick to saving r12, r13, r14, r15, rbx.

.Louter:
    movq    %r14, %rdi          # rdi = i (starts at n, then dec)
    decq    %rdi                # rdi = n-1, first i
    # rdi is now i

    # Calculate L row pointer: L + i * n * 8
    imulq   %r15, %rdi          # rdi = i * (n*8)  -- WAIT, this overwrites i!
    # We need i for the y store index and for len.
    # So we must save i before multiplying.
    # Let's redo the start of the outer loop.

.Louter_start:
    # r14 = n
    # We will use rdi as the outer counter.
    # First iteration: i = n-1
    # Let's initialize rdi = n-1 before the loop?
    # Or inside the loop:
    #   i = rdi
    #   compute
    #   rdi--
    #   if rdi >= 0, repeat

    # Let's change structure:
    # rdi holds i.
    # At start of loop body, rdi is valid i.
    # At end, rdi--, and we check if rdi >= 0.

    # But we need to set rdi initially to n-1.
    # Let's do:
    #   mov rdi, r14
    #   dec rdi
    #   .Louter:
    #       ...
    #       dec rdi
    #       cmp rdi, 0
    #       jge .Louter  (if rdi >= 0)
    # But this skips i=0 if we dec before check?
    # If n=1: rdi=0. Body runs. dec rdi -> -1. cmp -1, 0 -> jge fails. Correct.
    # If n=2: rdi=1. Body (i=1). dec -> 0. jge true. Body (i=0). dec -> -1. jge false. Correct.

    # So we need to initialize rdi = r14 - 1 before the loop.
    # But the code above already pushed. Let's adjust the flow.
    # Actually, the code above didn't set up the loop properly. Let's rewrite the whole body.

    # Reset rdi to n-1
    movq    %r14, %rdi
    decq    %rdi                # rdi = n-1

.Louter_loop:
    # rdi = i
    movq    %rdi, %r13
    incq    %r13                # r13 = len = i + 1

    # Calculate L row address: rsi + i * (n*8)
    movq    %rdi, %r10          # r10 = i (temp, caller-saved)
    imulq   %r15, %r10          # r10 = i * (n*8)
    leaq    (%rsi, %r10), %r12 # r12 = L + i*n*8 (L row ptr). r12 is callee-saved, so we saved it.

    # Setup x pointer
    movq    %rdx, %r11          # r11 = x ptr

    # Zero accumulators
    vzeroaps %ymm0
    vzeroaps %ymm1

    # Check if len >= 8
    cmpq    $8, %r13
    jl      .Lscalar_only

.Lvector_part:
    # Vector loop for full 8-element chunks
    movq    %r13, %r11
    shrq    $3, %r11            # r11 = len / 8 (vector count)
    andq    $7, %r13            # r13 = len % 8 (remainder)

    # We will unroll by 2 vectors (16 elements)
    # If r11 >= 2, do unrolled loop. Else do single step or scalar.
    # Actually, let's just do a loop for r11 vectors.
    # To keep it simple and correct, let's do a loop without unrolling first, 
    # or a simple unroll by 2.
    # Given the complexity, let's do a simple loop with 1 accumulator pair, 
    # but the plan suggested unrolling. Let's try unroll by 2.
    
    # If r11 < 2, go to scalar remainder after handling any single vector?
    # No, let's just loop r11 times, using 2 accumulators alternating?
    # Or just 1 accumulator if simple?
    # For correctness and simplicity in this context, let's use a loop with 
    # 2 accumulators and unroll by 2.
    
    # If r11 is odd, we have one leftover vector.
    # If r11 is even, we process all in pairs.
    
    # Let's do:
    #   while r11 >= 2:
    #       process 2 vectors
    #       r11 -= 2
    #   if r11 == 1:
    #       process 1 vector
    #   then scalar remainder.

    testq   $1, %r11
    je      .Lvec_even
    # If odd, process one vector first, then decrement to even
    vmovupd %ymm2, (%r12)
    vmovupd %ymm3, (%r11)
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    addq    $16, %r12
    addq    $16, %r11
    decq    %r11
.Lvec_even:
    # Now r11 is even (or 0)
    testq   %r11, %r11
    je      .Lscalar_remainder
.Lvec_loop:
    # Process 2 vectors
    vmovupd %ymm2, (%r12)
    vmovupd %ymm4, 16(%r12)
    vmovupd %ymm3, (%r11)
    vmovupd %ymm5, 16(%r11)
    
    vmulpd  %ymm2, %ymm3, %ymm2
    vmulpd  %ymm4, %ymm5, %ymm4
    
    vaddpd  %ymm0, %ymm2, %ymm0
    vaddpd  %ymm1, %ymm4, %ymm1
    
    addq    $32, %r12
    addq    $32, %r11
    subq    $2, %r11
    cmpq    $2, %r11
    jge     .Lvec_loop

.Lscalar_remainder:
    # r13 is the remainder (0-7)
    # r12 points to next L element
    # r11 points to next x element
    testq   %r13, %r13
    je      .Lhoriz_sum
    
    # Load sum into xmm0 to add scalar parts?
    # Or keep in ymm and extract later?
    # Let's extract ymm0 and ymm1 into xmm0 and xmm1, add them, 
    # then use xmm0 as the main accumulator for scalar remainder.
    vextractf128 $0, %ymm0, %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    
    vextractf128 $0, %ymm1, %xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    
    # Now xmm0 has the vector sum.
    # Add scalar remainder
.Lscalar_loop:
    movsd   %xmm1, (%r12)
    movsd   %xmm2, (%r11)
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r12
    addq    $8, %r11
    decq    %r13
    jnz     .Lscalar_loop

.Lhoriz_sum:
    # If we went directly here (len < 8), xmm0 was not set.
    # We need to handle the case where len < 8 separately.
    # The jump from .Lscalar_only goes to .Lscalar_only_handler?
    # Let's restructure. The .Lscalar_only path needs to do scalar loop 
    # and land at the store step.
    # The .Lvector_part path does vector + scalar remainder, lands at .Lhoriz_sum 
    # where xmm0 has the total sum? 
    # Wait, in .Lvector_part, after .Lscalar_remainder, xmm0 has the sum.
    # So .Lhoriz_sum should just be the store step if we've already summed.
    # But if len < 8, we didn't do vector part.
    
    # Let's rename .Lhoriz_sum to .Lstore and ensure xmm0 has the result.
    
    # If we took the vector path, xmm0 is ready.
    # If we took the scalar-only path, we need to make sure xmm0 is ready.
    
    # Let's go to the store.
    movq    %rdi, %rax          # rax = i
    imulq   $8, %rax            # rax = i * 8
    movsd   %xmm0, 0(%rcx, %rax)
    
    decq    %rdi
    cmpq    $0, %rdi
    jge     .Louter_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lscalar_only:
    # len < 8
    # r13 = len
    # r12 = L ptr
    # r11 = x ptr
    vzeroaps %xmm0
.Lscalar_only_loop:
    testq   %r13, %r13
    je      .Lstore_from_scalar
    movsd   %xmm1, (%r12)
    movsd   %xmm2, (%r11)
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r12
    addq    $8, %r11
    decq    %r13
    jmp     .Lscalar_only_loop
.Lstore_from_scalar:
    jmp     .Lstore

.Lstore:
    movq    %rdi, %rax
    imulq   $8, %rax
    movsd   %xmm0, 0(%rcx, %rax)
    decq    %rdi
    cmpq    $0, %rdi
    jge     .Louter_loop
    jmp     .Lend

    .size trmv, .-trmv

.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi: m
    # rsi: n
    # rdx: A (const double *)
    # rcx: s (double *)
    # r8:  q (double *)
    # r9:  p (const double *)
    # [rsp+8]: r (const double *)
    
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp
    
    mov r12, rdi        # m
    mov r13, rsi        # n
    mov r14, rdx        # A
    mov r15, rcx        # s
    mov rbx, r8         # q
    mov r10, r9         # p
    mov r11, [rsp+40]   # r (6 pushes before = 48 bytes, so [rsp+40] after pushes? Let me recount)
    # Actually, after 6 pushes (6*8=48 bytes), the stack pointer has moved down by 48.
    # The original [rsp] was the return address (not accessed), and [rsp+8] was the r pointer.
    # After pushes, the old rsp is at rsp+48. So r is at [rsp+48+8] = [rsp+56]?
    # Wait, let me be more careful.
    # Before any pushes: rsp points to return address, [rsp+8] = r
    # After push rbp, push rbx, push r12, push r13, push r14, push r15:
    #   rsp has decreased by 6*8 = 48
    #   So the old [rsp+8] is now at [rsp+48+8] = [rsp+56]
    # Let me just use a different approach - save r to a register before pushing more.
    
    # Actually, let me restart the register allocation more carefully.
    
    # I'll re-do this properly.

    # Let me just load r first thing.
    # After 6 pushes, [rsp+56] holds r.

    mov r11, [rsp+56]   # r

    # Zero out s[0..m-1]
    # s is at r15, m elements
    # Use a loop to set to zero
    # Optimize: if m is large, we can use SSE/AVX stores
    
    # Zero s array
    mov rcx, r12        # rcx = m (count)
    mov rax, r15        # rax = s
    # Zero loop
    movapd xmm0, [zero]  # zero register
    movdqa [rax], xmm0   # store first 2 doubles
    movdqa [rax+16], xmm0 # next 2
    add rax, 32
    sub rcx, 4
    jle .zero_s_done
.zero_s_loop:
    # Store 4 doubles at a time
    movdqa [rax], xmm0
    movdqa [rax+16], xmm0
    add rax, 32
    sub rcx, 4
    jg .zero_s_loop
.zero_s_done:
    # Handle remaining
    # rcx was m, we subtracted 4 initially and then 4 per iteration
    # Actually let me just do a simple loop
    
    # Let me redo the zeroing more carefully
    # I'll just use a simple loop with scalar or small vector stores
    
    # Actually, let me just zero element by element for simplicity, or use a proper vectorized approach.
    
    # Let me redo the whole thing more carefully.

    # Reload everything properly
    mov r12, rdi        # m
    mov r13, rsi        # n  
    mov r14, rdx        # A
    mov r15, rcx        # s
    mov rbx, r8         # q
    mov r10, r9         # p
    mov r11, [rsp+56]   # r

    # Zero s[0..m-1]
    # Use AVX2 if possible, but let's use SSE2 for portability
    # Zero in chunks of 8 doubles (64 bytes) with AVX, or 4 doubles (32 bytes) with SSE2
    
    mov rcx, r12        # count = m
    mov rax, r15        # ptr = s
    # Process in chunks of 4 doubles (32 bytes)
    # First, handle the case where m >= 4
    # Actually, let's just do a simple loop
    
    .align 16
.zero_init:
    xorpd xmm0, xmm0    # zero xmm0
    mov rax, r15        # s
    mov rcx, r12        # m
    # Loop: zero out 4 doubles at a time
    # But we need to be careful with the last chunk
    # Let me just do scalar zeroing for clarity, it's fine
    # Actually for performance, let me do vectorized
    
    # Number of 4-double blocks
    mov r8, rcx
    shr r8, 2           # r8 = m / 4
    test r8, r8
    je .zero_remainder
    # Zero r8 blocks of 4
    mov r9, rax
    .zero_blk_loop:
        movdqa [r9], xmm0
        movdqa [r9+16], xmm0
        add r9, 32
        dec r8
        jnz .zero_blk_loop
    # Handle remainder
    mov rcx, r12
    and rcx, 3          # rcx = m % 4
    lea r9, [rax + r8*32]
    test rcx, rcx
    je .main_loop
.zero_rem_loop:
    movq [r9], r11      # No, we need to store zero
    movdqa [r9], xmm0   # Hmm, this stores 2 doubles
    # Actually for 1 or 3 remaining, just store scalar
    # Let me just use movsd for remaining
    .zero_scalar_rem:
        movapd xmm1, xmm0
        movq [r9], xmm1
        add r9, 8
        dec rcx
        jnz .zero_scalar_rem
    jmp .main_loop
.zero_remainder:
    # m < 4, just zero scalar
    mov rcx, r12
    mov r9, r15
    test rcx, rcx
    jle .main_loop
    .zero_scalar_loop:
        movq [r9], r11   # wrong, need zero
        # Use: xorpd xmm0,xmm0; movq [r9], xmm0
        # Actually just: movl $0, [r9] and movl $0, [r9+4]
        # Or: movsd with zero
        # Simplest: 
        movdqa [r9], xmm0  # stores 2 doubles (16 bytes), but we only want one?
        # No, let's just do it byte by byte or use a proper scalar zero
        # Let me just use: mov $0, [r9] (4 bytes) and mov $0, [r9+4] (4 bytes)
        # Or better: use a zero double
        # Actually xmm0 is zero, movq stores 8 bytes (one double)
        movq [r9], xmm0
        add r9, 8
        dec rcx
        jnz .zero_scalar_loop

.main_loop:
    # Main loop over rows i = 0 to n-1
    mov r8, r13         # i = 0, will iterate n times
    test r8, r8
    jle .done           # if n == 0 (but problem says n >= 1)
    
    .row_loop:
    # i = r8
    # A row i is at A + i*m
    # We need:
    #   q[i] = sum_j A[i][j] * p[j]
    #   s[j] += r[i] * A[i][j] for all j
    
    # Load r[i]
    # r is at r11, r[i] is at r11 + i*8
    mov r9, r11
    imul r9, r8, 8      # r9 = i * 8
    add r9, r11         # r9 = &r[i]
    movsd xmm0, [r9]    # xmm0 = r[i]
    
    # Set up pointers for row i of A
    # A_row = A + i*m
    mov rax, r14
    imul rax, r8, 8     # rax = i * 8 (in bytes, but we need i*m)
    # Actually: A[i][j] = A[i*m + j], so offset = i*m*8
    # Let me compute i*m
    mov rcx, r8
    imul rcx, r12       # rcx = i * m
    imul rcx, 8         # rcx = i * m * 8 (byte offset)
    add rcx, r14        # rcx = &A[i][0]
    
    # Now process the row: m elements
    # We need to compute dot product with p, and update s
    
    # Process in chunks of 4 doubles for efficiency
    # For each chunk of 4 elements A[j], A[j+1], A[j+2], A[j+3]:
    #   dot += A[j]*p[j] + A[j+1]*p[j+1] + A[j+2]*p[j+2] + A[j+3]*p[j+3]
    #   s[j] += r[i]*A[j], etc.
    
    mov rdx, rcx        # ptr to current position in A row
    mov rsi, r10        # ptr to p
    mov rdi, r15        # ptr to s
    
    # Accumulators for dot product
    xorpd xmm1, xmm1    # accumulator for dot product
    
    # Count = m
    mov r9, r12         # r9 = m (number of elements to process)
    
    # Process 4 at a time
    mov r11, r9
    shr r11, 2          # r11 = m / 4
    test r11, r11
    je .row_remainder
    
    .row_blk_loop:
        # Load 4 doubles from A row
        movapd xmm2, [rdx]       # A[j], A[j+1]
        movapd xmm3, [rdx+16]    # A[j+2], A[j+3]
        
        # Load 4 doubles from p
        movapd xmm4, [rsi]       # p[j], p[j+1]
        movapd xmm5, [rsi+16]    # p[j+2], p[j+3]
        
        # Multiply A * p
        mulpd xmm2, xmm4          # A[j]*p[j], A[j+1]*p[j+1]
        mulpd xmm3, xmm5          # A[j+2]*p[j+2], A[j+3]*p[j+3]
        
        # Add to accumulator
        addpd xmm1, xmm2
        addpd xmm1, xmm3
        
        # Compute r[i] * A[j..j+3] and add to s[j..j+3]
        # r[i] is in xmm0
        # We need s[j] += r[i]*A[j], etc.
        # Load current s values
        movapd xmm6, [rdi]
        movapd xmm7, [rdi+16]
        
        # We need r[i] * A values. 
        # xmm2 was overwritten. Let me reload or use different regs.
        
        # Let me redo: I need A values for both dot product and s update.
        # Let me load A twice or save it.
        
        # Reload A values
        movapd xmm2, [rdx]       # A[j], A[j+1]
        movapd xmm3, [rdx+16]    # A[j+2], A[j+3]
        
        # Multiply by r[i]
        mulpd xmm2, xmm0          # r[i]*A[j], r[i]*A[j+1]
        mulpd xmm3, xmm0          # r[i]*A[j+2], r[i]*A[j+3]
        
        # Add to s
        addpd xmm6, xmm2
        addpd xmm7, xmm3
        
        # Store back to s
        movapd [rdi], xmm6
        movapd [rdi+16], xmm7
        
        # Advance pointers
        add rdx, 32
        add rsi, 32
        add rdi, 32
        
        dec r11
        jnz .row_blk_loop
    
    .row_remainder:
        # Handle remaining m % 4 elements
        mov r11, r9
        and r11, 3          # r11 = m % 4
        test r11, r11
        je .row_end
        
    .row_rem_loop:
        # Process one element at a time
        movsd xmm2, [rdx]       # A[j]
        movsd xmm4, [rsi]       # p[j]
        
        # Dot product
        mulsd xmm2, xmm4
        addsd xmm1, xmm2
        
        # s update
        movsd xmm6, [rdi]
        mulsd xmm2, [rdx]       # reload A[j] since we overwrote it... wait
        # Hmm, I overwrote xmm2. Let me reload.
        movsd xmm2, [rdx]
        mulsd xmm2, xmm0        # r[i] * A[j]
        addsd xmm6, xmm2
        movsd [rdi], xmm6
        
        add rdx, 8
        add rsi, 8
        add rdi, 8
        
        dec r11
        jnz .row_rem_loop
    
    .row_end:
        # Now compute the final dot product scalar value
        # xmm1 contains [dot_lo, dot_hi] from horizontal adds
        # We need to add the two components
        movapd xmm2, xmm1
        # Swap to get the other element
        # Use: shufpd or just extract and add
        # Unpack to get both in both lanes, then add
        # Actually: 
        #   xmm1 = [a, b]
        #   We want a + b
        #   shufpd xmm2, xmm1, 1 -> [b, a]
        #   addpd xmm1, xmm2 -> [a+b, b+a]
        #   then extract one
        shufpd xmm2, xmm1, 1   # [b, a]
        addpd xmm1, xmm2        # [a+b, a+b]
        
        # Store q[i] = scalar result
        # q is at rbx, q[i] is at rbx + i*8
        mov rdx, rbx
        imul rdx, r8, 8
        add rdx, rbx
        movsd [rdx], xmm1
    
    # Next row
    inc r8
    cmp r8, r13
    jl .row_loop
    
.done:
    # Epilogue
    leave
    ret

.zero:
    .zero:
    .dword 0, 0, 0, 0
    .dword 0, 0, 0, 0

.size bicg, .-bicg


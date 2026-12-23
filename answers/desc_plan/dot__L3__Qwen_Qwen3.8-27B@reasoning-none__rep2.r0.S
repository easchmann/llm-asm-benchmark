# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function: double dot(long n, const double *x, const double *y)
# 
# Arguments (System V AMD64 ABI):
#   rdi: pointer to x
#   rsi: pointer to y
#   rdx: n (long)
# 
# Wait, let me re-read the problem. The function signature is:
# double dot(long n, const double *x, const double *y)
# 
# In System V AMD64 ABI for x86-64:
# First argument -> edi (or rdi)
# Second argument -> rsi
# Third argument -> rdx
# 
# So:
#   rdi: n
#   rsi: pointer to x
#   rdx: pointer to y
# 
# Return value: xmm0

    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y
    
    # Save n in a register we can use for loop counting
    # We need to be careful about which registers we clobber
    
    # Use rax for n, and we'll process in chunks of 2 doubles (16 bytes) using SSE2
    # Let's think about this more carefully
    
    # n is in rdi
    # x is in rsi
    # y is in rdx
    
    # We need to handle the case where n might be odd or even
    # Process in chunks of 2 doubles at a time using SSE2
    
    # Move pointers to callee-saved or other registers we can use
    # Actually, let's use registers that are available
    
    # Let me reconsider the register allocation:
    # rdi = n (input)
    # rsi = x (input)
    # rdx = y (input)
    # 
    # We'll use:
    # rax = loop counter (number of 2-double chunks)
    # rcx = remainder (if n is odd, handle 1 more)
    # 
    # For pointers, we can use rsi and rdx directly, incrementing them
    
    # Initialize accumulator to 0
    xorpd xmm0, xmm0
    
    # Get n
    mov rax, rdi
    
    # If n is 0, we could return 0, but the problem says n >= 1
    # Compute number of 2-double chunks: n / 2
    # And remainder: n % 2
    
    # n / 2: we can use shr or idiv, but since n is unsigned-ish (positive), 
    # we can use mov to rcx and divide, or use shifts
    
    # Actually, n is a long (signed 64-bit), but it's >= 1, so positive
    # n / 2: use mov to a register and divide, or use a trick
    
    # Let's use: 
    # rax = n
    # rcx = n % 2 (remainder)
    # rax = n / 2 (number of pairs)
    
    # To compute n/2 and n%2:
    # We can use: 
    #   mov rcx, rax
    #   and rcx, 1       # rcx = n % 2
    #   shr rax, 1       # rax = n / 2
    
    mov rcx, rax
    and rcx, 1
    shr rax, 1
    
    # Now:
    # rax = number of 2-double chunks
    # rcx = 0 or 1 (whether there's a leftover single element)
    # rsi = pointer to x
    # rdx = pointer to y
    
    # Vector loop: process rax pairs of doubles
    test rax, rax
    je .Lskip_vector
    
.Lvector_loop:
    # Load 2 doubles from x (16 bytes)
    movupd xmm1, (rsi)
    # Load 2 doubles from y (16 bytes)
    movupd xmm2, (rdx)
    # Multiply element-wise
    mulpd xmm1, xmm2
    # Add to accumulator
    addpd xmm0, xmm1
    # Advance pointers by 16 bytes (2 doubles)
    add rsi, 16
    add rdx, 16
    # Decrement loop counter
    dec rax
    jne .Lvector_loop
    
.Lskip_vector:
    # Handle the single remaining element if rcx == 1
    test rcx, rcx
    je .Ldone
    
    # Load one double from x
    movsd xmm1, (rsi)
    # Load one double from y
    movsd xmm2, (rdx)
    # Multiply
    mulsd xmm1, xmm2
    # Add to accumulator
    addsd xmm0, xmm1
    
.Ldone:
    # Return value in xmm0
    ret

    .size dot, .-dot

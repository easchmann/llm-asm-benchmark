    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # We need to compute prefix sum: out[i] = sum(a[0..i])
    
    # Initialize running sum to 0
    xor     rax, rax        # rax = 0 (running sum)
    xor     rcx, rcx        # rcx = 0 (index i)
    
    # Loop while i < n
.Loop:
    cmp     rcx, rdi
    jge     .Done
    
    # Load a[i] and add to running sum
    mov     r8, [rsi + rcx*8]   # r8 = a[i]
    add     rax, r8              # rax = rax + a[i]
    
    # Store running sum to out[i]
    mov     [rdx + rcx*8], rax   # out[i] = rax
    
    # Increment index
    inc     rcx
    jmp     .Loop

.Done:
    ret
    .size prefix_sum, .-prefix_sum

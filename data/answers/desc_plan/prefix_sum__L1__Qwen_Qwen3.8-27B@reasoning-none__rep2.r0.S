.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    # Save callee-saved register rbx which we'll use for the running sum
    push rbx
    
    # Initialize running sum to 0
    mov rbx, 0
    
    # Initialize loop counter i = 0
    mov r8, 0
    
.Lloop:
    # Check if i < n
    cmp r8, rdi
    jge .Lend
    
    # Load a[i]
    mov rax, [rsi]
    
    # Update running sum: s = s + a[i]
    add rbx, rax
    
    # Store out[i] = s
    mov [rdx], rbx
    
    # Advance pointers
    add rsi, 8
    add rdx, 8
    
    # Increment index
    inc r8
    
    jmp .Lloop

.Lend:
    # Restore rbx
    pop rbx
    
    # Return
    ret

.size prefix_sum, .-prefix_sum

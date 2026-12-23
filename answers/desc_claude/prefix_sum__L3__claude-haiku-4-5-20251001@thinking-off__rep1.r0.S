.globl prefix_sum
.text

prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .done
    
    # Initialize accumulator
    xor %rax, %rax          # sum = 0
    xor %rcx, %rcx          # i = 0
    
.loop:
    # Load a[i]
    mov (%rsi, %rcx, 8), %r8
    
    # Add to running sum
    add %r8, %rax
    
    # Store sum in out[i]
    mov %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    inc %rcx
    
    # Check if we've processed all elements
    cmp %rcx, %rdi
    jg .loop
    
.done:
    ret

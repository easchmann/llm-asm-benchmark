.globl histogram
histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist
    
    # Initialize counter for zeroing loop
    xorq %r8, %r8
    
    # Zero out hist array
.zero_loop:
    cmpq %rdx, %r8
    jge .histogram_loop_start
    
    movq $0, (%rcx, %r8, 8)
    addq $1, %r8
    jmp .zero_loop
    
    # Initialize counter for histogram loop
.histogram_loop_start:
    xorq %r9, %r9
    
    # Process data array and update histogram
.histogram_loop:
    cmpq %rdi, %r9
    jge .done
    
    # Load data[r9] into r10
    movq (%rsi, %r9, 8), %r10
    
    # Increment hist[data[r9]]
    addq $1, (%rcx, %r10, 8)
    
    # Increment counter
    addq $1, %r9
    jmp .histogram_loop
    
.done:
    ret

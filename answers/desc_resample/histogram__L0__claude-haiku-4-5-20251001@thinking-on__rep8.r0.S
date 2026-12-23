.globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Initialize hist array to 0
    xorq %r8, %r8
    vpxor %ymm0, %ymm0, %ymm0
    
init_loop:
    cmpq %rdx, %r8
    jge init_done
    
    movq %rdx, %r10
    subq %r8, %r10
    cmpq $4, %r10
    jl init_one
    
    # Clear 4 qwords (32 bytes) at once using AVX2
    vmovdqu %ymm0, (%rcx, %r8, 8)
    addq $4, %r8
    jmp init_loop
    
init_one:
    # Clear remaining qwords
    movq $0, (%rcx, %r8, 8)
    addq $1, %r8
    jmp init_loop
    
init_done:
    # For each data[i], increment hist[data[i]]
    xorq %r9, %r9
    
data_loop:
    cmpq %rdi, %r9
    jge data_done
    
    movq (%rsi, %r9, 8), %r10
    incq (%rcx, %r10, 8)
    addq $1, %r9
    jmp data_loop
    
data_done:
    ret

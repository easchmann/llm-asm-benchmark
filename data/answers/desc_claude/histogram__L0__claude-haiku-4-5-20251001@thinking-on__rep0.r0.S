.section .text
.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data pointer
    # rdx = nbins (number of bins)
    # rcx = hist pointer
    
    # Initialize hist array to zeros using SSE2
    pxor %xmm0, %xmm0               # xmm0 = 0 (16 bytes of zeros)
    xorq %r8, %r8                   # r8 = 0 (bin counter)
    
init_loop:
    movq %rdx, %r9                  # r9 = nbins
    subq %r8, %r9                   # r9 = nbins - r8 (remaining bins)
    cmpq $2, %r9                    # check if we can write 2 qwords
    jl init_single
    
    # Write 2 qwords (16 bytes) using SSE2
    movdqu %xmm0, (%rcx, %r8, 8)
    addq $2, %r8
    jmp init_loop
    
init_single:
    cmpq %rdx, %r8                  # check if r8 >= nbins
    jge init_done
    
    # Write single qword
    movq $0, (%rcx, %r8, 8)
    incq %r8
    jmp init_single
    
init_done:
    # Now count occurrences in data array
    xorq %r8, %r8                   # r8 = 0 (data counter)
    
count_loop:
    cmpq %rdi, %r8                  # check if r8 >= n
    jge count_done
    
    movq (%rsi, %r8, 8), %rax       # rax = data[r8]
    incq (%rcx, %rax, 8)            # hist[data[r8]]++
    incq %r8
    jmp count_loop
    
count_done:
    ret

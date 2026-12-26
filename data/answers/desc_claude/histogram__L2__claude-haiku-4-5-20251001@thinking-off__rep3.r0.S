.globl histogram

histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of data elements)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram array)
    
    # First, clear the histogram array
    # We need to set all nbins elements to 0
    
    xor rax, rax            # rax = 0
    xor r8, r8              # r8 = loop counter for clearing
    
    # Clear histogram: hist[i] = 0 for all i in [0, nbins)
    cmp rdx, 0
    jle .hist_clear_done
    
.hist_clear_loop:
    mov qword ptr [rcx + r8*8], 0
    add r8, 1
    cmp r8, rdx
    jl .hist_clear_loop
    
.hist_clear_done:
    # Now process the data array
    # For each element data[i], increment hist[data[i]]
    
    xor r8, r8              # r8 = loop counter for data
    cmp rdi, 0
    jle .hist_process_done
    
.hist_process_loop:
    # Load data[i]
    mov r9, [rsi + r8*8]    # r9 = data[i]
    
    # Increment hist[data[i]]
    # hist[r9] += 1
    add qword ptr [rcx + r9*8], 1
    
    add r8, 1
    cmp r8, rdi
    jl .hist_process_loop
    
.hist_process_done:
    ret

.globl histogram
histogram:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in data)
    # rsi = data (pointer to array of n longs)
    # rdx = nbins (number of histogram bins)
    # rcx = hist (pointer to array of nbins longs)
    
    # Phase 1: Zero out the histogram using AVX2
    vpxor ymm0, ymm0, ymm0     # ymm0 = 0 (256 bits)
    xor rax, rax               # rax = byte offset
    
    # Compute total bytes to zero
    mov r8, rdx
    shl r8, 3                  # r8 = nbins * 8
    
    # Compute number of full 32-byte chunks
    mov r9, r8
    shr r9, 5                  # r9 = r8 / 32
    shl r9, 5                  # r9 = (r8 / 32) * 32
    
    # Write 32-byte chunks
zero_avx2:
    cmp rax, r9
    jge zero_scalar
    vmovdqa [rcx + rax], ymm0
    add rax, 32
    jmp zero_avx2
    
    # Write remaining bytes in 8-byte chunks
zero_scalar:
    cmp rax, r8
    jge populate
    mov qword ptr [rcx + rax], 0
    add rax, 8
    jmp zero_scalar
    
    # Phase 2: Populate the histogram
populate:
    xor rax, rax               # rax = element counter
    
populate_loop:
    cmp rax, rdi
    jge done
    
    # Load data[rax] into r8
    mov r8, [rsi + rax*8]
    
    # Increment hist[data[rax]]
    add qword ptr [rcx + r8*8], 1
    
    inc rax
    jmp populate_loop
    
done:
    ret

.globl histogram
.text

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Zero out hist array
    xor rax, rax
    test rdx, rdx
    jz .done_zero
    mov r8, rcx
    mov r9, rdx
    shl r9, 3          # nbins * 8 bytes
    xor r10, r10
.zero_loop:
    movq [r8 + r10], rax
    add r10, 8
    cmp r10, r9
    jb .zero_loop
    
.done_zero:
    # Check if n == 0
    test rdi, rdi
    jz .done
    
    # Process data elements
    xor r8, r8          # i = 0
    
    # Main loop - process 8 elements at a time when possible
    mov r9, rdi
    and r9, -8          # r9 = n rounded down to multiple of 8
    test r9, r9
    jz .scalar_loop
    
    # Vector loop for 8 elements at a time
.vector_loop:
    cmp r8, r9
    jge .scalar_loop
    
    # Load 8 data values
    vmovdqu ymm0, [rsi + r8*8]
    
    # Process each element in the vector
    # We'll extract each element and update hist
    vpextrq rax, xmm0, 0
    incq [rcx + rax*8]
    vpextrq rax, xmm0, 1
    incq [rcx + rax*8]
    vpextrq rax, xmm1, 0
    incq [rcx + rax*8]
    vpextrq rax, xmm1, 1
    incq [rcx + rax*8]
    vextracti128 xmm2, ymm0, 1
    vpextrq rax, xmm2, 0
    incq [rcx + rax*8]
    vpextrq rax, xmm2, 1
    incq [rcx + rax*8]
    vpextrq rax, xmm3, 0
    incq [rcx + rax*8]
    vpextrq rax, xmm3, 1
    incq [rcx + rax*8]
    
    add r8, 8
    jmp .vector_loop
    
.scalar_loop:
    cmp r8, rdi
    jge .done
    
    mov rax, [rsi + r8*8]
    incq [rcx + rax*8]
    inc r8
    jmp .scalar_loop
    
.done:
    ret
    
.size histogram, .-histogram

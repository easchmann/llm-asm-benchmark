.globl mm3
.text

mm3:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save dimensions on stack
    push rdx   # nk
    push rcx   # nl
    push r8    # nm
    push rsi   # nj
    push rdi   # ni
    
    # Load array pointers
    mov r10, [rsp + 88]   # A
    mov r11, [rsp + 96]   # B
    mov r12, [rsp + 104]  # F
    mov r13, [rsp + 112]  # C
    mov r14, [rsp + 120]  # D
    mov r15, [rsp + 128]  # G
    
    # Phase 1: E = A * B (ni x nk * nk x nj -> ni x nj)
    xor eax, eax
loop1_i:
    cmp eax, [rsp]        # ni
    jge done1_i
    
    xor ebx, ebx
loop1_j:
    cmp ebx, [rsp + 8]    # nj
    jge done1_j
    
    pxor xmm0, xmm0
    xor ecx, ecx
loop1_k:
    cmp ecx, [rsp + 32]   # nk
    jge done1_k
    
    mov edx, eax
    imul edx, [rsp + 32]
    add edx, ecx
    movsd xmm1, [r10 + rdx*8]
    
    mov edx, ecx
    imul edx, [rsp + 8]
    add edx, ebx
    movsd xmm2, [r11 + rdx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc ecx
    jmp loop1_k
done1_k:
    
    mov edx, eax
    imul edx, [rsp + 8]
    add edx, ebx
    movsd [r9 + rdx*8], xmm0
    
    inc ebx
    jmp loop1_j
done1_j:
    
    inc eax
    jmp loop1_i
done1_i:
    
    # Phase 2: F = C * D (nj x nm * nm x nl -> nj x nl)
    xor eax, eax
loop2_i:
    cmp eax, [rsp + 8]    # nj
    jge done2_i
    
    xor ebx, ebx
loop2_j:
    cmp ebx, [rsp + 24]   # nl
    jge done2_j
    
    pxor xmm0, xmm0
    xor ecx, ecx
loop2_k:
    cmp ecx, [rsp + 16]   # nm
    jge done2_k
    
    mov edx, eax
    imul edx, [rsp + 16]
    add edx, ecx
    movsd xmm1, [r13 + rdx*8]
    
    mov edx, ecx
    imul edx, [rsp + 24]
    add edx, ebx
    movsd xmm2, [r14 + rdx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc ecx
    jmp loop2_k
done2_k:
    
    mov edx, eax
    imul edx, [rsp + 24]
    add edx, ebx
    movsd [r12 + rdx*8], xmm0
    
    inc ebx
    jmp loop2_j
done2_j:
    
    inc eax
    jmp loop2_i
done2_i:
    
    # Phase 3: G = E * F (ni x nj * nj x nl -> ni x nl)
    xor eax, eax
loop3_i:
    cmp eax, [rsp]        # ni
    jge done3_i
    
    xor ebx, ebx
loop3_j:
    cmp ebx, [rsp + 24]   # nl
    jge done3_j
    
    pxor xmm0, xmm0
    xor ecx, ecx
loop3_k:
    cmp ecx, [rsp + 8]    # nj
    jge done3_k
    
    mov edx, eax
    imul edx, [rsp + 8]
    add edx, ecx
    movsd xmm1, [r9 + rdx*8]
    
    mov edx, ecx
    imul edx, [rsp + 24]
    add edx, ebx
    movsd xmm2, [r12 + rdx*8]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc ecx
    jmp loop3_k
done3_k:
    
    mov edx, eax
    imul edx, [rsp + 24]
    add edx, ebx
    movsd [r15 + rdx*8], xmm0
    
    inc ebx
    jmp loop3_j
done3_j:
    
    inc eax
    jmp loop3_i
done3_i:
    
    # Clean up and restore registers
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

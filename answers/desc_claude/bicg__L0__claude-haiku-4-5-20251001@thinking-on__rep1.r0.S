.globl bicg
.text
bicg:
    push rbx
    
    # Get r pointer from stack (at [rsp + 16] after push rbx)
    mov r10, [rsp + 16]
    
    # Initialize s[0..m-1] = 0.0
    pxor xmm0, xmm0
    
    test rdi, rdi
    jz .skip_init_s
    
    xor rax, rax
.init_s_loop:
    movsd [rcx + rax*8], xmm0
    inc rax
    cmp rax, rdi
    jl .init_s_loop

.skip_init_s:
    test rsi, rsi
    jz .done
    
    xor rbx, rbx
.row_loop:
    cmp rbx, rsi
    jge .done
    
    # Initialize q[i] = 0.0
    movsd [r8 + rbx*8], xmm0
    
    # Load r[i]
    movsd xmm1, [r10 + rbx*8]
    
    xor rax, rax
.col_loop:
    cmp rax, rdi
    jge .next_row
    
    # Compute A matrix index: i*m + j
    mov r11, rbx
    imul r11, rdi
    add r11, rax
    
    # Load A[i*m + j]
    movsd xmm2, [rdx + r11*8]
    
    # Update s[j] += r[i] * A[i*m + j]
    movsd xmm3, xmm1
    mulsd xmm3, xmm2
    addsd xmm3, [rcx + rax*8]
    movsd [rcx + rax*8], xmm3
    
    # Update q[i] += A[i*m + j] * p[j]
    movsd xmm4, xmm2
    mulsd xmm4, [r9 + rax*8]
    addsd xmm4, [r8 + rbx*8]
    movsd [r8 + rbx*8], xmm4
    
    inc rax
    jmp .col_loop
    
.next_row:
    inc rbx
    jmp .row_loop
    
.done:
    pop rbx
    ret

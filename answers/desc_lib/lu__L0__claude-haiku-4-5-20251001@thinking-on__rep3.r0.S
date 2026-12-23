.globl lu

lu:
    xor r8, r8           # info = 0
    xor r9, r9           # k = 0
    cmp rdi, 0
    jle .Ldone
    
.Louter_k_loop:
    cmp r9, rdi
    jge .Ldone
    
    # Find pivot row: p = k initially, then find p with max |A[p*n+k]|
    mov r10, r9          # p = k
    mov r11, r9
    inc r11              # i = k + 1
    
    # Prepare absolute value mask
    mov rcx, 0x7fffffffffffffff
    
.Lpivot_search:
    cmp r11, rdi
    jge .Lpivot_found
    
    # Compare |A[p*n+k]| with |A[i*n+k]|
    mov rax, r10
    imul rax, rdi
    add rax, r9
    movsd xmm0, [rsi + rax*8]  # A[p*n+k]
    
    mov rax, r11
    imul rax, rdi
    add rax, r9
    movsd xmm1, [rsi + rax*8]  # A[i*n+k]
    
    # Get absolute values by clearing sign bit
    movq rax, xmm0
    and rax, rcx
    movq xmm2, rax      # |A[p*n+k]|
    
    movq rax, xmm1
    and rax, rcx
    movq xmm3, rax      # |A[i*n+k]|
    
    ucomisd xmm3, xmm2
    jbe .Lno_pivot_update
    mov r10, r11         # p = i
    
.Lno_pivot_update:
    inc r11
    jmp .Lpivot_search
    
.Lpivot_found:
    mov [rdx + r9*8], r10  # ipiv[k] = p
    
    # Get pivot element A[p*n+k]
    mov rax, r10
    imul rax, rdi
    add rax, r9
    movsd xmm0, [rsi + rax*8]
    
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    je .Lpivot_zero
    
    # Swap rows k and p if necessary
    cmp r10, r9
    je .Lskip_row_swap
    
    xor rax, rax         # j = 0
.Lswap_loop:
    cmp rax, rdi
    jge .Lswap_done
    
    mov r11, r9
    imul r11, rdi
    add r11, rax         # r11 = k*n+j
    
    mov rcx, r10
    imul rcx, rdi
    add rcx, rax         # rcx = p*n+j
    
    movsd xmm0, [rsi + r11*8]
    movsd xmm1, [rsi + rcx*8]
    movsd [rsi + rcx*8], xmm0
    movsd [rsi + r11*8], xmm1
    
    inc rax
    jmp .Lswap_loop
    
.Lswap_done:
.Lskip_row_swap:
    
    # Divide A[i*n+k] by A[k*n+k]
    mov rax, r9
    imul rax, rdi
    add rax, r9
    movsd xmm1, [rsi + rax*8]  # A[k*n+k]
    
    mov r11, r9
    inc r11
.Ldiv_loop:
    cmp r11, rdi
    jge .Ldiv_done
    
    mov rax, r11
    imul rax, rdi
    add rax, r9
    
    movsd xmm0, [rsi + rax*8]
    divsd xmm0, xmm1
    movsd [rsi + rax*8], xmm0
    
    inc r11
    jmp .Ldiv_loop
    
.Ldiv_done:
    jmp .Lupdate_submatrix
    
.Lpivot_zero:
    cmp r8, 0
    jne .Lskip_info_update
    mov r8, r9
    inc r8
    
.Lskip_info_update:
.Lupdate_submatrix:
    
    # A[i*n+j] -= A[i*n+k] * A[k*n+j]
    mov r11, r9
    inc r11
.Lsubmat_i_loop:
    cmp r11, rdi
    jge .Lsubmat_i_done
    
    mov rcx, r9
    inc rcx
.Lsubmat_j_loop:
    cmp rcx, rdi
    jge .Lsubmat_j_next_i
    
    mov rax, r11
    imul rax, rdi
    add rax, r9
    movsd xmm0, [rsi + rax*8]  # A[i*n+k]
    
    mov rax, r9
    imul rax, rdi
    add rax, rcx
    movsd xmm1, [rsi + rax*8]  # A[k*n+j]
    
    mulsd xmm0, xmm1
    
    mov rax, r11
    imul rax, rdi
    add rax, rcx
    movsd xmm1, [rsi + rax*8]  # A[i*n+j]
    
    subsd xmm1, xmm0
    movsd [rsi + rax*8], xmm1
    
    inc rcx
    jmp .Lsubmat_j_loop
    
.Lsubmat_j_next_i:
    inc r11
    jmp .Lsubmat_i_loop
    
.Lsubmat_i_done:
    
    inc r9
    jmp .Louter_k_loop
    
.Ldone:
    mov rax, r8
    ret

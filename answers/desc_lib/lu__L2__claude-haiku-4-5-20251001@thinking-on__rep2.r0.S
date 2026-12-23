.globl lu
lu:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi          # r12 = n
    mov r13, rsi          # r13 = A
    mov r14, rdx          # r14 = ipiv
    xor r15, r15          # r15 = return value (0 or k+1)
    
    # Mask for absolute value: 0x7fffffffffffffff (sign bit = 0)
    mov r10, 0x7fffffffffffffff
    movq xmm7, r10
    
    xor r8, r8            # r8 = k (outer loop counter)
    
.Louter_loop:
    cmp r8, r12
    jge .Ldone
    
    # Find pivot: search for max |A[i,k]| where i >= k
    mov r9, r8            # r9 = pivot_row = k
    
    # Get initial max value |A[k,k]|
    mov rax, r8
    imul rax, r12
    add rax, r8           # rax = k*n + k
    movsd xmm0, [r13 + rax*8]
    pand xmm0, xmm7
    movapd xmm1, xmm0     # xmm1 = max absolute value
    
    # Search rows k+1 to n-1
    mov r10, r8
    add r10, 1
    
.Lpivot_search:
    cmp r10, r12
    jge .Lpivot_found
    
    mov rax, r10
    imul rax, r12
    add rax, r8           # rax = i*n + k
    movsd xmm0, [r13 + rax*8]
    pand xmm0, xmm7
    comisd xmm0, xmm1
    jbe .Lpivot_skip
    movapd xmm1, xmm0
    mov r9, r10
    
.Lpivot_skip:
    add r10, 1
    jmp .Lpivot_search
    
.Lpivot_found:
    mov [r14 + r8*8], r9  # ipiv[k] = pivot_row
    
    # Check if pivot is zero
    xorpd xmm0, xmm0
    comisd xmm1, xmm0
    je .Lpivot_is_zero
    
    # Non-zero pivot: swap rows k and pivot_row if needed
    cmp r8, r9
    je .Lno_swap
    
    mov r10, r8           # Start swap from column k
.Lswap_loop:
    cmp r10, r12
    jge .Lno_swap
    
    mov rax, r8
    imul rax, r12
    add rax, r10          # A[k, j]
    mov rcx, r9
    imul rcx, r12
    add rcx, r10          # A[pivot_row, j]
    
    movsd xmm0, [r13 + rax*8]
    movsd xmm1, [r13 + rcx*8]
    movsd [r13 + rcx*8], xmm0
    movsd [r13 + rax*8], xmm1
    
    add r10, 1
    jmp .Lswap_loop
    
.Lno_swap:
    # Get pivot element A[k,k]
    mov rax, r8
    imul rax, r12
    add rax, r8
    movsd xmm3, [r13 + rax*8]
    
    # Divide column k (below diagonal) by pivot
    mov r10, r8
    add r10, 1
    
.Ldivide_loop:
    cmp r10, r12
    jge .Lupdate_section
    
    mov rax, r10
    imul rax, r12
    add rax, r8           # A[i, k]
    movsd xmm0, [r13 + rax*8]
    divsd xmm0, xmm3
    movsd [r13 + rax*8], xmm0
    
    add r10, 1
    jmp .Ldivide_loop
    
.Lpivot_is_zero:
    # Save k+1 as return value if this is the first zero pivot
    cmp r15, 0
    jne .Lupdate_section
    mov r15, r8
    add r15, 1
    
.Lupdate_section:
    # Update A[i,j] -= A[i,k] * A[k,j] for i,j > k
    mov r10, r8
    add r10, 1            # j starts at k+1
    
.Lupdate_col_loop:
    cmp r10, r12
    jge .Louter_next
    
    mov r11, r8
    add r11, 1            # i starts at k+1
    
.Lupdate_row_loop:
    cmp r11, r12
    jge .Lupdate_col_next
    
    mov rax, r11
    imul rax, r12
    add rax, r10          # A[i,j]
    movsd xmm0, [r13 + rax*8]
    
    mov rbx, r11
    imul rbx, r12
    add rbx, r8           # A[i,k]
    movsd xmm1, [r13 + rbx*8]
    
    mov rcx, r8
    imul rcx, r12
    add rcx, r10          # A[k,j]
    movsd xmm2, [r13 + rcx*8]
    
    mulsd xmm1, xmm2      # A[i,k] * A[k,j]
    subsd xmm0, xmm1      # A[i,j] - A[i,k] * A[k,j]
    movsd [r13 + rax*8], xmm0
    
    add r11, 1
    jmp .Lupdate_row_loop
    
.Lupdate_col_next:
    add r10, 1
    jmp .Lupdate_col_loop
    
.Louter_next:
    add r8, 1
    jmp .Louter_loop
    
.Ldone:
    mov rax, r15
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

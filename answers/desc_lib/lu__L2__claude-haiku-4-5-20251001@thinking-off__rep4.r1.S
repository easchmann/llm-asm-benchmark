.global lu
.section .text

# x86-64 LU decomposition with partial pivoting
# Arguments (System V calling convention):
#   rdi = n (long)
#   rsi = A (double *)
#   rdx = ipiv (long *)
#
# Returns: rax = first zero pivot index + 1, or 0 if none

lu:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # rdi = n
    # rsi = A
    # rdx = ipiv
    
    # Setup registers
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = A
    mov r14, rdx        # r14 = ipiv
    xor r15, r15        # r15 = k (current column)
    xor rax, rax        # rax = return value (0 if no zero pivot)
    
    # Main loop: for k = 0 to n-1
.loop_k:
    cmp r15, r12
    jge .done
    
    # Find pivot: max |A[i][k]| for i >= k
    mov r8, r15         # r8 = max_idx = k
    mov r10, r15
    imul r10, r12
    add r10, r15
    movsd xmm0, [r13 + r10*8]  # Load A[k][k]
    call fabs_xmm0
    movsd xmm1, xmm0    # xmm1 = max_val = |A[k][k]|
    
    mov r9, r15
    inc r9              # r9 = i = k+1
    
.loop_pivot:
    cmp r9, r12
    jge .pivot_found
    
    # Load A[i][k]
    mov r10, r9
    imul r10, r12
    add r10, r15
    movsd xmm2, [r13 + r10*8]
    call fabs_xmm2
    
    # Compare |A[i][k]| with current max
    ucomisd xmm2, xmm1
    jbe .skip_update_pivot
    
    mov r8, r9
    movsd xmm1, xmm2
    
.skip_update_pivot:
    inc r9
    jmp .loop_pivot
    
.pivot_found:
    # ipiv[k] = r8
    mov [r14 + r15*8], r8
    
    # Check if pivot is zero
    ucomisd xmm1, xmm1  # NaN check
    jne .pivot_nonzero
    
    # Pivot is zero - continue to next column
    mov rax, r15
    inc rax
    jmp .next_k
    
.pivot_nonzero:
    # Swap rows k and ipiv[k] if needed
    cmp r8, r15
    je .no_swap
    
    # Swap rows
    xor r9, r9          # r9 = j
.swap_loop:
    cmp r9, r12
    jge .swap_done
    
    mov r10, r15
    imul r10, r12
    add r10, r9         # r10 = k*n + j
    
    mov r11, r8
    imul r11, r12
    add r11, r9         # r11 = ipiv[k]*n + j
    
    movsd xmm0, [r13 + r10*8]
    movsd xmm1, [r13 + r11*8]
    movsd [r13 + r10*8], xmm1
    movsd [r13 + r11*8], xmm0
    
    inc r9
    jmp .swap_loop
    
.swap_done:
.no_swap:
    # Get pivot value
    mov r9, r15
    imul r9, r12
    add r9, r15
    movsd xmm0, [r13 + r9*8]
    
    # Divide column by pivot
    mov r9, r15
    inc r9              # r9 = i = k+1
    
.divide_loop:
    cmp r9, r12
    jge .divide_done
    
    mov r10, r9
    imul r10, r12
    add r10, r15        # r10 = i*n + k
    
    movsd xmm1, [r13 + r10*8]
    divsd xmm1, xmm0
    movsd [r13 + r10*8], xmm1
    
    inc r9
    jmp .divide_loop
    
.divide_done:
    # Update submatrix
    mov r9, r15
    inc r9              # r9 = i = k+1
    
.update_i:
    cmp r9, r12
    jge .update_done
    
    mov r10, r15
    inc r10             # r10 = j = k+1
    
.update_j:
    cmp r10, r12
    jge .update_i_next
    
    # A[i][j] -= A[i][k] * A[k][j]
    mov r11, r9
    imul r11, r12
    add r11, r15        # r11 = i*n + k (A[i][k])
    movsd xmm0, [r13 + r11*8]
    
    mov r11, r15
    imul r11, r12
    add r11, r10        # r11 = k*n + j (A[k][j])
    movsd xmm1, [r13 + r11*8]
    
    mulsd xmm0, xmm1
    
    mov r11, r9
    imul r11, r12
    add r11, r10        # r11 = i*n + j (A[i][j])
    movsd xmm2, [r13 + r11*8]
    subsd xmm2, xmm0
    movsd [r13 + r11*8], xmm2
    
    inc r10
    jmp .update_j
    
.update_i_next:
    inc r9
    jmp .update_i
    
.update_done:
.next_k:
    inc r15
    jmp .loop_k
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Helper: compute absolute value of xmm0 (double)
fabs_xmm0:
    movsd xmm1, [rip + .abs_mask]
    andpd xmm0, xmm1
    ret

# Helper: compute absolute value of xmm2 (double)
fabs_xmm2:
    movsd xmm3, [rip + .abs_mask]
    andpd xmm2, xmm3
    ret

.section .data
.align 8
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF

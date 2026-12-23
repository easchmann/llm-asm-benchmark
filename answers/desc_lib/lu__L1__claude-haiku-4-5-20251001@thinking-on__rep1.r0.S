.section .text
.globl lu

lu:
    # Arguments: rdi=n, rsi=A (double*), rdx=ipiv (long*)
    # Returns: rax=info (0=success, k+1=singular at column k)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = A
    mov r14, rdx        # r14 = ipiv
    xor r15, r15        # r15 = info = 0
    xor rbx, rbx        # rbx = k = 0
    
.loop_k:
    cmp rbx, r12
    jge .loop_k_end
    
    # Find pivot: p = argmax(|A[i][k]|) for i >= k
    mov r8, rbx         # r8 = p = k initially
    
    # Get |A[k][k]|
    mov rax, rbx
    imul rax, r12
    add rax, rbx
    movsd xmm0, [r13 + rax*8]
    movabs rcx, 0x7fffffffffffffff
    movq xmm1, rcx
    andpd xmm0, xmm1
    movsd xmm2, xmm0    # xmm2 = |A[k][k]|
    
    mov r9, rbx
    inc r9              # r9 = i = k+1
    
.find_pivot:
    cmp r9, r12
    jge .pivot_found
    
    mov rax, r9
    imul rax, r12
    add rax, rbx
    movsd xmm0, [r13 + rax*8]
    movabs rcx, 0x7fffffffffffffff
    movq xmm1, rcx
    andpd xmm0, xmm1
    
    ucomisd xmm0, xmm2
    jbe .pivot_next
    
    movsd xmm2, xmm0
    mov r8, r9
    
.pivot_next:
    inc r9
    jmp .find_pivot
    
.pivot_found:
    # ipiv[k] = p
    mov [r14 + rbx*8], r8
    
    # Get A[p][k]
    mov rax, r8
    imul rax, r12
    add rax, rbx
    movsd xmm0, [r13 + rax*8]
    
    xorpd xmm1, xmm1
    ucomisd xmm0, xmm1
    je .zero_piv
    
    # Swap rows k and p if needed
    cmp r8, rbx
    je .after_swap
    
    xor r9, r9          # j = 0
.swap_loop:
    cmp r9, r12
    jge .after_swap
    
    mov rax, rbx
    imul rax, r12
    add rax, r9
    mov rcx, r8
    imul rcx, r12
    add rcx, r9
    
    movsd xmm0, [r13 + rax*8]
    movsd xmm1, [r13 + rcx*8]
    movsd [r13 + rax*8], xmm1
    movsd [r13 + rcx*8], xmm0
    
    inc r9
    jmp .swap_loop
    
.after_swap:
    # Scale column k: A[i][k] /= A[k][k]
    mov rax, rbx
    imul rax, r12
    add rax, rbx
    movsd xmm2, [r13 + rax*8]
    
    mov r9, rbx
    inc r9
    
.scale_loop:
    cmp r9, r12
    jge .scale_end
    
    mov rax, r9
    imul rax, r12
    add rax, rbx
    movsd xmm0, [r13 + rax*8]
    divsd xmm0, xmm2
    movsd [r13 + rax*8], xmm0
    
    inc r9
    jmp .scale_loop
    
.scale_end:
    jmp .eliminate
    
.zero_piv:
    cmp r15, 0
    jne .eliminate
    mov r15, rbx
    inc r15
    
.eliminate:
    # A[i][j] -= A[i][k] * A[k][j] for i > k, j > k
    mov r9, rbx
    inc r9
    
.elim_i:
    cmp r9, r12
    jge .next_k
    
    mov rax, r9
    imul rax, r12
    add rax, rbx
    movsd xmm3, [r13 + rax*8]
    
    mov r10, rbx
    inc r10
    
.elim_j:
    cmp r10, r12
    jge .next_i
    
    mov rax, r9
    imul rax, r12
    add rax, r10
    movsd xmm0, [r13 + rax*8]
    
    mov rcx, rbx
    imul rcx, r12
    add rcx, r10
    movsd xmm1, [r13 + rcx*8]
    
    mulsd xmm1, xmm3
    subsd xmm0, xmm1
    
    mov rax, r9
    imul rax, r12
    add rax, r10
    movsd [r13 + rax*8], xmm0
    
    inc r10
    jmp .elim_j
    
.next_i:
    inc r9
    jmp .elim_i
    
.next_k:
    inc rbx
    jmp .loop_k
    
.loop_k_end:
    mov rax, r15
    
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

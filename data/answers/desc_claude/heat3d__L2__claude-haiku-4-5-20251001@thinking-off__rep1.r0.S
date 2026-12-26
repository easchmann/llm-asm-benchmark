.globl heat3d
.text

heat3d:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi            # r12 = tsteps
    mov r13, rsi            # r13 = n
    mov r14, rdx            # r14 = A
    mov r15, rcx            # r15 = B
    
    mov rbx, r13
    imul rbx, r13           # rbx = n*n
    
    cmp r12, 0
    jle .done
    
    xor r8, r8              # timestep counter
    
.tstep_loop:
    cmp r8, r12
    jge .done
    
    # A -> B update
    mov r9, 1               # i
.i_loop_ab:
    cmp r9, r13
    jge .swap_arrays
    sub r9d, 2
    jl .i_next_ab
    add r9d, 2
    cmp r9, r13
    jge .swap_arrays
    
.i_next_ab:
    mov r10, 1              # j
.j_loop_ab:
    cmp r10, r13
    jge .i_inc_ab
    
    mov r11, 1              # k
.k_loop_ab:
    cmp r11, r13
    jge .j_inc_ab
    
    # Compute index
    mov rax, r9
    imul rax, r13
    add rax, r10
    imul rax, r13
    add rax, r11
    
    # Load A[i,j,k]
    movsd xmm0, [r14 + rax*8]
    
    # Compute stencil sum
    pxor xmm1, xmm1         # sum = 0
    
    # D_i component
    mov rdx, r9
    add rdx, 1
    imul rdx, r13
    add rdx, r10
    imul rdx, r13
    add rdx, r11
    movsd xmm2, [r14 + rdx*8]
    
    mov rdx, r9
    sub rdx, 1
    imul rdx, r13
    add rdx, r10
    imul rdx, r13
    add rdx, r11
    movsd xmm3, [r14 + rdx*8]
    
    subsd xmm2, xmm0
    subsd xmm3, xmm0
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # D_j component
    mov rdx, r9
    imul rdx, r13
    mov rcx, r10
    add rcx, 1
    add rdx, rcx
    imul rdx, r13
    add rdx, r11
    movsd xmm2, [r14 + rdx*8]
    
    mov rdx, r9
    imul rdx, r13
    mov rcx, r10
    sub rcx, 1
    add rdx, rcx
    imul rdx, r13
    add rdx, r11
    movsd xmm3, [r14 + rdx*8]
    
    subsd xmm2, xmm0
    subsd xmm3, xmm0
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # D_k component
    mov rdx, r9
    imul rdx, r13
    add rdx, r10
    imul rdx, r13
    mov rcx, r11
    add rcx, 1
    add rdx, rcx
    movsd xmm2, [r14 + rdx*8]
    
    mov rdx, r9
    imul rdx, r13
    add rdx, r10
    imul rdx, r13
    mov rcx, r11
    sub rcx, 1
    add rdx, rcx
    movsd xmm3, [r14 + rdx*8]
    
    subsd xmm2, xmm0
    subsd xmm3, xmm0
    addsd xmm1, xmm2
    addsd xmm1, xmm3
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd xmm2, [rel const_0125]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    mov rax, r9
    imul rax, r13
    add rax, r10
    imul rax, r13
    add rax, r11
    movsd [r15 + rax*8], xmm0
    
    add r11, 1
    jmp .k_loop_ab
    
.j_inc_ab:
    add r10, 1
    jmp .j_loop_ab
    
.i_inc_ab:
    add r9, 1
    jmp .i_loop_ab
    
.swap_arrays:
    mov rax, r14
    mov r14, r15
    mov r15, rax
    
    add r8, 1
    jmp .tstep_loop
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
const_0125:
    .double 0.125

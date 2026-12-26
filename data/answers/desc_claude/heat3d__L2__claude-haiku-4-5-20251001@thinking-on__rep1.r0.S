.section .rodata
const_two:    .double 2.0
const_eighth: .double 0.125

.text
.globl heat3d
heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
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
    
    # Compute n*n for i-direction stride
    mov rax, r13
    imul rax, r13
    mov rbx, rax            # rbx = n*n
    
    # Compute n-1 (upper bound for interior loops)
    lea rcx, [r13 - 1]      # rcx = n-1
    
    # Load constants
    movsd xmm14, [rip + const_two]
    movsd xmm15, [rip + const_eighth]
    
    # Timestepping loop
    xor r8, r8              # r8 = step counter
    
.Lsteps:
    cmp r8, r12
    jge .Ldone
    
    # i-loop: 1 <= i <= n-2
    mov r9, 1               # r9 = i
.Li:
    cmp r9, rcx
    jge .Lswap
    
    # j-loop: 1 <= j <= n-2
    mov r10, 1              # r10 = j
.Lj:
    cmp r10, rcx
    jge .Lnext_i
    
    # k-loop: 1 <= k <= n-2
    mov r11, 1              # r11 = k
.Lk:
    cmp r11, rcx
    jge .Lnext_j
    
    # Compute linear index: idx = (i*n + j)*n + k
    mov rax, r9
    imul rax, r13
    add rax, r10
    imul rax, r13
    add rax, r11
    
    # Load A[i,j,k]
    movsd xmm0, [r14 + rax*8]
    
    # Compute D_i = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]
    movsd xmm1, [r14 + rax*8 + rbx*8]   # A[i+1,j,k]
    movsd xmm2, [r14 + rax*8 - rbx*8]   # A[i-1,j,k]
    addsd xmm1, xmm2                    # sum neighbors
    movsd xmm2, xmm0
    mulsd xmm2, xmm14                   # 2*A[i,j,k]
    subsd xmm1, xmm2                    # D_i complete
    
    # Compute D_j = A[i,j+1,k] + A[i,j-1,k] - 2*A[i,j,k]
    movsd xmm2, [r14 + rax*8 + r13*8]   # A[i,j+1,k]
    movsd xmm3, [r14 + rax*8 - r13*8]   # A[i,j-1,k]
    addsd xmm2, xmm3                    # sum neighbors
    movsd xmm3, xmm0
    mulsd xmm3, xmm14                   # 2*A[i,j,k]
    subsd xmm2, xmm3                    # D_j complete
    
    # Compute D_k = A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k]
    movsd xmm3, [r14 + rax*8 + 8]       # A[i,j,k+1]
    movsd xmm4, [r14 + rax*8 - 8]       # A[i,j,k-1]
    addsd xmm3, xmm4                    # sum neighbors
    movsd xmm4, xmm0
    mulsd xmm4, xmm14                   # 2*A[i,j,k]
    subsd xmm3, xmm4                    # D_k complete
    
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
    addsd xmm1, xmm2                    # D_i + D_j
    addsd xmm1, xmm3                    # sum of all Laplacians
    mulsd xmm1, xmm15                   # multiply by 0.125
    addsd xmm0, xmm1                    # add to center value
    movsd [r15 + rax*8], xmm0           # write B[i,j,k]
    
    inc r11
    jmp .Lk
    
.Lnext_j:
    inc r10
    jmp .Lj
    
.Lnext_i:
    inc r9
    jmp .Li
    
.Lswap:
    # Swap A and B pointers for next iteration
    mov rax, r14
    mov r14, r15
    mov r15, rax
    
    inc r8
    jmp .Lsteps
    
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

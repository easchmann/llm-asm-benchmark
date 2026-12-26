.section .rodata
.align 8
const_0_125: .double 0.125
const_0_25: .double 0.25

.text
.align 16
.globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    
    testq %rdi, %rdi
    jle .done
    
    movq %rdi, %r15       # tsteps
    movq %rsi, %r14       # n
    movq %rdx, %r13       # A
    movq %rcx, %r12       # B
    
    # Load constants
    movsd const_0_125(%rip), %xmm14
    movsd const_0_25(%rip), %xmm15
    
    # Precompute n*n for stride
    movq %r14, %r10
    imulq %r14, %r10      # r10 = n * n
    
    # Precompute n-1 for loop limit (interior points go from 1 to n-2)
    movq %r14, %r11
    decq %r11             # r11 = n - 1
    
.ts_loop:
    movq $1, %r8          # i = 1
    
.i_loop_1:
    cmpq %r11, %r8
    jge .pass1_done
    
    movq $1, %r9          # j = 1
    
.j_loop_1:
    cmpq %r11, %r9
    jge .i_next_1
    
    movq $1, %rcx         # k = 1
    
.k_loop_1:
    cmpq %r11, %rcx
    jge .j_next_1
    
    # Compute base index: (i*n + j)*n + k
    movq %r8, %rax
    imulq %r14, %rax      # rax = i*n
    addq %r9, %rax        # rax = i*n + j
    imulq %r14, %rax      # rax = (i*n + j)*n
    addq %rcx, %rax       # rax = (i*n + j)*n + k = index
    
    # Load A[i,j,k]
    movsd (%r13, %rax, 8), %xmm0
    
    # Sum neighbors
    xorpd %xmm1, %xmm1
    
    # A[i+1,j,k] = A[index + n*n]
    movq %rax, %rbx
    addq %r10, %rbx
    addsd (%r13, %rbx, 8), %xmm1
    
    # A[i-1,j,k] = A[index - n*n]
    movq %rax, %rbx
    subq %r10, %rbx
    addsd (%r13, %rbx, 8), %xmm1
    
    # A[i,j+1,k] = A[index + n]
    movq %rax, %rbx
    addq %r14, %rbx
    addsd (%r13, %rbx, 8), %xmm1
    
    # A[i,j-1,k] = A[index - n]
    movq %rax, %rbx
    subq %r14, %rbx
    addsd (%r13, %rbx, 8), %xmm1
    
    # A[i,j,k+1] = A[index + 1]
    addsd 8(%r13, %rax, 8), %xmm1
    
    # A[i,j,k-1] = A[index - 1]
    addsd -8(%r13, %rax, 8), %xmm1
    
    # B[i,j,k] = 0.25*A[i,j,k] + 0.125*sum
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r12, %rax, 8)
    
    incq %rcx
    jmp .k_loop_1
    
.j_next_1:
    incq %r9
    jmp .j_loop_1
    
.i_next_1:
    incq %r8
    jmp .i_loop_1
    
.pass1_done:
    # Pass 2: compute A from B (same structure, swap A and B)
    movq $1, %r8
    
.i_loop_2:
    cmpq %r11, %r8
    jge .pass2_done
    
    movq $1, %r9
    
.j_loop_2:
    cmpq %r11, %r9
    jge .i_next_2
    
    movq $1, %rcx
    
.k_loop_2:
    cmpq %r11, %rcx
    jge .j_next_2
    
    # Compute base index
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    
    # Load B[i,j,k]
    movsd (%r12, %rax, 8), %xmm0
    
    # Sum neighbors
    xorpd %xmm1, %xmm1
    
    # B[i+1,j,k]
    movq %rax, %rbx
    addq %r10, %rbx
    addsd (%r12, %rbx, 8), %xmm1
    
    # B[i-1,j,k]
    movq %rax, %rbx
    subq %r10, %rbx
    addsd (%r12, %rbx, 8), %xmm1
    
    # B[i,j+1,k]
    movq %rax, %rbx
    addq %r14, %rbx
    addsd (%r12, %rbx, 8), %xmm1
    
    # B[i,j-1,k]
    movq %rax, %rbx
    subq %r14, %rbx
    addsd (%r12, %rbx, 8), %xmm1
    
    # B[i,j,k+1]
    addsd 8(%r12, %rax, 8), %xmm1
    
    # B[i,j,k-1]
    addsd -8(%r12, %rax, 8), %xmm1
    
    # A[i,j,k] = 0.25*B[i,j,k] + 0.125*sum
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r13, %rax, 8)
    
    incq %rcx
    jmp .k_loop_2
    
.j_next_2:
    incq %r9
    jmp .j_loop_2
    
.i_next_2:
    incq %r8
    jmp .i_loop_2
    
.pass2_done:
    decq %r15
    jnz .ts_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

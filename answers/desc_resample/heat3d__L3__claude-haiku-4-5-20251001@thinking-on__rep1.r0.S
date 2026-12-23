.section .rodata
.align 8
const_0_125: .double 0.125
const_6_0: .double 6.0

.text
.globl heat3d
.type heat3d, @function

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    mov %rdi, %r12  # r12 = tsteps
    mov %rsi, %r13  # r13 = n
    mov %rdx, %r14  # r14 = A
    mov %rcx, %r15  # r15 = B
    
    # Total iterations = 2 * tsteps (each step: A->B then B->A)
    mov %r12, %r10
    shl %r10        # r10 = 2 * tsteps
    
    # Precompute n*n
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, (%rsp)  # Store n*n on stack
    
    # Precompute n-1 for loop bounds
    lea -1(%r13), %r11
    
    # Load constants
    movsd const_0_125(%rip), %xmm15  # 0.125
    movsd const_6_0(%rip), %xmm14    # 6.0
    
    xor %rbx, %rbx  # rbx = update counter
    
.tstep_loop:
    cmp %r10, %rbx
    jge .all_done
    
    # Determine source and destination based on update parity
    test $1, %rbx
    jz .even_step
    
    # Odd: B->A
    mov %r15, %r8   # r8 = source (B)
    mov %r14, %r9   # r9 = dest (A)
    jmp .start_iteration
    
.even_step:
    # Even: A->B
    mov %r14, %r8   # r8 = source (A)
    mov %r15, %r9   # r9 = dest (B)
    
.start_iteration:
    # i loop: 1 to n-2
    mov $1, %rcx
    
.i_loop:
    cmp %r11, %rcx
    jge .i_done
    
    # j loop: 1 to n-2
    mov $1, %rdx
    
.j_loop:
    cmp %r11, %rdx
    jge .j_done
    
    # k loop: 1 to n-2
    mov $1, %rsi
    
.k_loop:
    cmp %r11, %rsi
    jge .k_done
    
    # Calculate linear index = (i*n + j)*n + k
    mov %rcx, %rax
    imul %r13, %rax  # rax = i*n
    add %rdx, %rax   # rax = i*n + j
    imul %r13, %rax  # rax = (i*n + j)*n
    add %rsi, %rax   # rax = (i*n + j)*n + k
    
    # Load center value
    movsd (%r8, %rax, 8), %xmm0
    
    # Load all 6 neighbors
    # i-1: idx - n*n
    mov %rax, %r10
    sub (%rsp), %r10
    movsd (%r8, %r10, 8), %xmm1
    
    # i+1: idx + n*n
    mov %rax, %r10
    add (%rsp), %r10
    movsd (%r8, %r10, 8), %xmm2
    
    # j-1: idx - n
    mov %rax, %r10
    sub %r13, %r10
    movsd (%r8, %r10, 8), %xmm3
    
    # j+1: idx + n
    mov %rax, %r10
    add %r13, %r10
    movsd (%r8, %r10, 8), %xmm4
    
    # k-1: idx - 1
    mov %rax, %r10
    dec %r10
    movsd (%r8, %r10, 8), %xmm5
    
    # k+1: idx + 1
    mov %rax, %r10
    inc %r10
    movsd (%r8, %r10, 8), %xmm6
    
    # Sum of 6 neighbors
    addsd %xmm2, %xmm1  # xmm1 = i-1 + i+1
    addsd %xmm4, %xmm3  # xmm3 = j-1 + j+1
    addsd %xmm6, %xmm5  # xmm5 = k-1 + k+1
    addsd %xmm3, %xmm1  # xmm1 += j neighbors
    addsd %xmm5, %xmm1  # xmm1 = sum of all 6 neighbors
    
    # Compute Laplacian: (sum_neighbors - 6*center) * 0.125
    movsd %xmm0, %xmm2
    mulsd %xmm14, %xmm2  # xmm2 = 6*center
    subsd %xmm2, %xmm1   # xmm1 = sum - 6*center
    mulsd %xmm15, %xmm1  # xmm1 *= 0.125
    
    # Result = center + Laplacian term
    addsd %xmm0, %xmm1
    
    # Store result
    movsd %xmm1, (%r9, %rax, 8)
    
    inc %rsi
    jmp .k_loop
    
.k_done:
    inc %rdx
    jmp .j_loop
    
.j_done:
    inc %rcx
    jmp .i_loop
    
.i_done:
    inc %rbx
    jmp .tstep_loop
    
.all_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

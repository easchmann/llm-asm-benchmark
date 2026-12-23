.section .rodata
    .align 8
.LC0:
    .double 0.2

.section .text
    .align 16
    .globl jacobi2d

jacobi2d:
    pushq %rbx
    
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    movsd .LC0(%rip), %xmm7        # Load 0.2
    
    xorq %r8, %r8                  # r8 = tstep counter
    
.tstep_loop:
    cmpq %rdi, %r8                 # Check if tstep >= tsteps
    jge .done
    
    movq %rsi, %r9
    decq %r9                       # r9 = n-1 (loop bound)
    
    # ===== Phase 1: Compute B from A =====
    movq $1, %r10                  # r10 = i
    
.p1_i:
    cmpq %r9, %r10                 # Check if i >= n-1
    jge .p2_start
    
    movq $1, %r11                  # r11 = j
    
.p1_j:
    cmpq %r9, %r11                 # Check if j >= n-1
    jge .p1_i_next
    
    # Calculate index: idx = i*n + j
    movq %r10, %rax
    imulq %rsi, %rax               # rax = i*n
    addq %r11, %rax                # rax = i*n + j
    
    # Load and sum 5 stencil points from A
    movsd (%rdx, %rax, 8), %xmm0   # A[i*n+j]
    addsd -8(%rdx, %rax, 8), %xmm0 # A[i*n+j-1] (left)
    addsd 8(%rdx, %rax, 8), %xmm0  # A[i*n+j+1] (right)
    
    movq %rax, %rbx
    subq %rsi, %rbx                # rbx = (i-1)*n + j
    addsd (%rdx, %rbx, 8), %xmm0   # A[(i-1)*n+j] (top)
    
    movq %rax, %rbx
    addq %rsi, %rbx                # rbx = (i+1)*n + j
    addsd (%rdx, %rbx, 8), %xmm0   # A[(i+1)*n+j] (bottom)
    
    # Multiply by 0.2 and store in B
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rcx, %rax, 8)
    
    incq %r11
    jmp .p1_j
    
.p1_i_next:
    incq %r10
    jmp .p1_i
    
    # ===== Phase 2: Compute A from B =====
.p2_start:
    movq $1, %r10                  # r10 = i
    
.p2_i:
    cmpq %r9, %r10                 # Check if i >= n-1
    jge .tstep_next
    
    movq $1, %r11                  # r11 = j
    
.p2_j:
    cmpq %r9, %r11                 # Check if j >= n-1
    jge .p2_i_next
    
    # Calculate index: idx = i*n + j
    movq %r10, %rax
    imulq %rsi, %rax               # rax = i*n
    addq %r11, %rax                # rax = i*n + j
    
    # Load and sum 5 stencil points from B
    movsd (%rcx, %rax, 8), %xmm0   # B[i*n+j]
    addsd -8(%rcx, %rax, 8), %xmm0 # B[i*n+j-1] (left)
    addsd 8(%rcx, %rax, 8), %xmm0  # B[i*n+j+1] (right)
    
    movq %rax, %rbx
    subq %rsi, %rbx                # rbx = (i-1)*n + j
    addsd (%rcx, %rbx, 8), %xmm0   # B[(i-1)*n+j] (top)
    
    movq %rax, %rbx
    addq %rsi, %rbx                # rbx = (i+1)*n + j
    addsd (%rcx, %rbx, 8), %xmm0   # B[(i+1)*n+j] (bottom)
    
    # Multiply by 0.2 and store in A
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdx, %rax, 8)
    
    incq %r11
    jmp .p2_j
    
.p2_i_next:
    incq %r10
    jmp .p2_i
    
.tstep_next:
    incq %r8
    jmp .tstep_loop
    
.done:
    popq %rbx
    retq

.globl heat3d
heat3d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Check if tsteps == 0
    test %rdi, %rdi
    jz .done
    
    # Pre-compute n^2 for offset calculations
    mov %rsi, %r8
    imul %rsi, %r8      # r8 = n * n
    
    # Pre-compute n - 1 for loop bounds
    mov %rsi, %r10
    dec %r10            # r10 = n - 1
    
    # r11 will be the time step counter
    mov %rdi, %r11
    
.tstep_loop:
    # Phase 1: Compute B from A
    mov $1, %r12        # i = 1
    
.i1_loop:
    cmp %r10, %r12
    jge .i1_done
    
    mov $1, %r13        # j = 1
    
.j1_loop:
    cmp %r10, %r13
    jge .j1_done
    
    # Compute base index for (i, j, 0): (i*n + j)*n
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    imul %rsi, %rax
    
    mov $1, %r14        # k = 1
    
.k1_loop:
    cmp %r10, %r14
    jge .k1_done
    
    # Full index: base + k
    mov %rax, %rbx
    add %r14, %rbx      # rbx = index
    
    # Load A[i,j,k]
    movsd (%rdx, %rbx, 8), %xmm0
    
    # Load A[i+1,j,k] at index rbx + n^2
    mov %rbx, %r9
    add %r8, %r9
    movsd (%rdx, %r9, 8), %xmm1
    
    # Load A[i-1,j,k] at index rbx - n^2
    mov %rbx, %r9
    sub %r8, %r9
    movsd (%rdx, %r9, 8), %xmm2
    
    # Load A[i,j+1,k] at index rbx + n
    mov %rbx, %r9
    add %rsi, %r9
    movsd (%rdx, %r9, 8), %xmm3
    
    # Load A[i,j-1,k] at index rbx - n
    mov %rbx, %r9
    sub %rsi, %r9
    movsd (%rdx, %r9, 8), %xmm4
    
    # Load A[i,j,k+1] at index rbx + 1
    mov %rbx, %r9
    add $1, %r9
    movsd (%rdx, %r9, 8), %xmm5
    
    # Load A[i,j,k-1] at index rbx - 1
    mov %rbx, %r9
    sub $1, %r9
    movsd (%rdx, %r9, 8), %xmm6
    
    # Sum all neighbors: xmm1 = sum of 6 neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    # Multiply sum by 0.125
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add 0.25 * A[i,j,k]
    movsd .const_025(%rip), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    # Store result in B[i,j,k]
    movsd %xmm1, (%rcx, %rbx, 8)
    
    inc %r14
    jmp .k1_loop
    
.k1_done:
    inc %r13
    jmp .j1_loop
    
.j1_done:
    inc %r12
    jmp .i1_loop
    
.i1_done:
    # Phase 2: Compute A from B
    mov $1, %r12        # i = 1
    
.i2_loop:
    cmp %r10, %r12
    jge .i2_done
    
    mov $1, %r13        # j = 1
    
.j2_loop:
    cmp %r10, %r13
    jge .j2_done
    
    mov %r12, %rax
    imul %rsi, %rax
    add %r13, %rax
    imul %rsi, %rax
    
    mov $1, %r14        # k = 1
    
.k2_loop:
    cmp %r10, %r14
    jge .k2_done
    
    mov %rax, %rbx
    add %r14, %rbx
    
    # Load B[i,j,k]
    movsd (%rcx, %rbx, 8), %xmm0
    
    # Load B[i+1,j,k]
    mov %rbx, %r9
    add %r8, %r9
    movsd (%rcx, %r9, 8), %xmm1
    
    # Load B[i-1,j,k]
    mov %rbx, %r9
    sub %r8, %r9
    movsd (%rcx, %r9, 8), %xmm2
    
    # Load B[i,j+1,k]
    mov %rbx, %r9
    add %rsi, %r9
    movsd (%rcx, %r9, 8), %xmm3
    
    # Load B[i,j-1,k]
    mov %rbx, %r9
    sub %rsi, %r9
    movsd (%rcx, %r9, 8), %xmm4
    
    # Load B[i,j,k+1]
    mov %rbx, %r9
    add $1, %r9
    movsd (%rcx, %r9, 8), %xmm5
    
    # Load B[i,j,k-1]
    mov %rbx, %r9
    sub $1, %r9
    movsd (%rcx, %r9, 8), %xmm6
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    # Multiply by 0.125
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add 0.25 * B[i,j,k]
    movsd .const_025(%rip), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%rdx, %rbx, 8)
    
    inc %r14
    jmp .k2_loop
    
.k2_done:
    inc %r13
    jmp .j2_loop
    
.j2_done:
    inc %r12
    jmp .i2_loop
    
.i2_done:
    # Decrement time step counter and continue if not zero
    dec %r11
    jnz .tstep_loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.const_0125:
    .double 0.125
.const_025:
    .double 0.25

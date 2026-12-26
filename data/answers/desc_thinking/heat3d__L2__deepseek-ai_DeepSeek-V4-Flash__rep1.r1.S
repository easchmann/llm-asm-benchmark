.globl heat3d
.type heat3d, @function
.section .text

heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    
    # Save parameters
    mov %rdi, %r12          # tsteps
    mov %rsi, %rbx          # n
    mov %rdx, %r13          # A
    mov %rcx, %r14          # B
    
    # Compute n-2
    sub $2, %rbx            # rbx = n-2 (interior size)
    
    # Constants
    movsd .L_0_125(%rip), %xmm15  # 0.125
    
    # Loop over time steps
    xor %r15, %r15          # step counter
.time_step_loop:
    cmp %r12, %r15
    jge .done
    
    # Step 1: B = A + 0.125*(D_i A + D_j A + D_k A)
    # Step 2: copy B back to A
    
    # Loop over i from 1 to n-2
    mov $1, %rax
.i_loop:
    cmp %rbx, %rax
    jg .end_i_loop
    
    # Loop over j from 1 to n-2
    mov $1, %rsi
.j_loop:
    cmp %rbx, %rsi
    jg .end_j_loop
    
    # Loop over k from 1 to n-2
    mov $1, %rdi
.k_loop:
    cmp %rbx, %rdi
    jg .end_k_loop
    
    # Compute index (i,j,k) = (i*n + j)*n + k
    # where n = rbx+2
    mov %rax, %r9
    imul %rbx, %r9          # i*(n-2)
    add %rax, %r9           # i*n (approximately, need to fix)
    # Actually let's be more careful:
    mov %rax, %r9
    imul %rbx, %r9          # i*(n-2)
    add %rax, %r9           # i*(n-2)+i = i*(n-1) - wait, this isn't right
    # Let's just use the real n
    mov %rax, %r9
    mov $2, %rcx
    add %rcx, %r9           # i+2? No this is wrong
    # OK let me just use a different approach
    # n = rbx+2, but we saved n-2 in rbx
    # So n is rbx+2
    mov %rax, %r9
    mov %rbx, %r10
    add $2, %r10            # r10 = n
    imul %r10, %r9          # i*n
    add %rsi, %r9           # i*n + j
    imul %r10, %r9          # (i*n+j)*n
    add %rdi, %r9           # (i*n+j)*n + k
    # r9 = index of A[i,j,k]
    
    # Load center value
    movsd (%r13,%r9,8), %xmm0   # A[i,j,k]
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # A[i+1,j,k]: index = r9 + n
    mov %r9, %r10
    add %r10, %r10
    add %r9, %r10           # r10 = 3*r9 (wrong, we need +n)
    # Let me recalc: A[i+1,j,k] index = (i+1)*n^2 + j*n + k = r9 + n
    mov %r9, %r10
    mov %rbx, %r11
    add $2, %r11            # r11 = n
    add %r11, %r10          # r10 = index + n
    movsd (%r13,%r10,8), %xmm1
    
    # A[i-1,j,k]: index = r9 - n
    mov %r9, %r10
    sub %r11, %r10          # r10 = index - n
    movsd (%r13,%r10,8), %xmm2
    
    # D_i = xmm1 - 2*xmm0 + xmm2
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3      # 2*A[i,j,k]
    subsd %xmm3, %xmm1      # A[i+1,j,k] - 2*A
    addsd %xmm2, %xmm1      # D_i
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    # A[i,j+1,k]: index = r9 + 1 (since j+1 changes index by 1 in row-major)
    # Wait, j dimension has stride n, so j+1 adds n to index
    # Actually: index = (i*n + j)*n + k
    # j+1 gives (i*n + j+1)*n + k = r9 + n
    # Same as i+1! That's because both i and j have stride n
    # A[i,j+1,k] = r9 + n
    movsd (%r13,%r10,8), %xmm2   # re-use r10 which is r9-n for [i-1]
    # Use r11 for n
    mov %r9, %r10
    add %r11, %r10
    movsd (%r13,%r10,8), %xmm2   # A[i,j+1,k]
    
    # A[i,j-1,k]: index = r9 - n
    mov %r9, %r10
    sub %r11, %r10
    movsd (%r13,%r10,8), %xmm3   # A[i,j-1,k]
    
    # D_j = xmm2 - 2*xmm0 + xmm3
    movsd %xmm0, %xmm4
    addsd %xmm0, %xmm4      # 2*A
    subsd %xmm4, %xmm2      # A[i,j+1,k] - 2*A
    addsd %xmm3, %xmm2      # D_j
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    # A[i,j,k+1]: index = r9 + 1
    mov %r9, %r10
    add $1, %r10
    movsd (%r13,%r10,8), %xmm3   # A[i,j,k+1]
    
    # A[i,j,k-1]: index = r9 - 1
    mov %r9, %r10
    sub $1, %r10
    movsd (%r13,%r10,8), %xmm4   # A[i,j,k-1]
    
    # D_k = xmm3 - 2*xmm0 + xmm4
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5      # 2*A
    subsd %xmm5, %xmm3      # A[i,j,k+1] - 2*A
    addsd %xmm4, %xmm3      # D_k
    
    # Sum D_i + D_j + D_k
    addsd %xmm2, %xmm1      # D_i + D_j
    addsd %xmm3, %xmm1      # D_i + D_j + D_k
    
    # Multiply by 0.125
    mulsd %xmm15, %xmm1
    
    # B[i,j,k] = A[i,j,k] + result
    movsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%r9,8)
    
    # Step 2: copy B[i,j,k] back to A[i,j,k]
    movsd (%r14,%r9,8), %xmm0
    movsd %xmm0, (%r13,%r9,8)
    
    # Increment k
    inc %rdi
    jmp .k_loop
.end_k_loop:
    # Increment j
    inc %rsi
    jmp .j_loop
.end_j_loop:
    # Increment i
    inc %rax
    jmp .i_loop
.end_i_loop:
    
    # Next time step
    inc %r15
    jmp .time_step_loop
    
.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.L_0_125:
    .double 0.125

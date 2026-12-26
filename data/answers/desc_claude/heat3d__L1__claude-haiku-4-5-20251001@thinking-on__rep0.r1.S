.globl heat3d
.type heat3d, @function

heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = tsteps
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
    # Precompute n*n
    mov %r13, %rbx
    imul %r13, %rbx         # rbx = n*n
    
    # Load constants into XMM registers
    movsd const025(%rip), %xmm4     # xmm4 = 0.25
    movsd const0125(%rip), %xmm5    # xmm5 = 0.125
    
    xor %r8, %r8            # r8 = step counter
    
.loop_tsteps:
    cmp %r8, %r12
    jge .done
    
    # ===== Update B from A =====
    mov $1, %r9             # r9 = i
    
.loop_i_b:
    mov %r13, %rax
    sub $2, %rax            # rax = n - 2
    cmp %r9, %rax
    jl .update_a
    
    mov $1, %r10            # r10 = j
    
.loop_j_b:
    mov %r13, %rax
    sub $2, %rax
    cmp %r10, %rax
    jl .next_i_b
    
    mov $1, %r11            # r11 = k
    
.loop_k_b:
    mov %r13, %rax
    sub $2, %rax
    cmp %r11, %rax
    jl .next_j_b
    
    # Compute linear index = (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax         # rax = i*n
    add %r10, %rax          # rax = i*n + j
    imul %r13, %rax         # rax = (i*n + j)*n
    add %r11, %rax          # rax = (i*n + j)*n + k
    
    # Load center value A[i][j][k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Load neighbors and sum them
    xorpd %xmm1, %xmm1      # xmm1 = 0 (sum of neighbors)
    
    # Load A[i+1][j][k]
    mov %rax, %rcx
    add %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i-1][j][k]
    mov %rax, %rcx
    sub %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i][j+1][k]
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i][j-1][k]
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i][j][k+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load A[i][j][k-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute: B[i][j][k] = 0.25*A[i][j][k] + 0.125*sum_neighbors
    movsd %xmm0, %xmm2
    mulsd %xmm4, %xmm2             # xmm2 = 0.25 * center
    mulsd %xmm5, %xmm1             # xmm1 = 0.125 * sum_neighbors
    addsd %xmm2, %xmm1             # xmm1 = result
    
    # Store result in B
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r11
    jmp .loop_k_b
    
.next_j_b:
    inc %r10
    jmp .loop_j_b
    
.next_i_b:
    inc %r9
    jmp .loop_i_b
    
.update_a:
    # ===== Update A from B =====
    mov $1, %r9             # r9 = i
    
.loop_i_a:
    mov %r13, %rax
    sub $2, %rax
    cmp %r9, %rax
    jl .next_tstep
    
    mov $1, %r10            # r10 = j
    
.loop_j_a:
    mov %r13, %rax
    sub $2, %rax
    cmp %r10, %rax
    jl .next_i_a
    
    mov $1, %r11            # r11 = k
    
.loop_k_a:
    mov %r13, %rax
    sub $2, %rax
    cmp %r11, %rax
    jl .next_j_a
    
    # Compute linear index
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load center value B[i][j][k]
    movsd (%r15, %rax, 8), %xmm0
    
    # Load neighbors from B and sum
    xorpd %xmm1, %xmm1
    
    # Load B[i+1][j][k]
    mov %rax, %rcx
    add %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i-1][j][k]
    mov %rax, %rcx
    sub %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i][j+1][k]
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i][j-1][k]
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i][j][k+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Load B[i][j][k-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute: A[i][j][k] = 0.25*B[i][j][k] + 0.125*sum_neighbors
    movsd %xmm0, %xmm2
    mulsd %xmm4, %xmm2
    mulsd %xmm5, %xmm1
    addsd %xmm2, %xmm1
    
    # Store result in A
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %r11
    jmp .loop_k_a
    
.next_j_a:
    inc %r10
    jmp .loop_j_a
    
.next_i_a:
    inc %r9
    jmp .loop_i_a
    
.next_tstep:
    inc %r8
    jmp .loop_tsteps
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
const025:
    .double 0.25
.align 8
const0125:
    .double 0.125

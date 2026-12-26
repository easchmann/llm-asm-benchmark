.globl heat3d
.text
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Parameters (System V AMD64 ABI):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    mov %rdi, %r12     # r12 = tsteps
    mov %rsi, %r13     # r13 = n
    mov %rdx, %r14     # r14 = A
    mov %rcx, %r15     # r15 = B
    
    # Precompute n^2 for faster index calculations
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx     # rbx = n^2
    
    xor %r8, %r8       # r8 = tstep counter = 0
    
main_loop:
    cmp %r12, %r8
    jge loop_end
    
# =====================================================
# Phase 1: Update B from A (for all interior points)
# =====================================================
    
    mov $1, %r9        # i = 1
    
loop_i_1:
    mov %r13, %rax
    sub $2, %rax       # max i = n - 2
    cmp %rax, %r9
    jg loop_i_1_end
    
    mov $1, %r10       # j = 1
    
loop_j_1:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r10
    jg loop_j_1_end
    
    mov $1, %r11       # k = 1
    
loop_k_1:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r11
    jg loop_k_1_end
    
    # Calculate flat index: (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax    # rax = i*n
    add %r10, %rax     # rax = i*n + j
    imul %r13, %rax    # rax = (i*n + j)*n
    add %r11, %rax     # rax = (i*n + j)*n + k = base index
    
    # Load center and neighbors from A
    movsd (%r14, %rax, 8), %xmm0  # xmm0 = A[i,j,k]
    
    # A[i-1,j,k] = base - n^2
    mov %rax, %rcx
    sub %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm1
    
    # A[i+1,j,k] = base + n^2
    mov %rax, %rcx
    add %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    # A[i,j-1,k] = base - n
    mov %rax, %rcx
    mov %r13, %rdx
    sub %rdx, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    # A[i,j+1,k] = base + n
    mov %rax, %rcx
    mov %r13, %rdx
    add %rdx, %rcx
    movsd (%r14, %rcx, 8), %xmm4
    
    # A[i,j,k-1] = base - 1
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14, %rcx, 8), %xmm5
    
    # A[i,j,k+1] = base + 1
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14, %rcx, 8), %xmm6
    
    # Sum all neighbors: xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1  # xmm1 = sum of 6 neighbors
    
    # Compute B[i,j,k] = A[i,j,k] + 0.125*(sum_neighbors - 6*A[i,j,k])
    # = 0.25*A[i,j,k] + 0.125*sum_neighbors
    
    movsd const_025(%rip), %xmm7
    movsd %xmm0, %xmm2
    mulsd %xmm7, %xmm2  # xmm2 = 0.25*A[i,j,k]
    
    movsd const_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1  # xmm1 = 0.125*sum_neighbors
    
    addsd %xmm2, %xmm1  # xmm1 = B[i,j,k]
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r11
    jmp loop_k_1
    
loop_k_1_end:
    inc %r10
    jmp loop_j_1
    
loop_j_1_end:
    inc %r9
    jmp loop_i_1
    
loop_i_1_end:
    
# =====================================================
# Phase 2: Update A from B (for all interior points)
# =====================================================
    
    mov $1, %r9        # i = 1
    
loop_i_2:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r9
    jg loop_i_2_end
    
    mov $1, %r10       # j = 1
    
loop_j_2:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r10
    jg loop_j_2_end
    
    mov $1, %r11       # k = 1
    
loop_k_2:
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r11
    jg loop_k_2_end
    
    # Calculate flat index
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load center and neighbors from B
    movsd (%r15, %rax, 8), %xmm0
    
    mov %rax, %rcx
    sub %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm1
    
    mov %rax, %rcx
    add %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    
    mov %rax, %rcx
    mov %r13, %rdx
    sub %rdx, %rcx
    movsd (%r15, %rcx, 8), %xmm3
    
    mov %rax, %rcx
    mov %r13, %rdx
    add %rdx, %rcx
    movsd (%r15, %rcx, 8), %xmm4
    
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r15, %rcx, 8), %xmm5
    
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r15, %rcx, 8), %xmm6
    
    # Sum all neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Compute A[i,j,k] = 0.25*B[i,j,k] + 0.125*sum_neighbors
    movsd const_025(%rip), %xmm7
    movsd %xmm0, %xmm2
    mulsd %xmm7, %xmm2
    
    movsd const_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %r11
    jmp loop_k_2
    
loop_k_2_end:
    inc %r10
    jmp loop_j_2
    
loop_j_2_end:
    inc %r9
    jmp loop_i_2
    
loop_i_2_end:
    
    # Next timestep
    inc %r8
    jmp main_loop
    
loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
const_0125: .double 0.125
const_025:  .double 0.25

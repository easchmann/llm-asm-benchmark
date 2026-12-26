.globl heat3d
heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12         # r12 = tsteps
    movq %rsi, %r13         # r13 = n
    movq %rdx, %r14         # r14 = A
    movq %rcx, %r15         # r15 = B
    
    xorq %rbx, %rbx         # rbx = step counter
    
main_loop:
    cmpq %r12, %rbx
    jge main_loop_end
    
    # First pass: A -> B
    movq %r14, %rdi
    movq %r15, %rsi
    movq %r13, %rdx
    call update_array
    
    # Second pass: B -> A
    movq %r15, %rdi
    movq %r14, %rsi
    movq %r13, %rdx
    call update_array
    
    incq %rbx
    jmp main_loop
    
main_loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

update_array:
    pushq %rbx
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %r12
    
    movq %rdx, %r8
    imulq %rdx, %r8         # r8 = n*n
    
    leaq -1(%rdx), %r9      # r9 = n - 1
    
    movq $1, %r10           # r10 = i
    
loop_i:
    cmpq %r9, %r10
    jge loop_i_done
    
    movq $1, %r11           # r11 = j
    
loop_j:
    cmpq %r9, %r11
    jge loop_j_done
    
    movq $1, %rbx           # rbx = k
    
loop_k:
    cmpq %r9, %rbx
    jge loop_k_done
    
    # offset = (i*n + j)*n + k
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r11, %rax
    imulq %rdx, %rax
    addq %rbx, %rax
    movq %rax, %r12
    
    # Load center value
    movsd (%rdi,%r12,8), %xmm0
    
    # Load i-1 neighbor
    movq %r12, %rax
    subq %r8, %rax
    movsd (%rdi,%rax,8), %xmm1
    
    # Load i+1 neighbor
    movq %r12, %rax
    addq %r8, %rax
    movsd (%rdi,%rax,8), %xmm2
    
    # Load j-1 neighbor
    movq %r12, %rax
    subq %rdx, %rax
    movsd (%rdi,%rax,8), %xmm3
    
    # Load j+1 neighbor
    movq %r12, %rax
    addq %rdx, %rax
    movsd (%rdi,%rax,8), %xmm4
    
    # Load k-1 neighbor
    movq %r12, %rax
    subq $1, %rax
    movsd (%rdi,%rax,8), %xmm5
    
    # Load k+1 neighbor
    movq %r12, %rax
    addq $1, %rax
    movsd (%rdi,%rax,8), %xmm6
    
    # Sum all six neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Compute: 0.25 * center + 0.125 * neighbors
    movsd const_025(%rip), %xmm7
    movsd const_0125(%rip), %xmm8
    mulsd %xmm7, %xmm0
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    
    # Store result
    movsd %xmm0, (%rsi,%r12,8)
    
    incq %rbx
    jmp loop_k
    
loop_k_done:
    incq %r11
    jmp loop_j
    
loop_j_done:
    incq %r10
    jmp loop_i
    
loop_i_done:
    popq %r12
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %rbx
    ret

.section .data
const_025:
    .double 0.25
const_0125:
    .double 0.125

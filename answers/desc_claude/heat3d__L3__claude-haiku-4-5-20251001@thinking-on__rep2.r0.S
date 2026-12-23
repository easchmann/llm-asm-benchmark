.text
.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Compute n*n
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, %rbx      # rbx = n*n
    
    mov %r13, %r11
    dec %r11             # r11 = n - 1
    
.tstep_loop:
    # Update B from A
    mov %r14, %r8       # source = A
    mov %r15, %r9       # dest = B
    call .update_array
    
    # Update A from B
    mov %r15, %r8       # source = B
    mov %r14, %r9       # dest = A
    call .update_array
    
    dec %r12
    jnz .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.update_array:
    mov $1, %rcx         # i = 1
    
.i_loop:
    cmp %r11, %rcx
    jge .i_loop_end
    
    mov $1, %rdx         # j = 1
    
.j_loop:
    cmp %r11, %rdx
    jge .j_loop_end
    
    mov $1, %rsi         # k = 1
    
.k_loop:
    cmp %r11, %rsi
    jge .k_loop_end
    
    # index = (i*n + j)*n + k
    mov %rcx, %rax
    imul %r13, %rax
    add %rdx, %rax
    imul %r13, %rax
    add %rsi, %rax
    
    # Load center
    movsd (%r8,%rax,8), %xmm0
    
    # Load neighbors and sum
    mov %rax, %r10
    sub %rbx, %r10
    movsd (%r8,%r10,8), %xmm1      # [i-1,j,k]
    
    mov %rax, %r10
    add %rbx, %r10
    movsd (%r8,%r10,8), %xmm2      # [i+1,j,k]
    
    mov %rax, %r10
    sub %r13, %r10
    movsd (%r8,%r10,8), %xmm3      # [i,j-1,k]
    
    mov %rax, %r10
    add %r13, %r10
    movsd (%r8,%r10,8), %xmm4      # [i,j+1,k]
    
    mov %rax, %r10
    dec %r10
    movsd (%r8,%r10,8), %xmm5      # [i,j,k-1]
    
    mov %rax, %r10
    inc %r10
    movsd (%r8,%r10,8), %xmm6      # [i,j,k+1]
    
    # Sum: xmm1 = sum of all 6 neighbors
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    
    # Compute: 0.25*center + 0.125*sum
    movsd .const_0125(%rip), %xmm7
    mulsd %xmm7, %xmm1
    
    movsd .const_025(%rip), %xmm7
    mulsd %xmm7, %xmm0
    
    addsd %xmm1, %xmm0
    
    # Store result
    movsd %xmm0, (%r9,%rax,8)
    
    inc %rsi
    jmp .k_loop
    
.k_loop_end:
    inc %rdx
    jmp .j_loop
    
.j_loop_end:
    inc %rcx
    jmp .i_loop
    
.i_loop_end:
    ret

.section .rodata
.const_025: .double 0.25
.const_0125: .double 0.125

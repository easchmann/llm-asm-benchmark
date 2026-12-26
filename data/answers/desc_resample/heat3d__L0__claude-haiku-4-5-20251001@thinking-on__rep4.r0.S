.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rsi, %r12        # r12 = n
    mov %rdx, %r13        # r13 = A
    mov %rcx, %r14        # r14 = B
    
    # Compute n*8 and n*n*8
    mov %r12, %rax
    shl $3, %rax          # rax = n*8
    mov %rax, %r15        # r15 = n*8
    
    mov %r12, %rax
    imul %r12, %rax       # rax = n*n
    shl $3, %rax          # rax = n*n*8
    mov %rax, %r8         # r8 = n*n*8
    
    # Compute n-1 for loop bounds
    mov %r12, %r9
    dec %r9               # r9 = n-1
    
    test %rdi, %rdi
    jz .done
    
    xor %r10, %r10        # r10 = time step counter
.time_loop:
    cmp %r10, %rdi
    je .done
    
    # First pass: A -> B
    mov $1, %r11          # r11 = i
.loop_i1:
    cmp %r9, %r11
    jge .end_loop_i1
    
    mov $1, %rcx          # rcx = j
.loop_j1:
    cmp %r9, %rcx
    jge .end_loop_j1
    
    # Compute base offset for (i, j, 0)
    mov %r11, %rax
    imul %r12, %rax       # rax = i*n
    add %rcx, %rax        # rax = i*n + j
    imul %r12, %rax       # rax = (i*n + j)*n
    shl $3, %rax          # rax = ((i*n + j)*n) * 8
    
    mov $1, %rdx          # rdx = k
.loop_k1:
    cmp %r9, %rdx
    jge .end_loop_k1
    
    # Current offset: base + k*8
    mov %rax, %rbx
    mov %rdx, %rsi
    shl $3, %rsi          # rsi = k*8
    add %rsi, %rbx        # rbx = offset
    
    # Load center value: A[i,j,k]
    movsd (%r13, %rbx), %xmm0
    
    # Load neighbors from A
    mov %rbx, %rsi
    add %r8, %rsi
    movsd (%r13, %rsi), %xmm1  # A[i+1,j,k]
    
    mov %rbx, %rsi
    sub %r8, %rsi
    movsd (%r13, %rsi), %xmm2  # A[i-1,j,k]
    
    mov %rbx, %rsi
    add %r15, %rsi
    movsd (%r13, %rsi), %xmm3  # A[i,j+1,k]
    
    mov %rbx, %rsi
    sub %r15, %rsi
    movsd (%r13, %rsi), %xmm4  # A[i,j-1,k]
    
    mov %rbx, %rsi
    add $8, %rsi
    movsd (%r13, %rsi), %xmm5  # A[i,j,k+1]
    
    mov %rbx, %rsi
    sub $8, %rsi
    movsd (%r13, %rsi), %xmm6  # A[i,j,k-1]
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1       # xmm1 = sum of all 6 neighbors
    
    # Compute 0.125 * sum + 0.25 * center
    mulsd const_0125(%rip), %xmm1
    movsd const_025(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r14, %rbx)
    
    inc %rdx
    jmp .loop_k1
.end_loop_k1:
    inc %rcx
    jmp .loop_j1
.end_loop_j1:
    inc %r11
    jmp .loop_i1
.end_loop_i1:
    
    # Second pass: B -> A
    mov $1, %r11          # r11 = i
.loop_i2:
    cmp %r9, %r11
    jge .end_loop_i2
    
    mov $1, %rcx          # rcx = j
.loop_j2:
    cmp %r9, %rcx
    jge .end_loop_j2
    
    # Compute base offset for (i, j, 0)
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    imul %r12, %rax
    shl $3, %rax
    
    mov $1, %rdx          # rdx = k
.loop_k2:
    cmp %r9, %rdx
    jge .end_loop_k2
    
    mov %rax, %rbx
    mov %rdx, %rsi
    shl $3, %rsi
    add %rsi, %rbx
    
    # Load center value: B[i,j,k]
    movsd (%r14, %rbx), %xmm0
    
    # Load neighbors from B
    mov %rbx, %rsi
    add %r8, %rsi
    movsd (%r14, %rsi), %xmm1  # B[i+1,j,k]
    
    mov %rbx, %rsi
    sub %r8, %rsi
    movsd (%r14, %rsi), %xmm2  # B[i-1,j,k]
    
    mov %rbx, %rsi
    add %r15, %rsi
    movsd (%r14, %rsi), %xmm3  # B[i,j+1,k]
    
    mov %rbx, %rsi
    sub %r15, %rsi
    movsd (%r14, %rsi), %xmm4  # B[i,j-1,k]
    
    mov %rbx, %rsi
    add $8, %rsi
    movsd (%r14, %rsi), %xmm5  # B[i,j,k+1]
    
    mov %rbx, %rsi
    sub $8, %rsi
    movsd (%r14, %rsi), %xmm6  # B[i,j,k-1]
    
    # Sum neighbors
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    # Compute 0.125 * sum + 0.25 * center
    mulsd const_0125(%rip), %xmm1
    movsd const_025(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r13, %rbx)
    
    inc %rdx
    jmp .loop_k2
.end_loop_k2:
    inc %rcx
    jmp .loop_j2
.end_loop_j2:
    inc %r11
    jmp .loop_i2
.end_loop_i2:
    
    inc %r10
    jmp .time_loop
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
const_0125:
    .double 0.125
.align 8
const_025:
    .double 0.25

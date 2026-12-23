.section .rodata
.align 8
const_eighth: .double 0.125

.text
.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    
    # Validate inputs: tsteps > 0 and n >= 3
    test %rdi, %rdi
    jle .Ldone_early
    cmp $3, %rsi
    jl .Ldone_early
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # No local variables needed; copy arguments to callee-saved regs
    mov %rdi, %rbx          # rbx = tsteps
    mov %rsi, %r12          # r12 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    
    # Pre-compute frequently used values
    lea -2(%r12), %r8       # r8 = n-2 (loop bound)
    mov %r12, %r13          # r13 = n (for stride)
    
    # Load constant 0.125
    movsd const_eighth(%rip), %xmm7
    
    # Main timestep loop
    xor %rcx, %rcx          # rcx = timestep counter
    
.Ltstep_loop:
    cmp %rbx, %rcx
    jge .Ldone_main
    
    # ===== PASS 1: Compute B from A =====
    mov $1, %r9             # i = 1
.Li_p1:
    cmp %r8, %r9
    jg .Ldone_pass1
    
    mov $1, %r10            # j = 1
.Lj_p1:
    cmp %r8, %r10
    jg .Ldone_j_p1
    
    mov $1, %r11            # k = 1
.Lk_p1:
    cmp %r8, %r11
    jg .Ldone_k_p1
    
    # Calculate byte offset: ((i*n+j)*n+k)*8
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    
    movsd (%r14, %rax), %xmm0  # xmm0 = A[i,j,k]
    
    # D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov %r9, %rdx
    inc %rdx
    imul %r12, %rdx
    add %r10, %rdx
    imul %r12, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm1
    
    mov %r9, %rdx
    dec %rdx
    imul %r12, %rdx
    add %r10, %rdx
    imul %r12, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm2
    
    addsd %xmm2, %xmm1
    movapd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1     # xmm1 = D_i
    
    # D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    inc %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm2
    
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    dec %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm3
    
    addsd %xmm3, %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2     # xmm2 = D_j
    
    # D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    mov %r11, %rsi
    inc %rsi
    add %rsi, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm3
    
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    mov %r11, %rsi
    dec %rsi
    add %rsi, %rdx
    shl $3, %rdx
    movsd (%r14, %rdx), %xmm4
    
    addsd %xmm4, %xmm3
    movapd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3     # xmm3 = D_k
    
    # Compute B[i,j,k] = A[i,j,k] + 0.125*(D_i+D_j+D_k)
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    # Store B[i,j,k]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd %xmm1, (%r15, %rax)
    
    inc %r11
    jmp .Lk_p1
    
.Ldone_k_p1:
    inc %r10
    jmp .Lj_p1
    
.Ldone_j_p1:
    inc %r9
    jmp .Li_p1
    
.Ldone_pass1:
    # ===== PASS 2: Compute A from B =====
    mov $1, %r9
.Li_p2:
    cmp %r8, %r9
    jg .Ldone_pass2
    
    mov $1, %r10
.Lj_p2:
    cmp %r8, %r10
    jg .Ldone_j_p2
    
    mov $1, %r11
.Lk_p2:
    cmp %r8, %r11
    jg .Ldone_k_p2
    
    # Calculate offset for B[i,j,k]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    
    movsd (%r15, %rax), %xmm0  # xmm0 = B[i,j,k]
    
    # D_i using B
    mov %r9, %rdx
    inc %rdx
    imul %r12, %rdx
    add %r10, %rdx
    imul %r12, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm1
    
    mov %r9, %rdx
    dec %rdx
    imul %r12, %rdx
    add %r10, %rdx
    imul %r12, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm2
    
    addsd %xmm2, %xmm1
    movapd %xmm0, %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # D_j using B
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    inc %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm2
    
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    dec %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    add %r11, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm3
    
    addsd %xmm3, %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    # D_k using B
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    mov %r11, %rsi
    inc %rsi
    add %rsi, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm3
    
    mov %r9, %rdx
    imul %r12, %rdx
    mov %r10, %rsi
    imul %r12, %rsi
    add %rsi, %rdx
    mov %r11, %rsi
    dec %rsi
    add %rsi, %rdx
    shl $3, %rdx
    movsd (%r15, %rdx), %xmm4
    
    addsd %xmm4, %xmm3
    movapd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    
    # Compute A[i,j,k] = B[i,j,k] + 0.125*(D_i+D_j+D_k)
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm0, %xmm1
    
    # Store A[i,j,k]
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd %xmm1, (%r14, %rax)
    
    inc %r11
    jmp .Lk_p2
    
.Ldone_k_p2:
    inc %r10
    jmp .Lj_p2
    
.Ldone_j_p2:
    inc %r9
    jmp .Li_p2
    
.Ldone_pass2:
    inc %rcx
    jmp .Ltstep_loop
    
.Ldone_main:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.Ldone_early:
    pop %rbp
    ret

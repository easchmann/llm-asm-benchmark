.globl heat3d

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %rbx       # rbx = tsteps
    mov %rsi, %r13       # r13 = n
    mov %rdx, %r14       # r14 = A
    mov %rcx, %r15       # r15 = B
    
    test %rbx, %rbx
    jle .Lreturn
    test %r13, %r13
    jle .Lreturn
    
    # Precompute n*n in r12
    mov %r13, %r12
    imul %r13, %r12      # r12 = n*n
    
    # Compute n-1 for loop bounds (interior points: 1 <= i,j,k <= n-2)
    mov %r13, %r11
    dec %r11              # r11 = n-1
    
    # Set up constants
    movsd .Lconstant_0125(%rip), %xmm14  # xmm14 = 0.125
    movsd .Lconstant_025(%rip), %xmm13   # xmm13 = 0.25
    
.Lstep_loop:
    # --- Update B from A ---
    
    mov $1, %r8          # i = 1
.Li_loop_A_to_B:
    cmp %r11, %r8
    jge .La_to_b_done
    
    mov $1, %r9          # j = 1
.Lj_loop_A_to_B:
    cmp %r11, %r9
    jge .Li_next_A_to_B
    
    mov $1, %r10         # k = 1
.Lk_loop_A_to_B:
    cmp %r11, %r10
    jge .Lj_next_A_to_B
    
    # Calculate base index: (i*n + j)*n + k
    mov %r8, %rax
    imul %r13, %rax      # i*n
    add %r9, %rax        # i*n + j
    imul %r13, %rax      # (i*n + j)*n
    add %r10, %rax       # (i*n + j)*n + k
    
    # Load center value
    movsd (%r14, %rax, 8), %xmm0
    
    # Calculate sum of neighbors
    xorpd %xmm1, %xmm1   # xmm1 = 0 (accumulator)
    
    # i-1 neighbor (offset = -n*n)
    mov %rax, %rcx
    sub %r12, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # i+1 neighbor (offset = +n*n)
    mov %rax, %rcx
    add %r12, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # j-1 neighbor (offset = -n)
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # j+1 neighbor (offset = +n)
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k-1 neighbor (offset = -1)
    mov %rax, %rcx
    dec %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k+1 neighbor (offset = +1)
    mov %rax, %rcx
    inc %rcx
    movsd (%r14, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute: 0.25*center + 0.125*sum_neighbors
    # (equivalent to: center + 0.125*(sum_neighbors - 6*center))
    movsd %xmm0, %xmm2
    mulsd %xmm13, %xmm2   # 0.25 * center
    mulsd %xmm14, %xmm1   # 0.125 * sum_neighbors
    addsd %xmm2, %xmm1
    
    # Store in B[i,j,k]
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r10
    jmp .Lk_loop_A_to_B
    
.Lj_next_A_to_B:
    inc %r9
    jmp .Lj_loop_A_to_B
    
.Li_next_A_to_B:
    inc %r8
    jmp .Li_loop_A_to_B
    
.La_to_b_done:
    # --- Update A from B ---
    
    mov $1, %r8          # i = 1
.Li_loop_B_to_A:
    cmp %r11, %r8
    jge .Lb_to_a_done
    
    mov $1, %r9          # j = 1
.Lj_loop_B_to_A:
    cmp %r11, %r9
    jge .Li_next_B_to_A
    
    mov $1, %r10         # k = 1
.Lk_loop_B_to_A:
    cmp %r11, %r10
    jge .Lj_next_B_to_A
    
    # Calculate base index: (i*n + j)*n + k
    mov %r8, %rax
    imul %r13, %rax      # i*n
    add %r9, %rax        # i*n + j
    imul %r13, %rax      # (i*n + j)*n
    add %r10, %rax       # (i*n + j)*n + k
    
    # Load center value from B
    movsd (%r15, %rax, 8), %xmm0
    
    # Calculate sum of neighbors in B
    xorpd %xmm1, %xmm1   # xmm1 = 0 (accumulator)
    
    # i-1 neighbor
    mov %rax, %rcx
    sub %r12, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # i+1 neighbor
    mov %rax, %rcx
    add %r12, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # j-1 neighbor
    mov %rax, %rcx
    sub %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # j+1 neighbor
    mov %rax, %rcx
    add %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k-1 neighbor
    mov %rax, %rcx
    dec %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # k+1 neighbor
    mov %rax, %rcx
    inc %rcx
    movsd (%r15, %rcx, 8), %xmm2
    addsd %xmm2, %xmm1
    
    # Compute: 0.25*center + 0.125*sum_neighbors
    movsd %xmm0, %xmm2
    mulsd %xmm13, %xmm2   # 0.25 * center
    mulsd %xmm14, %xmm1   # 0.125 * sum_neighbors
    addsd %xmm2, %xmm1
    
    # Store in A[i,j,k]
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %r10
    jmp .Lk_loop_B_to_A
    
.Lj_next_B_to_A:
    inc %r9
    jmp .Lj_loop_B_to_A
    
.Li_next_B_to_A:
    inc %r8
    jmp .Li_loop_B_to_A
    
.Lb_to_a_done:
    # Decrement tsteps and loop
    dec %rbx
    jnz .Lstep_loop
    
.Lreturn:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lconstant_025:
    .double 0.25
.Lconstant_0125:
    .double 0.125

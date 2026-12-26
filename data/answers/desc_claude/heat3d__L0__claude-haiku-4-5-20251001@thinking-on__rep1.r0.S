.globl heat3d

heat3d:
    # Parameters:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Early exit if tsteps <= 0
    cmp $0, %rdi
    jle .Ldone
    
    mov %rsi, %r8       # r8 = n
    mov %r8, %r13       # r13 = n - 1
    dec %r13
    
    mov %r8, %r14
    imul %r8, %r14      # r14 = n*n
    
    xor %r9, %r9        # r9 = t = 0
    
.Ltstep_loop:
    cmp %rdi, %r9       # Compare t with tsteps
    jge .Ldone          # Exit if t >= tsteps
    
    # ===== Phase 1: B = f(A) =====
    mov $1, %r10        # i = 1
.Li_loop_1:
    cmp %r13, %r10
    jge .Li_loop_1_end
    
    mov %r10, %r11
    imul %r14, %r11     # r11 = i*n*n
    
    mov $1, %r12        # j = 1
.Lj_loop_1:
    cmp %r13, %r12
    jge .Lj_loop_1_end
    
    mov %r12, %r15
    imul %r8, %r15      # r15 = j*n
    add %r11, %r15      # r15 = i*n*n + j*n
    
    mov $1, %rbx        # k = 1
.Lk_loop_1:
    cmp %r13, %rbx
    jge .Lk_loop_1_end
    
    mov %r15, %rax
    add %rbx, %rax      # rax = offset = i*n*n + j*n + k
    
    # Load A[i,j,k] (center)
    movsd (%rdx, %rax, 8), %xmm0
    
    # Load A[i+1,j,k]
    mov %rax, %rsi
    add %r14, %rsi
    movsd (%rdx, %rsi, 8), %xmm1
    
    # Load A[i-1,j,k]
    mov %rax, %rsi
    sub %r14, %rsi
    movsd (%rdx, %rsi, 8), %xmm2
    
    # Load A[i,j+1,k]
    mov %rax, %rsi
    add %r8, %rsi
    movsd (%rdx, %rsi, 8), %xmm3
    
    # Load A[i,j-1,k]
    mov %rax, %rsi
    sub %r8, %rsi
    movsd (%rdx, %rsi, 8), %xmm4
    
    # Load A[i,j,k+1]
    mov %rax, %rsi
    inc %rsi
    movsd (%rdx, %rsi, 8), %xmm5
    
    # Load A[i,j,k-1]
    mov %rax, %rsi
    dec %rsi
    movsd (%rdx, %rsi, 8), %xmm6
    
    # Compute i-direction: 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    mulsd .L0_125(%rip), %xmm1
    
    # Compute j-direction: 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm4
    addsd %xmm4, %xmm3
    mulsd .L0_125(%rip), %xmm3
    
    # Compute k-direction: 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    mulsd .L0_125(%rip), %xmm5
    
    # Sum contributions: xmm1 = dir_i + dir_j + dir_k + A[i,j,k]
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    
    # Store B[i,j,k]
    movsd %xmm1, (%rcx, %rax, 8)
    
    inc %rbx
    jmp .Lk_loop_1
    
.Lk_loop_1_end:
    inc %r12
    jmp .Lj_loop_1
    
.Lj_loop_1_end:
    inc %r10
    jmp .Li_loop_1
    
.Li_loop_1_end:
    
    # ===== Phase 2: A = f(B) =====
    mov $1, %r10
.Li_loop_2:
    cmp %r13, %r10
    jge .Li_loop_2_end
    
    mov %r10, %r11
    imul %r14, %r11
    
    mov $1, %r12
.Lj_loop_2:
    cmp %r13, %r12
    jge .Lj_loop_2_end
    
    mov %r12, %r15
    imul %r8, %r15
    add %r11, %r15
    
    mov $1, %rbx
.Lk_loop_2:
    cmp %r13, %rbx
    jge .Lk_loop_2_end
    
    mov %r15, %rax
    add %rbx, %rax
    
    # Load B[i,j,k] (center)
    movsd (%rcx, %rax, 8), %xmm0
    
    # Load B[i+1,j,k]
    mov %rax, %rsi
    add %r14, %rsi
    movsd (%rcx, %rsi, 8), %xmm1
    
    # Load B[i-1,j,k]
    mov %rax, %rsi
    sub %r14, %rsi
    movsd (%rcx, %rsi, 8), %xmm2
    
    # Load B[i,j+1,k]
    mov %rax, %rsi
    add %r8, %rsi
    movsd (%rcx, %rsi, 8), %xmm3
    
    # Load B[i,j-1,k]
    mov %rax, %rsi
    sub %r8, %rsi
    movsd (%rcx, %rsi, 8), %xmm4
    
    # Load B[i,j,k+1]
    mov %rax, %rsi
    inc %rsi
    movsd (%rcx, %rsi, 8), %xmm5
    
    # Load B[i,j,k-1]
    mov %rax, %rsi
    dec %rsi
    movsd (%rcx, %rsi, 8), %xmm6
    
    # Compute stencil for A (same pattern as phase 1)
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    mulsd .L0_125(%rip), %xmm1
    
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm4
    addsd %xmm4, %xmm3
    mulsd .L0_125(%rip), %xmm3
    
    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    mulsd .L0_125(%rip), %xmm5
    
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    
    # Store A[i,j,k]
    movsd %xmm1, (%rdx, %rax, 8)
    
    inc %rbx
    jmp .Lk_loop_2
    
.Lk_loop_2_end:
    inc %r12
    jmp .Lj_loop_2
    
.Lj_loop_2_end:
    inc %r10
    jmp .Li_loop_2
    
.Li_loop_2_end:
    
    inc %r9
    jmp .Ltstep_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.L0_125:
    .double 0.125

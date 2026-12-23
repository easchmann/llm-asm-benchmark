.globl heat3d
.type heat3d, @function
heat3d:
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp
    
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13       # r13 = n
    mov %rdx, %r14       # r14 = A
    mov %rcx, %r15       # r15 = B
    
    test %r12, %r12
    jz .Lreturn
    test %r13, %r13
    jz .Lreturn
    
    # Precompute offsets in elements
    mov %r13, %rax
    imul %r13, %rax
    mov %rax, (%rsp)         # n*n for ±i
    mov %r13, 8(%rsp)        # n for ±j
    
    xor %r8, %r8             # t = 0
    
.Ltimestep_loop:
    cmp %r12, %r8
    jge .Ltimestep_done
    
    lea -2(%r13), %rbx       # rbx = n-2 (loop limit)
    
    # ============ PHASE 1: Update B from A ============
    mov $1, %r9              # i = 1
.Li_loop1:
    cmp %rbx, %r9
    jg .Li_phase1_done
    
    mov $1, %r10             # j = 1
.Lj_loop1:
    cmp %rbx, %r10
    jg .Lj_phase1_done
    
    mov $1, %r11             # k = 1
.Lk_loop1:
    cmp %rbx, %r11
    jg .Lk_phase1_done
    
    # Compute linear index: ((i*n + j)*n + k)
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load A[i,j,k] (current)
    movsd (%r14, %rax, 8), %xmm3
    
    # Load A[i+1,j,k]
    mov %rax, %rcx
    add (%rsp), %rcx
    movsd (%r14, %rcx, 8), %xmm0
    
    # Load A[i-1,j,k]
    mov %rax, %rcx
    sub (%rsp), %rcx
    movsd (%r14, %rcx, 8), %xmm1
    
    # Load A[i,j+1,k]
    mov %rax, %rcx
    add 8(%rsp), %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    # Load A[i,j-1,k]
    mov %rax, %rcx
    sub 8(%rsp), %rcx
    movsd (%r14, %rcx, 8), %xmm4
    
    # Load A[i,j,k+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r14, %rcx, 8), %xmm5
    
    # Load A[i,j,k-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r14, %rcx, 8), %xmm6
    
    # Compute: 0.125*sum_neighbors + 0.25*current
    addsd %xmm1, %xmm0      # xmm0 = A[i+1] + A[i-1]
    addsd %xmm4, %xmm2      # xmm2 = A[j+1] + A[j-1]
    addsd %xmm6, %xmm5      # xmm5 = A[k+1] + A[k-1]
    
    addsd %xmm2, %xmm0      # xmm0 = sum of 4 from i,j directions
    addsd %xmm5, %xmm0      # xmm0 = sum of all 6 neighbors
    
    mulsd .LC_0125(%rip), %xmm0
    
    movsd %xmm3, %xmm1
    mulsd .LC_025(%rip), %xmm1
    addsd %xmm1, %xmm0      # xmm0 = final result
    
    # Store B[i,j,k]
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r11
    jmp .Lk_loop1
    
.Lk_phase1_done:
    inc %r10
    jmp .Lj_loop1
    
.Lj_phase1_done:
    inc %r9
    jmp .Li_loop1
    
.Li_phase1_done:
    
    # ============ PHASE 2: Update A from B ============
    mov $1, %r9              # i = 1
.Li_loop2:
    cmp %rbx, %r9
    jg .Li_phase2_done
    
    mov $1, %r10             # j = 1
.Lj_loop2:
    cmp %rbx, %r10
    jg .Lj_phase2_done
    
    mov $1, %r11             # k = 1
.Lk_loop2:
    cmp %rbx, %r11
    jg .Lk_phase2_done
    
    # Compute linear index
    mov %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    imul %r13, %rax
    add %r11, %rax
    
    # Load B[i,j,k] (current)
    movsd (%r15, %rax, 8), %xmm3
    
    # Load B[i+1,j,k]
    mov %rax, %rcx
    add (%rsp), %rcx
    movsd (%r15, %rcx, 8), %xmm0
    
    # Load B[i-1,j,k]
    mov %rax, %rcx
    sub (%rsp), %rcx
    movsd (%r15, %rcx, 8), %xmm1
    
    # Load B[i,j+1,k]
    mov %rax, %rcx
    add 8(%rsp), %rcx
    movsd (%r15, %rcx, 8), %xmm2
    
    # Load B[i,j-1,k]
    mov %rax, %rcx
    sub 8(%rsp), %rcx
    movsd (%r15, %rcx, 8), %xmm4
    
    # Load B[i,j,k+1]
    mov %rax, %rcx
    add $1, %rcx
    movsd (%r15, %rcx, 8), %xmm5
    
    # Load B[i,j,k-1]
    mov %rax, %rcx
    sub $1, %rcx
    movsd (%r15, %rcx, 8), %xmm6
    
    # Compute result
    addsd %xmm1, %xmm0
    addsd %xmm4, %xmm2
    addsd %xmm6, %xmm5
    
    addsd %xmm2, %xmm0
    addsd %xmm5, %xmm0
    
    mulsd .LC_0125(%rip), %xmm0
    
    movsd %xmm3, %xmm1
    mulsd .LC_025(%rip), %xmm1
    addsd %xmm1, %xmm0
    
    # Store A[i,j,k]
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %r11
    jmp .Lk_loop2
    
.Lk_phase2_done:
    inc %r10
    jmp .Lj_loop2
    
.Lj_phase2_done:
    inc %r9
    jmp .Li_loop2
    
.Li_phase2_done:
    inc %r8
    jmp .Ltimestep_loop
    
.Ltimestep_done:
.Lreturn:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.LC_0125: .double 0.125
.LC_025:  .double 0.25

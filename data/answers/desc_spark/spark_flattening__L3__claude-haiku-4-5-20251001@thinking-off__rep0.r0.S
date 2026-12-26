.globl spark_flattening
.align 16
spark_flattening:
    // rdi = n, rsi = q, rdx = flat
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $32, %rsp
    
    test %rdi, %rdi
    jle .L_exit
    
    mov %rdi, %r12        // r12 = n
    mov %rsi, %r13        // r13 = q
    mov %rdx, %r14        // r14 = flat
    xor %r15, %r15        // r15 = i (loop counter)
    
    // Constants
    movsd .LC_085(%rip), %xmm6     // 0.85
    movsd .LC_075(%rip), %xmm7     // 0.75
    movsd .LC_025(%rip), %xmm8     // 0.25
    movsd .LC_001(%rip), %xmm9     // 1.0
    movsd .LC_010(%rip), %xmm10    // 0.10 (0.85 - 0.75)
    movsd .LC_050(%rip), %xmm11    // 0.50 (0.75 - 0.25)
    movsd .LC_MIN(%rip), %xmm12    // 1e-99
    
.L_loop_i:
    cmp %r15, %r12
    jle .L_exit
    
    // Initialize min_val to 1.0
    movsd %xmm9, %xmm0     // min_val = 1.0
    
    // Loop over j = i-1, i, i+1
    mov $-1, %r8           // j offset from i
    
.L_loop_j:
    cmp $2, %r8
    jge .L_done_j
    
    // Calculate actual cell index: j_idx = i + j_offset
    mov %r15, %rax
    add %r8, %rax          // rax = actual j index
    
    // Skip if j < 0 or j >= n
    test %rax, %rax
    js .L_next_j
    cmp %rax, %r12
    jle .L_next_j
    
    // Get indices for j-1, j, j+1, j-2, j+2
    mov %rax, %r9
    sub $1, %r9            // j-1 index
    
    mov %rax, %rcx
    add $1, %rcx           // j+1 index
    
    mov %rax, %rbx
    sub $2, %rbx           // j-2 index
    
    mov %rax, %r10
    add $2, %r10           // j+2 index
    
    // Compute actual array indices: cell k is at q[7*(k+3)+offset]
    // Get pressure of j-1, j, j+1, j-2, j+2
    // Pressure is at offset 4 (0=density, 1-3=velocity, 4=pressure)
    
    // Get velocity of j-1 and j+1 for comparison
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax
    add $1, %rax           // velocity x offset
    movsd (%r13,%rax,8), %xmm1  // vx[j-1]
    
    mov %rcx, %rax
    add $3, %rax
    imul $7, %rax
    add $1, %rax
    movsd (%r13,%rax,8), %xmm2  // vx[j+1]
    
    // Check if vx[j+1] < vx[j-1]
    comisd %xmm1, %xmm2
    jae .L_velocity_not_smaller
    
    // Velocity is smaller - compute values
    // Get pressures
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm3  // p[j-1]
    
    mov %rcx, %rax
    add $3, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm4  // p[j+1]
    
    // d = |p[j+1] - p[j-1]|
    movsd %xmm4, %xmm5
    subsd %xmm3, %xmm5
    andpd .LC_ABS(%rip), %xmm5  // xmm5 = d
    
    // Get gamma and pressure at j
    mov %rax, %rax
    sub $3, %rax
    imul $7, %rax
    add $5, %rax
    movsd (%r13,%rax,8), %xmm13  // gamma[j]
    
    mov %rax, %rax
    sub $1, %rax
    movsd (%r13,%rax,8), %xmm14  // p[j]
    
    // Get pressure at j-2 and j+2 for beta computation
    mov %rbx, %rax
    add $3, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm15  // p[j-2]
    
    mov %r10, %rax
    add $3, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r13,%rax,8), %xmm3   // p[j+2]
    
    // delta_p2 = |p[j+2] - p[j-2]|
    movsd %xmm3, %xmm3
    subsd %xmm15, %xmm3
    andpd .LC_ABS(%rip), %xmm3
    
    // Make sure delta_p2 >= 1e-99
    maxsd %xmm12, %xmm3
    
    // beta = d / delta_p2
    movsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    
    // z = d / (gamma * p[j])
    movsd %xmm13, %xmm3
    mulsd %xmm14, %xmm3
    movsd %xmm5, %xmm2
    divsd %xmm3, %xmm2
    
    // First value: (0.85 - beta) / 0.10 clamped to [0, 1]
    movsd %xmm6, %xmm3
    subsd %xmm4, %xmm3
    divsd %xmm10, %xmm3
    maxsd .LC_000(%rip), %xmm3
    minsd %xmm9, %xmm3
    
    // Second value: (0.75 - z) / 0.50 capped at 1
    movsd %xmm7, %xmm1
    subsd %xmm2, %xmm1
    divsd %xmm11, %xmm1
    minsd %xmm9, %xmm1
    
    // Take max of first and second values
    maxsd %xmm1, %xmm3
    
    // Update min_val
    minsd %xmm3, %xmm0
    
    jmp .L_next_j
    
.L_velocity_not_smaller:
    // Velocity is not smaller - value is 1.0
    // min_val stays as is or becomes 1.0
    
.L_next_j:
    add $1, %r8
    jmp .L_loop_j
    
.L_done_j:
    // Store flat[i] = min_val
    movsd %xmm0, (%r14,%r15,8)
    
    add $1, %r15
    jmp .L_loop_i
    
.L_exit:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_000: .double 0.0
.LC_001: .double 1.0
.LC_010: .double 0.10
.LC_025: .double 0.25
.LC_050: .double 0.50
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_MIN: .double 1e-99
.LC_ABS: .quad 0x7fffffffffffffff

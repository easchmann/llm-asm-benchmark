.globl spark_flattening
.align 16
spark_flattening:
    // rdi = n, rsi = q, rdx = flat
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        // r12 = n
    mov %rsi, %r13        // r13 = q
    mov %rdx, %r14        // r14 = flat
    
    // Load constants
    movsd .LC_085(%rip), %xmm14    // 0.85
    movsd .LC_075(%rip), %xmm15    // 0.75
    
    xor %rbx, %rbx        // rbx = i (loop counter)
    
.L_loop_i:
    cmp %rbx, %r12
    jle .L_exit
    
    // Initialize min_val to 1.0
    movsd .LC_001(%rip), %xmm0     // min_val = 1.0
    
    // Loop over j offset: -1, 0, 1
    mov $-1, %r8           // j_offset
    
.L_loop_j:
    cmp $2, %r8
    jge .L_done_j
    
    // j = i + j_offset
    mov %rbx, %rax
    add %r8, %rax          // rax = j
    
    // For cell j, we need cells j-2, j-1, j, j+1, j+2
    // All must be in valid range [-3, n+2]
    mov %rax, %r9
    sub $2, %r9            // j-2 index
    
    // Check bounds: -3 <= j-2 and j+2 <= n+2
    mov %rax, %r10
    add $2, %r10           // j+2 index
    
    cmp $-3, %r9
    jl .L_next_j
    mov %r12, %rcx
    add $2, %rcx
    cmp %rcx, %r10
    jg .L_next_j
    
    // Get pressure at j-1
    mov %rax, %rcx
    sub $1, %rcx
    add $3, %rcx
    imul $56, %rcx         // 7 * 8 bytes
    add $32, %rcx          // pressure offset (4*8)
    movsd (%r13,%rcx), %xmm1  // p[j-1]
    
    // Get pressure at j+1
    mov %rax, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13,%rcx), %xmm2  // p[j+1]
    
    // Get x-velocity at j-1
    mov %rax, %rcx
    sub $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $8, %rcx           // vx offset (1*8)
    movsd (%r13,%rcx), %xmm3  // vx[j-1]
    
    // Get x-velocity at j+1
    mov %rax, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $8, %rcx
    movsd (%r13,%rcx), %xmm4  // vx[j+1]
    
    // Check if vx[j+1] < vx[j-1]
    comisd %xmm3, %xmm4
    jae .L_velocity_not_smaller
    
    // Velocity is smaller - compute conditional value
    // d = |p[j+1] - p[j-1]|
    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5
    andpd .LC_ABS_MASK(%rip), %xmm5  // abs
    
    // Get pressure at j-2
    mov %rax, %rcx
    sub $2, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13,%rcx), %xmm6  // p[j-2]
    
    // Get pressure at j+2
    mov %rax, %rcx
    add $2, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $32, %rcx
    movsd (%r13,%rcx), %xmm7  // p[j+2]
    
    // delta_p2 = |p[j+2] - p[j-2]|
    movsd %xmm7, %xmm8
    subsd %xmm6, %xmm8
    andpd .LC_ABS_MASK(%rip), %xmm8  // abs
    
    // Ensure delta_p2 >= 1e-99
    maxsd .LC_MIN(%rip), %xmm8
    
    // beta = d / delta_p2
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    
    // Get gamma and pressure at j
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $40, %rcx          // gamma offset (5*8)
    movsd (%r13,%rcx), %xmm10  // gamma[j]
    
    mov %rax, %rcx
    add $3, %rcx
    imul $56, %rcx
    add $32, %rcx          // pressure offset (4*8)
    movsd (%r13,%rcx), %xmm11  // p[j]
    
    // z = d / (gamma * p[j])
    movsd %xmm10, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm5, %xmm13
    divsd %xmm12, %xmm13
    
    // First value: (0.85 - beta) / 0.10 clamped to [0, 1]
    movsd %xmm14, %xmm5   // 0.85
    subsd %xmm9, %xmm5
    divsd .LC_010(%rip), %xmm5
    maxsd .LC_000(%rip), %xmm5
    minsd .LC_001(%rip), %xmm5
    
    // Second value: (0.75 - z) / 0.50 capped at 1
    movsd %xmm15, %xmm6   // 0.75
    subsd %xmm13, %xmm6
    divsd .LC_050(%rip), %xmm6
    minsd .LC_001(%rip), %xmm6
    
    // Take max of first and second values
    maxsd %xmm6, %xmm5
    
    // Update min_val
    minsd %xmm5, %xmm0
    
    jmp .L_next_j
    
.L_velocity_not_smaller:
    // Velocity is not smaller - value is 1.0
    // min_val already considers this
    
.L_next_j:
    add $1, %r8
    jmp .L_loop_j
    
.L_done_j:
    // Store flat[i] = min_val
    movsd %xmm0, (%r14,%rbx,8)
    
    add $1, %rbx
    jmp .L_loop_i
    
.L_exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $64, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.LC_000: .double 0.0
.LC_001: .double 1.0
.LC_010: .double 0.10
.LC_050: .double 0.50
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_MIN: .double 1e-99
.LC_ABS_MASK: .quad 0x7fffffffffffffff

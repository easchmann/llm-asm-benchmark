.section .rodata
.LC0:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

.section .text
.globl jacobi1d

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    cmp $1, %rdi
    jl .L_end
    cmp $3, %rsi
    jl .L_end
    
    xor %r8, %r8
    
.L_step_loop:
    cmp %r8, %rdi
    jge .L_end
    
    # Compute B from A
    mov $1, %r9
    
.L_compute_B_loop:
    lea -1(%rsi), %r10
    cmp %r9, %r10
    jle .L_start_compute_A
    
    lea -5(%rsi), %r10
    cmp %r9, %r10
    jl .L_compute_B_scalar
    
    # SIMD path: process 4 elements at once
    mov %r9, %r11
    sal $3, %r11
    
    vmovdqu -8(%rdx,%r11), %ymm0
    vmovdqu (%rdx,%r11), %ymm1
    vmovdqu 8(%rdx,%r11), %ymm2
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    
    vmovdqu .LC0(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0
    
    vmovdqu %ymm0, (%rcx,%r11)
    
    add $4, %r9
    jmp .L_compute_B_loop
    
.L_compute_B_scalar:
    lea -1(%rsi), %r10
    cmp %r9, %r10
    jle .L_start_compute_A
    
    mov %r9, %r11
    sal $3, %r11
    
    movsd -8(%rdx,%r11), %xmm0
    movsd (%rdx,%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdx,%r11), %xmm1
    addsd %xmm1, %xmm0
    
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    movsd %xmm0, (%rcx,%r11)
    
    inc %r9
    jmp .L_compute_B_loop
    
.L_start_compute_A:
    # Compute A from B
    mov $1, %r9
    
.L_compute_A_loop:
    lea -1(%rsi), %r10
    cmp %r9, %r10
    jle .L_next_step
    
    lea -5(%rsi), %r10
    cmp %r9, %r10
    jl .L_compute_A_scalar
    
    # SIMD path: process 4 elements at once
    mov %r9, %r11
    sal $3, %r11
    
    vmovdqu -8(%rcx,%r11), %ymm0
    vmovdqu (%rcx,%r11), %ymm1
    vmovdqu 8(%rcx,%r11), %ymm2
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    
    vmovdqu .LC0(%rip), %ymm1
    vdivpd %ymm1, %ymm0, %ymm0
    
    vmovdqu %ymm0, (%rdx,%r11)
    
    add $4, %r9
    jmp .L_compute_A_loop
    
.L_compute_A_scalar:
    lea -1(%rsi), %r10
    cmp %r9, %r10
    jle .L_next_step
    
    mov %r9, %r11
    sal $3, %r11
    
    movsd -8(%rcx,%r11), %xmm0
    movsd (%rcx,%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rcx,%r11), %xmm1
    addsd %xmm1, %xmm0
    
    movsd .LC0(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    movsd %xmm0, (%rdx,%r11)
    
    inc %r9
    jmp .L_compute_A_loop
    
.L_next_step:
    inc %r8
    jmp .L_step_loop
    
.L_end:
    ret

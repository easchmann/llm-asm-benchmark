.globl atax
.text

atax:
    xor %r10, %r10
.L_phase1_loop_i:
    cmp %rdi, %r10
    jge .L_phase2_start
    
    xorpd %xmm0, %xmm0
    xor %r11, %r11
    
.L_phase1_loop_j:
    cmp %rsi, %r11
    jge .L_phase1_next_i
    
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%rdx, %rax, 8), %xmm1
    
    movsd (%rcx, %r11, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_phase1_loop_j
    
.L_phase1_next_i:
    movsd %xmm0, (%r9, %r10, 8)
    inc %r10
    jmp .L_phase1_loop_i
    
.L_phase2_start:
    xor %r10, %r10
    
.L_phase2_loop_j:
    cmp %rsi, %r10
    jge .L_done
    
    xorpd %xmm0, %xmm0
    xor %r11, %r11
    
.L_phase2_loop_i:
    cmp %rdi, %r11
    jge .L_phase2_next_j
    
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%rdx, %rax, 8), %xmm1
    
    movsd (%r9, %r11, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .L_phase2_loop_i
    
.L_phase2_next_j:
    movsd %xmm0, (%r8, %r10, 8)
    inc %r10
    jmp .L_phase2_loop_j
    
.L_done:
    ret

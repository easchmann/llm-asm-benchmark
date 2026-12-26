.globl bicg
.align 16
bicg:
    mov 8(%rsp), %r10
    
    vpxor %xmm0, %xmm0, %xmm0
    test %rdi, %rdi
    jz skip_init_s
    
    xor %rax, %rax
init_s_loop:
    cmp %rax, %rdi
    jge skip_init_s
    vmovsd %xmm0, (%rcx, %rax, 8)
    inc %rax
    jmp init_s_loop
    
skip_init_s:
    xor %r11, %r11
    jmp check_i
    
loop_i:
    vmovsd (%r10, %r11, 8), %xmm1
    
    xor %r12, %r12
    vpxor %xmm2, %xmm2, %xmm2
    
loop_j:
    cmp %r12, %rdi
    jge loop_j_done
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    shl $3, %rax
    
    vmovsd (%rdx, %rax), %xmm3
    
    vmovsd (%rcx, %r12, 8), %xmm4
    vmulsd %xmm1, %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %r12, 8)
    
    vmovsd (%r9, %r12, 8), %xmm6
    vmulsd %xmm6, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r12
    jmp loop_j
    
loop_j_done:
    vmovsd %xmm2, (%r8, %r11, 8)
    
    inc %r11
check_i:
    cmp %r11, %rsi
    jl loop_i
    
    ret

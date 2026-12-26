.section .data
NET:
    .byte 0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 1, 2, 5, 6
    .byte 0, 4, 3, 7, 1, 5, 2, 6, 1, 4, 3, 6, 2, 4, 3, 5, 3, 4

.section .text
.globl sort8
sort8:
    push    %r12
    
    test    %rdi, %rdi
    jz      .L_done
    
    xor     %r8, %r8
    lea     NET(%rip), %r11
    
.L_group_loop:
    cmp     %rdi, %r8
    jge     .L_done
    
    lea     (%rsi, %r8, 8), %r9
    xor     %r10, %r10
    
.L_compare_loop:
    cmp     $19, %r10
    jge     .L_next_group
    
    movzbl  (%r11, %r10, 2), %eax
    movzbl  1(%r11, %r10, 2), %ecx
    
    mov     (%r9, %rax, 8), %rdx
    mov     (%r9, %rcx, 8), %r12
    
    cmp     %r12, %rdx
    jle     .L_no_swap
    
    mov     %r12, (%r9, %rax, 8)
    mov     %rdx, (%r9, %rcx, 8)
    
.L_no_swap:
    inc     %r10
    jmp     .L_compare_loop
    
.L_next_group:
    add     $8, %r8
    jmp     .L_group_loop
    
.L_done:
    pop     %r12
    ret

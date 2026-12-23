.globl fft
.text
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    cmp $1, %rdi
    je .L_base_case
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    mov %r12, %rax
    shr $1, %rax
    
    mov %rax, %rbx
    shl $5, %rbx
    
    sub %rbx, %rsp
    and $-16, %rsp
    
    mov %rsp, %r8
    lea (%r8,%rax,8), %r9
    lea (%r9,%rax,8), %r10
    lea (%r10,%rax,8), %r11
    
    xor %rcx, %rcx
    
.L_split:
    cmp %r12, %rcx
    jge .L_split_done
    
    mov %rcx, %rsi
    shr $1, %rsi
    
    test $1, %rcx
    jz .L_even
    
    movsd 0(%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, 0(%r9,%rsi,8)
    movsd %xmm1, 8(%r9,%rsi,8)
    jmp .L_next
    
.L_even:
    movsd 0(%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, 0(%r8,%rsi,8)
    movsd %xmm1, 8(%r8,%rsi,8)
    
.L_next:
    inc %rcx
    jmp .L_split
    
.L_split_done:
    mov %r12, %rdi
    shr $1, %rdi
    mov %r13, %rsi
    mov %r10, %rdx
    mov %r8, %rcx
    call fft
    
    mov %r12, %rdi
    shr $1, %rdi
    mov %r13, %rsi
    mov %r11, %rdx
    mov %r9, %rcx
    call fft
    
    mov %r12, %rax
    shr $1, %rax
    xor %rcx, %rcx
    
.L_combine:
    cmp %rax, %rcx
    jge .L_combine_end
    
    movsd 0(%r8,%rcx,8), %xmm0
    movsd 8(%r8,%rcx,8), %xmm1
    movsd 0(%r9,%rcx,8), %xmm2
    movsd 8(%r9,%rcx,8), %xmm3
    movsd 0(%r13,%rcx,8), %xmm4
    movsd 8(%r13,%rcx,8), %xmm5
    
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    movapd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    mov %rcx, %rbx
    shl $1, %rbx
    movsd %xmm8, 0(%r15,%rbx,8)
    
    movapd %xmm1, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, 8(%r15,%rbx,8)
    
    mov %rcx, %rbx
    add %rax, %rbx
    shl $1, %rbx
    
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm8, 0(%r15,%rbx,8)
    
    movapd %xmm1, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, 8(%r15,%rbx,8)
    
    inc %rcx
    jmp .L_combine
    
.L_combine_end:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_base_case:
    movsd 0(%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, 0(%rcx)
    movsd %xmm1, 8(%rcx)
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

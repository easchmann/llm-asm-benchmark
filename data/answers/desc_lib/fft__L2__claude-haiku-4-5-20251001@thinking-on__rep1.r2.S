.globl fft

fft:
    cmp $1, %rdi
    je .Lbase_case
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Allocate 32*n bytes on stack
    mov %rdi, %rax
    imul $32, %rax
    sub %rax, %rsp
    and $-16, %rsp
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    mov %r12, %rax
    shr %rax
    mov %rax, %rbx
    
    # Calculate buffer pointers
    mov %rsp, %r8
    mov %rbx, %rax
    shl $3, %rax
    lea 0(%r8,%rax), %r9
    lea 0(%r9,%rax), %r10
    lea 0(%r10,%rax), %r11
    
    xor %rcx, %rcx
.Lextract_even:
    cmp %rbx, %rcx
    jge .Lextract_even_done
    
    mov %rcx, %rax
    shl $4, %rax
    movsd 0(%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, 0(%r8,%rax)
    movsd %xmm1, 8(%r8,%rax)
    
    inc %rcx
    jmp .Lextract_even

.Lextract_even_done:
    xor %rcx, %rcx
.Lextract_odd:
    cmp %rbx, %rcx
    jge .Lextract_odd_done
    
    mov %rcx, %rax
    shl $4, %rax
    add $16, %rax
    movsd 0(%r14,%rax), %xmm0
    movsd 8(%r14,%rax), %xmm1
    
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, 0(%r9,%rax)
    movsd %xmm1, 8(%r9,%rax)
    
    inc %rcx
    jmp .Lextract_odd

.Lextract_odd_done:
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    mov %r11, %rcx
    call fft
    
    xor %rcx, %rcx
.Lcombine:
    cmp %rbx, %rcx
    jge .Lcombine_done
    
    mov %rcx, %rax
    shl $3, %rax
    
    movsd 0(%r10,%rax), %xmm0
    movsd 8(%r10,%rax), %xmm1
    movsd 0(%r11,%rax), %xmm2
    movsd 8(%r11,%rax), %xmm3
    
    mov %rcx, %rax
    shl $4, %rax
    movsd 0(%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    
    movapd %xmm4, %xmm6
    mulsd %xmm2, %xmm6
    movapd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    movapd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    movapd %xmm5, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    mov %rcx, %rax
    shl $3, %rax
    movsd %xmm0, 0(%r15,%rax)
    movsd %xmm1, 8(%r15,%rax)
    
    mov %rcx, %rax
    shl $3, %rax
    movsd 0(%r10,%rax), %xmm0
    movsd 8(%r10,%rax), %xmm1
    subsd %xmm6, %xmm0
    subsd %xmm7, %xmm1
    mov %rcx, %rax
    add %rbx, %rax
    shl $3, %rax
    movsd %xmm0, 0(%r15,%rax)
    movsd %xmm1, 8(%r15,%rax)
    
    inc %rcx
    jmp .Lcombine

.Lcombine_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lbase_case:
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

.section .rodata
    .align 8
    inv_three: .double 0.3333333333333333

.text
.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    cmp $0, %rdi
    jle .done
    
    cmp $2, %rsi
    jle .done
    
    movsd inv_three(%rip), %xmm7
    
.time_loop:
    mov $1, %r8
    lea -2(%rsi), %r9
    
.b_loop:
    cmp %r9, %r8
    jg .b_loop_end
    
    mov %r8, %r10
    dec %r10
    movsd (%rdx, %r10, 8), %xmm0
    movsd (%rdx, %r8, 8), %xmm1
    addsd %xmm1, %xmm0
    mov %r8, %r10
    inc %r10
    movsd (%rdx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    
    inc %r8
    jmp .b_loop
    
.b_loop_end:
    mov $1, %r8
    
.a_loop:
    cmp %r9, %r8
    jg .a_loop_end
    
    mov %r8, %r10
    dec %r10
    movsd (%rcx, %r10, 8), %xmm0
    movsd (%rcx, %r8, 8), %xmm1
    addsd %xmm1, %xmm0
    mov %r8, %r10
    inc %r10
    movsd (%rcx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r8
    jmp .a_loop
    
.a_loop_end:
    dec %rdi
    jnz .time_loop
    
.done:
    ret

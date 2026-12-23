.text
.globl jacobi1d

jacobi1d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    
    test %rdi, %rdi
    jle .exit
    
    cmp $3, %rsi
    jl .exit
    
    movsd .LC0(%rip), %xmm0  # Load 3.0
    lea -1(%rsi), %r10       # r10 = n - 1
    
.t_loop:
    # First inner loop: update B from A
    mov $1, %rax
.i_loop_b:
    cmp %r10, %rax
    jge .i_loop_b_done
    
    movsd -8(%rdx, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    movsd 8(%rdx, %rax, 8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %rax, 8)
    
    add $1, %rax
    jmp .i_loop_b
    
.i_loop_b_done:
    
    # Second inner loop: update A from B
    mov $1, %rax
.i_loop_a:
    cmp %r10, %rax
    jge .i_loop_a_done
    
    movsd -8(%rcx, %rax, 8), %xmm1
    movsd (%rcx, %rax, 8), %xmm2
    movsd 8(%rcx, %rax, 8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rax, 8)
    
    add $1, %rax
    jmp .i_loop_a
    
.i_loop_a_done:
    
    sub $1, %rdi
    jnz .t_loop
    
.exit:
    ret

.section .rodata
.LC0:
    .double 3.0

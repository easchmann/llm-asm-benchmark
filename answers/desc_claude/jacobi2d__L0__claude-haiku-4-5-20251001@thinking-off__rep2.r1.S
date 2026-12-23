.globl jacobi2d
.section .text

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jle .L_exit
    
    cmpq $3, %rsi
    jl .L_exit
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    
    movsd .L_const_0_2(%rip), %xmm0
    
    /* Precompute n*8 for offset calculations */
    movq %r13, %r11
    shlq $3, %r11           /* r11 = n * 8 */
    
.L_tstep_loop:
    movq $1, %r8
    
.L_first_i_loop:
    cmpq %r13, %r8
    jge .L_first_i_done
    
    movq $1, %r9
    movq %r13, %r10
    decq %r10
    
.L_first_j_loop:
    cmpq %r10, %r9
    jge .L_first_j_done
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    shlq $3, %rax           /* rax = (i*n + j) * 8 */
    
    /* Load 5 values from A */
    movsd (%r14,%rax,1), %xmm1   /* A[i*n+j] */
    movsd -8(%r14,%rax,1), %xmm2 /* A[i*n+j-1] */
    movsd 8(%r14,%rax,1), %xmm3  /* A[i*n+j+1] */
    movq %rax, %rbx
    addq %r11, %rbx
    movsd (%r14,%rbx,1), %xmm4   /* A[(i+1)*n+j] */
    movq %rax, %rbx
    subq %r11, %rbx
    movsd (%r14,%rbx,1), %xmm5   /* A[(i-1)*n+j] */
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r15,%rax,1)
    
    incq %r9
    jmp .L_first_j_loop
    
.L_first_j_done:
    incq %r8
    jmp .L_first_i_loop
    
.L_first_i_done:
    
    movq $1, %r8
    
.L_second_i_loop:
    cmpq %r13, %r8
    jge .L_second_i_done
    
    movq $1, %r9
    movq %r13, %r10
    decq %r10
    
.L_second_j_loop:
    cmpq %r10, %r9
    jge .L_second_j_done
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    shlq $3, %rax
    
    movsd (%r15,%rax,1), %xmm1
    movsd -8(%r15,%rax,1), %xmm2
    movsd 8(%r15,%rax,1), %xmm3
    movq %rax, %rbx
    addq %r11, %rbx
    movsd (%r15,%rbx,1), %xmm4
    movq %rax, %rbx
    subq %r11, %rbx
    movsd (%r15,%rbx,1), %xmm5
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r14,%rax,1)
    
    incq %r9
    jmp .L_second_j_loop
    
.L_second_j_done:
    incq %r8
    jmp .L_second_i_loop
    
.L_second_i_done:
    
    decq %r12
    jnz .L_tstep_loop
    
.L_exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.section .data
.align 8
.L_const_0_2:
    .double 0.2

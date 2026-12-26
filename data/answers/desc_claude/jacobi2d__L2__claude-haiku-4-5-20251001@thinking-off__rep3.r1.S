.globl jacobi2d
.section .text
.align 16

jacobi2d:
    /* Arguments (System V AMD64 ABI):
       rdi = tsteps
       rsi = n
       rdx = A (pointer to double array)
       rcx = B (pointer to double array)
    */
    
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Save arguments */
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Check if tsteps <= 0 or n < 3 */
    cmpq $0, %r12
    jle .done
    cmpq $3, %r13
    jl .done
    
    /* Precompute constant 0.2 in XMM0 */
    movsd .LC0(%rip), %xmm0
    
    /* Main time step loop */
    xorq %rbx, %rbx        /* rbx = step counter */
    
.step_loop:
    cmpq %r12, %rbx
    jge .done
    
    /* First: update B from A */
    movq $1, %r8           /* i = 1 */
.i_loop_b:
    cmpq %r13, %r8
    jge .i_loop_b_end
    
    movq %r8, %rax
    imulq %r13, %rax       /* rax = i * n */
    
    movq $1, %r9           /* j = 1 */
.j_loop_b:
    cmpq %r13, %r9
    jge .j_loop_b_end
    
    movq %rax, %r10
    addq %r9, %r10         /* r10 = i*n + j */
    
    movsd (%r14,%r10,8), %xmm1
    movsd -8(%r14,%r10,8), %xmm2
    movsd 8(%r14,%r10,8), %xmm3
    
    movq %r10, %r11
    subq %r13, %r11
    movsd (%r14,%r11,8), %xmm4
    
    movq %r10, %r11
    addq %r13, %r11
    movsd (%r14,%r11,8), %xmm5
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r15,%r10,8)
    
    incq %r9
    jmp .j_loop_b
    
.j_loop_b_end:
    incq %r8
    jmp .i_loop_b
    
.i_loop_b_end:
    
    /* Second: update A from B */
    movq $1, %r8           /* i = 1 */
.i_loop_a:
    cmpq %r13, %r8
    jge .i_loop_a_end
    
    movq %r8, %rax
    imulq %r13, %rax       /* rax = i * n */
    
    movq $1, %r9           /* j = 1 */
.j_loop_a:
    cmpq %r13, %r9
    jge .j_loop_a_end
    
    movq %rax, %r10
    addq %r9, %r10         /* r10 = i*n + j */
    
    movsd (%r15,%r10,8), %xmm1
    movsd -8(%r15,%r10,8), %xmm2
    movsd 8(%r15,%r10,8), %xmm3
    
    movq %r10, %r11
    subq %r13, %r11
    movsd (%r15,%r11,8), %xmm4
    
    movq %r10, %r11
    addq %r13, %r11
    movsd (%r15,%r11,8), %xmm5
    
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm0, %xmm1
    
    movsd %xmm1, (%r14,%r10,8)
    
    incq %r9
    jmp .j_loop_a
    
.j_loop_a_end:
    incq %r8
    jmp .i_loop_a
    
.i_loop_a_end:
    
    /* Next time step */
    incq %rbx
    jmp .step_loop
    
.done:
    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.LC0: .double 0.2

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
    
    /* Test if step is even or odd to determine which array gets updated */
    testq $1, %rbx
    jz .step_even
    
    /* Odd step: update A from B */
    movq %r15, %rsi        /* source = B */
    movq %r14, %rdi        /* dest = A */
    jmp .do_step
    
.step_even:
    /* Even step: update B from A */
    movq %r14, %rsi        /* source = A */
    movq %r15, %rdi        /* dest = B */
    
.do_step:
    /* rsi = source array, rdi = dest array */
    /* r13 = n, r14 = A, r15 = B, xmm0 = 0.2 */
    
    /* Outer loop: i from 1 to n-2 */
    movq $1, %r8           /* i = 1 */
    
.i_loop:
    cmpq %r13, %r8
    jge .i_loop_end
    
    /* Compute offset for row i: i * n */
    movq %r8, %rax
    imulq %r13, %rax       /* rax = i * n */
    
    /* Inner loop: j from 1 to n-2 */
    movq $1, %r9           /* j = 1 */
    
.j_loop:
    cmpq %r13, %r9
    jge .j_loop_end
    
    /* Compute linear index for (i,j): i*n + j */
    movq %rax, %r10
    addq %r9, %r10         /* r10 = i*n + j */
    
    /* Load 5 values from source array:
       A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j]
    */
    
    /* Offset for (i, j) */
    movsd (%rsi,%r10,8), %xmm1
    
    /* Offset for (i, j-1) = i*n + (j-1) = i*n + j - 1 */
    movsd -8(%rsi,%r10,8), %xmm2
    
    /* Offset for (i, j+1) = i*n + (j+1) = i*n + j + 1 */
    movsd 8(%rsi,%r10,8), %xmm3
    
    /* Offset for (i-1, j) = (i-1)*n + j */
    movq %r10, %r11
    subq %r13, %r11        /* r11 = i*n + j - n = (i-1)*n + j */
    movsd (%rsi,%r11,8), %xmm4
    
    /* Offset for (i+1, j) = (i+1)*n + j */
    movq %r10, %r11
    addq %r13, %r11        /* r11 = i*n + j + n = (i+1)*n + j */
    movsd (%rsi,%r11,8), %xmm5
    
    /* Compute sum: xmm1 + xmm2 + xmm3 + xmm4 + xmm5 */
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    /* Multiply by 0.2 */
    mulsd %xmm0, %xmm1
    
    /* Store result in destination array at (i, j) */
    movsd %xmm1, (%rdi,%r10,8)
    
    /* Next j */
    incq %r9
    jmp .j_loop
    
.j_loop_end:
    /* Next i */
    incq %r8
    jmp .i_loop
    
.i_loop_end:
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

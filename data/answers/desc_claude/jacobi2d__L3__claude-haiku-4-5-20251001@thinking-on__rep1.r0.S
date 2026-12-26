.globl jacobi2d
.text
jacobi2d:
    testq   %rdi, %rdi
    jz      .done
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B
    
    movsd   .const(%rip), %xmm6
    
    leaq    -1(%r13), %r10  # r10 = n - 1
    
.tstep_loop:
    # Update B from A
    movq    $1, %r8         # i = 1
.b_i_loop:
    cmpq    %r10, %r8
    jge     .a_loop_start
    
    movq    $1, %r9         # j = 1
.b_j_loop:
    cmpq    %r10, %r9
    jge     .b_i_next
    
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    
    movsd   (%r14, %rax, 8), %xmm0
    
    movq    %r8, %rbx
    decq    %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    movsd   (%r14, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    movq    %r8, %rbx
    incq    %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    movsd   (%r14, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    movq    %r8, %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    decq    %rbx
    movsd   (%r14, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    movq    %r8, %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    incq    %rbx
    movsd   (%r14, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r15, %rax, 8)
    
    incq    %r9
    jmp     .b_j_loop
    
.b_i_next:
    incq    %r8
    jmp     .b_i_loop
    
.a_loop_start:
    # Update A from B
    movq    $1, %r8         # i = 1
.a_i_loop:
    cmpq    %r10, %r8
    jge     .tstep_done
    
    movq    $1, %r9         # j = 1
.a_j_loop:
    cmpq    %r10, %r9
    jge     .a_i_next
    
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    
    movsd   (%r15, %rax, 8), %xmm0
    
    movq    %r8, %rbx
    decq    %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    movsd   (%r15, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    movq    %r8, %rbx
    incq    %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    movsd   (%r15, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    movq    %r8, %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    decq    %rbx
    movsd   (%r15, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    movq    %r8, %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx
    incq    %rbx
    movsd   (%r15, %rbx, 8), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r14, %rax, 8)
    
    incq    %r9
    jmp     .a_j_loop
    
.a_i_next:
    incq    %r8
    jmp     .a_i_loop
    
.tstep_done:
    decq    %r12
    jnz     .tstep_loop
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.done:
    ret

.section .rodata
.align 8
.const:
    .double 0.2

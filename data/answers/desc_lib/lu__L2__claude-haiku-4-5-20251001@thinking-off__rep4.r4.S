.globl lu
.section .text

lu:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = A
    movq %rdx, %r14        # r14 = ipiv
    xorq %r15, %r15        # r15 = k (current column)
    xorq %rbx, %rbx        # rbx = return value (first zero pivot + 1, or 0)
    
.loop_k:
    cmpq %r12, %r15
    jge .done
    
    movq %r15, %r8         # r8 = max_idx = k
    movq %r15, %r10
    imulq %r12, %r10
    addq %r15, %r10
    movsd (%r13,%r10,8), %xmm0
    
    leaq .abs_mask(%rip), %r11
    movsd (%r11), %xmm7
    andpd %xmm7, %xmm0
    movsd %xmm0, %xmm1
    
    movq %r15, %r9
    incq %r9
    
.loop_pivot:
    cmpq %r12, %r9
    jge .pivot_found
    
    movq %r9, %r10
    imulq %r12, %r10
    addq %r15, %r10
    movsd (%r13,%r10,8), %xmm2
    
    leaq .abs_mask(%rip), %r11
    movsd (%r11), %xmm7
    andpd %xmm7, %xmm2
    
    ucomisd %xmm1, %xmm2
    jbe .skip_update_pivot
    
    movq %r9, %r8
    movsd %xmm2, %xmm1
    
.skip_update_pivot:
    incq %r9
    jmp .loop_pivot
    
.pivot_found:
    movq %r8, (%r14,%r15,8)
    
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    je .pivot_is_zero
    
.pivot_nonzero:
    cmpq %r15, %r8
    je .no_swap
    
    xorq %r9, %r9
.swap_loop:
    cmpq %r12, %r9
    jge .swap_done
    
    movq %r15, %r10
    imulq %r12, %r10
    addq %r9, %r10
    
    movq %r8, %r11
    imulq %r12, %r11
    addq %r9, %r11
    
    movsd (%r13,%r10,8), %xmm0
    movsd (%r13,%r11,8), %xmm4
    movsd %xmm4, (%r13,%r10,8)
    movsd %xmm0, (%r13,%r11,8)
    
    incq %r9
    jmp .swap_loop
    
.swap_done:
.no_swap:
    movq %r15, %r9
    imulq %r12, %r9
    addq %r15, %r9
    movsd (%r13,%r9,8), %xmm0
    
    movq %r15, %r9
    incq %r9
    
.divide_loop:
    cmpq %r12, %r9
    jge .divide_done
    
    movq %r9, %r10
    imulq %r12, %r10
    addq %r15, %r10
    
    movsd (%r13,%r10,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%r10,8)
    
    incq %r9
    jmp .divide_loop
    
.divide_done:
    movq %r15, %r9
    incq %r9
    
.update_i:
    cmpq %r12, %r9
    jge .update_done
    
    movq %r15, %r10
    incq %r10
    
.update_j:
    cmpq %r12, %r10
    jge .update_i_next
    
    movq %r9, %r11
    imulq %r12, %r11
    addq %r15, %r11
    movsd (%r13,%r11,8), %xmm2
    
    movq %r15, %r11
    imulq %r12, %r11
    addq %r10, %r11
    movsd (%r13,%r11,8), %xmm1
    
    mulsd %xmm1, %xmm2
    
    movq %r9, %r11
    imulq %r12, %r11
    addq %r10, %r11
    movsd (%r13,%r11,8), %xmm0
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r13,%r11,8)
    
    incq %r10
    jmp .update_j
    
.update_i_next:
    incq %r9
    jmp .update_i
    
.update_done:
    incq %r15
    jmp .loop_k

.pivot_is_zero:
    testq %rbx, %rbx
    jnz .skip_set_return
    movq %r15, %rbx
    incq %rbx
.skip_set_return:
    incq %r15
    jmp .loop_k
    
.done:
    movq %rbx, %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.align 8
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF

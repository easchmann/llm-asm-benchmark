.section .text
.globl popcount
popcount:
    xorq %rcx, %rcx

.outer_loop:
    cmpq %rdi, %rcx
    jge .done
    
    movq (%rsi,%rcx,8), %rax
    xorq %r8, %r8
    
.inner_loop:
    testq %rax, %rax
    jz .inner_done
    
    movq %rax, %r9
    decq %r9
    andq %r9, %rax
    incq %r8
    jmp .inner_loop
    
.inner_done:
    movq %r8, (%rdx,%rcx,8)
    incq %rcx
    jmp .outer_loop
    
.done:
    ret

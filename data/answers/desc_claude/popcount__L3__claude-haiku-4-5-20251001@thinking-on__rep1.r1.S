.globl popcount
popcount:
    xor %rcx, %rcx
.loop:
    cmp %rcx, %rdi
    jge .done
    
    movq (%rsi, %rcx, 8), %rax
    xor %r8, %r8
    
.count_bits:
    test %rax, %rax
    jz .write_count
    
    lea -1(%rax), %r9
    and %r9, %rax
    inc %r8
    jmp .count_bits
    
.write_count:
    movq %r8, (%rdx, %rcx, 8)
    inc %rcx
    jmp .loop
    
.done:
    ret

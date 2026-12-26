.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# Arguments:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp      # align stack

    # Zero out hist array
    mov %rdx, %rax
    mov %rcx, %r8
    xor %r9d, %r9d
    # Hist is zeroed in chunks of 4 using SSE2
    pxor %xmm0, %xmm0
    
    # Clear hist (nbins elements)
    mov %rdx, %r10
    test %r10, %r10
    jz .Lclear_done
    
    # Clear 4 elements at a time
    xor %r11d, %r11d
.Lclear_loop:
    cmp %rdx, %r11
    jge .Lclear_done
    cmp $4, %r11
    jge .Lclear_skip
    # Clear up to 4 elements
    movq %xmm0, (%r8,%r11,8)
    addq $4, %r11
    jmp .Lclear_loop
.Lclear_skip:
    # Clear remaining using scalar loop
    mov %r10, %r12
    xor %r13d, %r13d
.Lclear_scalar:
    cmp %r10, %r13
    jge .Lclear_done
    movq $0, (%r8,%r13,8)
    inc %r13
    jmp .Lclear_scalar
.Lclear_done:

    # Process data array
    mov %rdi, %rax      # n
    test %rax, %rax
    jz .Ldone

    # Main histogram loop
    xor %r12d, %r12d    # i = 0
.Lloop:
    cmp %rdi, %r12
    jge .Ldone
    
    # Load data[i]
    mov (%rsi,%r12,8), %rbx  # data[i]
    
    # Increment hist[data[i]]
    incq (%rcx,%rbx,8)
    
    inc %r12
    jmp .Lloop

.Ldone:
    # Restore callee-saved registers
    addq $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size histogram, .-histogram

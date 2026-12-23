    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Move arguments to callee-saved registers
    mov %rdi, %r12          # n
    mov %rsi, %r13          # data
    mov %rdx, %r14          # nbins
    mov %rcx, %rbx          # hist

    # Zero out hist array
    xor %eax, %eax
    shl $3, %r14            # nbins * 8 bytes
    mov %r14, %rcx          # byte count
    mov %rbx, %rsi          # hist pointer
    xor %edx, %edx          # offset
    
.Lzero_loop:
    cmp %rcx, %rdx
    jge .Lzero_done
    movq $0, (%rsi,%rdx)
    add $8, %rdx
    jmp .Lzero_loop
.Lzero_done:

    # Restore nbins from byte count
    shr $3, %r14

    # Main histogram loop
    test %r12, %r12
    jz .Ldone

    xor %eax, %eax          # i = 0
.Lloop:
    mov (%r13,%rax,8), %rdx # data[i]
    incq (%rbx,%rdx,8)      # hist[data[i]]++
    inc %rax
    cmp %r12, %rax
    jb .Lloop

.Ldone:
    # Restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size histogram, .-histogram

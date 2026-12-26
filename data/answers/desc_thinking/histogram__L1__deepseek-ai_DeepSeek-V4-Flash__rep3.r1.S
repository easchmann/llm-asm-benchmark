.globl histogram
.text

histogram:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save runtime arguments in callee-saved registers
    mov %rdi, %r12               # r12 = n
    mov %rsi, %r13               # r13 = data
    mov %rdx, %r14               # r14 = nbins
    mov %rcx, %r15               # r15 = hist base

    # Zero the histogram
    xor %eax, %eax
    mov %r14, %rbx               # rbx = nbins (counter)
    mov %r15, %rdi               # rdi = moving pointer into hist

.Lzero_loop:
    test %rbx, %rbx
    jz .Lzero_done
    movq $0, (%rdi)
    add $8, %rdi
    dec %rbx
    jmp .Lzero_loop
.Lzero_done:

    # Process data array
    xor %ecx, %ecx               # i = 0

.Ldata_loop:
    cmp %r12, %rcx
    jge .Ldone

    mov (%r13,%rcx,8), %rax      # data[i]
    # hist[ data[i] ] += 1
    # compute address: r15 + (rax*8)
    shl $3, %rax
    add %r15, %rax
    incq (%rax)

    inc %rcx
    jmp .Ldata_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

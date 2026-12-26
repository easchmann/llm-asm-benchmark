.text
.globl histogram
.type histogram, @function
histogram:
    pushq %rbp
    movq %rsp, %rbp

    # Save arguments in caller-saved registers we are free to modify
    movq %rdi, %r8      # n
    movq %rsi, %r9      # data
    movq %rdx, %r10     # nbins (temporary)
    movq %rcx, %r11     # hist

    # Clear hist: set nbins elements to 0
    movq %r11, %rdi
    movq %r10, %rcx
    xorl %eax, %eax
    rep stosq

    # Count occurrences
    xorl %ecx, %ecx     # i = 0
.Lloop:
    cmpq %r8, %rcx
    jge .Ldone
    movq (%r9,%rcx,8), %r10     # value = data[i]
    incq (%r11,%r10,8)          # hist[value]++
    incq %rcx
    jmp .Lloop

.Ldone:
    popq %rbp
    ret
.size histogram, .-histogram

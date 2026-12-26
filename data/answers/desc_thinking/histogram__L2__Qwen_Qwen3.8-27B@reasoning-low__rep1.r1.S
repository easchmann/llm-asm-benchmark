    .text
    .code 64
    .globl histogram
    .type histogram, @function

histogram:
    push rbx
    push r12
    push r13
    push r14

    mov r12, rcx      # r12 = hist
    mov r13, rsi      # r13 = data
    mov r14, rdi      # r14 = n

    # Zero out the histogram array (nbins * 8 bytes)
    mov rcx, rdx      # count = nbins
    mov rdi, r12      # destination = hist
    xor eax, eax
    rep stosq

    # Main loop: for each data element, increment the corresponding bin
    mov rcx, r14      # loop counter = n
    mov rsi, r13      # source pointer = data

.Lloop:
    mov rbx, [rsi]         # rbx = data[i]
    incl [r12 + rbx*8]    # hist[data[i]]++
    add rsi, 8
    dec rcx
    jnz .Lloop

    pop r14
    pop r13
    pop r12
    pop rbx
    ret

    .size histogram, .-histogram

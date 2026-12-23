    .text
    .globl histogram
    .type histogram, @function
histogram:
    // System V: rdi=n, rsi=data, rdx=nbins, rcx=hist
    mov %rdi, %r8    // r8 = n
    mov %rsi, %r9    // r9 = data
    mov %rdx, %r10   // r10 = nbins
    mov %rcx, %r11   // r11 = hist

    // Zero out the hist array (nbins elements of 8 bytes)
    xor %eax, %eax
    mov %r11, %rdi
    mov %r10, %rcx
    rep stosq

    // Counting loop over data
    mov %r8, %rcx    // counter = n
    test %rcx, %rcx
    jz .Ldone
.Lloop:
    mov (%r9), %rax          // load data[i]
    lea (%r11,%rax,8), %r10  // address of hist[value]
    incq (%r10)              // hist[value]++
    add $8, %r9              // advance data pointer
    dec %rcx
    jnz .Lloop
.Ldone:
    ret
    .size histogram, .-histogram

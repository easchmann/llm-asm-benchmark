.text
.globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
# rdi=n, rsi=data, rdx=nbins, rcx=hist
histogram:
    # Preserve callee-saved registers we use (rbx)
    pushq %rbx

    # Save arguments in registers that are not clobbered by rep stosq
    movq %rdi, %r8      # r8 = n
    movq %rsi, %r9      # r9 = data
    movq %rdx, %r10     # r10 = nbins
    movq %rcx, %r11     # r11 = hist

    # Zero the histogram array
    cld
    movq %r11, %rdi     # dest = hist
    movq %r10, %rcx     # count = nbins
    xorl %eax, %eax     # value = 0
    rep stosq           # clear nbins qwords

    # Set up pointer for main loop
    movq %r9, %rsi      # rsi = data
    movq %r8, %rax
    shlq $3, %rax       # n * 8
    addq %r9, %rax      # rax = data + n*8
    movq %rax, %rdi     # rdi = end-of-data pointer

    # If n == 0, skip loop (n >= 1 per problem, but safe)
    testq %r8, %r8
    jz .Lend

.Lloop:
    # Check if at least 4 elements remain (32 bytes)
    leaq 32(%rsi), %rax
    cmpq %rdi, %rax
    jg .Ltail

    # Load 4 data values
    movq 0(%rsi), %rax
    movq 8(%rsi), %rbx
    movq 16(%rsi), %rcx
    movq 24(%rsi), %rdx

    # Increment hist[rax]
    movq (%r11,%rax,8), %r8
    incq %r8
    movq %r8, (%r11,%rax,8)

    # Increment hist[rbx]
    movq (%r11,%rbx,8), %r8
    incq %r8
    movq %r8, (%r11,%rbx,8)

    # Increment hist[rcx]
    movq (%r11,%rcx,8), %r8
    incq %r8
    movq %r8, (%r11,%rcx,8)

    # Increment hist[rdx]
    movq (%r11,%rdx,8), %r8
    incq %r8
    movq %r8, (%r11,%rdx,8)

    addq $32, %rsi
    jmp .Lloop

.Ltail:
    # Handle remaining 0-3 elements
    cmpq %rdi, %rsi
    jge .Lend
    movq (%rsi), %rax
    movq (%r11,%rax,8), %r8
    incq %r8
    movq %r8, (%r11,%rax,8)
    addq $8, %rsi
    jmp .Ltail

.Lend:
    popq %rbx
    ret

/* histogram: compute histogram of long array */
    .globl histogram
    .text
histogram:
    # Save arguments in caller-saved registers
    movq %rdi, %r8      # r8 = n
    movq %rsi, %r9      # r9 = data
    movq %rdx, %r10     # r10 = nbins
    movq %rcx, %r11     # r11 = hist

    # Zero hist array (nbins elements of 8 bytes)
    movq %r11, %rdi     # dst = hist
    movq %r10, %rcx     # count = nbins
    xorl %eax, %eax     # value = 0
    rep stosq

    # Process data, unrolled by 4 for efficiency
    xorl %ecx, %ecx     # i = 0
    movq %r8, %rax      # rax = n
    subq $4, %rax       # rax = n - 4
    # If i > n-4, skip unrolled loop
    cmpq %rax, %rcx
    jg .Lscalar

.Lunrolled:
    # Process data[i], data[i+1], data[i+2], data[i+3]
    movq (%r9,%rcx,8), %rdx       # data[i]
    incq (%r11,%rdx,8)            # hist[data[i]]++

    movq 8(%r9,%rcx,8), %rdx      # data[i+1]
    incq (%r11,%rdx,8)

    movq 16(%r9,%rcx,8), %rdx     # data[i+2]
    incq (%r11,%rdx,8)

    movq 24(%r9,%rcx,8), %rdx     # data[i+3]
    incq (%r11,%rdx,8)

    addq $4, %rcx       # i += 4
    cmpq %rax, %rcx
    jle .Lunrolled      # continue while i <= n-4

.Lscalar:
    # Handle remaining elements (0 to 3)
    cmpq %r8, %rcx      # i < n ?
    jge .Ldone
    movq (%r9,%rcx,8), %rdx
    incq (%r11,%rdx,8)
    incq %rcx
    jmp .Lscalar

.Ldone:
    ret

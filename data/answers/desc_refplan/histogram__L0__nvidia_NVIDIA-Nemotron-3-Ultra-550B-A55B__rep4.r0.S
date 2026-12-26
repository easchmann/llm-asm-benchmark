.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero-initialize hist[0..nbins-1]
    xor %rax, %rax                # rax = bin index
clear_loop:
    cmp %rdx, %rax                # rax ? nbins
    jae count_start               # if rax >= nbins, done clearing
    movq $0, (%rcx,%rax,8)        # hist[rax] = 0
    inc %rax
    jmp clear_loop

count_start:
    xor %rax, %rax                # rax = data index
count_loop:
    cmp %rdi, %rax                # rax ? n
    jae done                      # if rax >= n, done counting
    mov (%rsi,%rax,8), %r8        # r8 = data[rax]
    incq (%rcx,%r8,8)             # hist[r8]++
    inc %rax
    jmp count_loop

done:
    ret
.size histogram, .-histogram

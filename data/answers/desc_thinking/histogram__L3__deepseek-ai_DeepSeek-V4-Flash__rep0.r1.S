    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Zero out histogram
    xor %eax, %eax
.Lzero_loop:
    cmp %rdx, %rax
    jge .Lzero_done
    movq $0, (%rcx, %rax, 8)
    inc %rax
    jmp .Lzero_loop
.Lzero_done:

    # Process data in scalar loop (simpler and avoids AVX complexity)
    xor %r8, %r8          # i = 0
.Lscalar_loop:
    cmp %rdi, %r8
    jge .Ldone
    movq (%rsi, %r8, 8), %r10
    incq (%rcx, %r10, 8)
    inc %r8
    jmp .Lscalar_loop

.Ldone:
    ret
    .size histogram, .-histogram

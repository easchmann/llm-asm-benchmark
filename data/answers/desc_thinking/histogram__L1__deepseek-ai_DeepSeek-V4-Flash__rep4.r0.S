    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist array
    xor %eax, %eax
    mov %rdx, %r8
    shl $3, %r8              # nbins * 8 bytes
    test %r8, %r8
    jz .Lzero_done
    mov %rcx, %r9
    lea (%rcx,%r8), %r10     # end pointer
    # Loop using SSE2 to store zeros (16 bytes at a time)
    pxor %xmm0, %xmm0
.Lzero_loop:
    cmp %r10, %r9
    jae .Lzero_done
    movdqu %xmm0, (%r9)
    add $16, %r9
    jmp .Lzero_loop
.Lzero_done:

    # Main histogram loop
    test %rdi, %rdi
    jz .Ldone

    xor %eax, %eax           # i = 0
.Lloop:
    mov (%rsi,%rax,8), %rdx  # data[i]
    incq (%rcx,%rdx,8)       # hist[data[i]]++
    inc %rax
    cmp %rdi, %rax
    jb .Lloop

.Ldone:
    ret
    .size histogram, .-histogram

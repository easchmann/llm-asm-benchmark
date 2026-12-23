    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist array - use 8-byte stores to be safe
    xor %eax, %eax
    mov %rdx, %r8
    shl $3, %r8              # nbins * 8 bytes
    test %r8, %r8
    jz .Lzero_done
    mov %rcx, %r9
    add %r8, %r9             # end pointer
    pxor %xmm0, %xmm0
.Lzero_loop:
    cmp %r9, %rcx
    jae .Lzero_done
    # Check if we have at least 16 bytes remaining
    lea 16(%rcx), %r10
    cmp %r9, %r10
    ja .Lzero_tail
    movdqu %xmm0, (%rcx)
    add $16, %rcx
    jmp .Lzero_loop
.Lzero_tail:
    # Zero remaining bytes one at a time (8 bytes each)
    movq %xmm0, (%rcx)
    add $8, %rcx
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

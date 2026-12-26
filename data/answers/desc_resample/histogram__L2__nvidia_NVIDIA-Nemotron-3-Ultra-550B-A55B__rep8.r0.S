.section .text
.globl histogram
.type histogram, @function
.align 16
histogram:
    .cfi_startproc
    # Save hist base pointer in %r9
    movq %rcx, %r9           # %r9 = hist
    # Zero hist array
    movq %r9, %r10           # %r10 = current pointer for zeroing
    movq %rdx, %rax          # %rax = nbins
    shrq $2, %rax            # %rax = nbins / 4 (number of YMM stores)
    vxorps %ymm0, %ymm0, %ymm0
    testq %rax, %rax
    jz .Lzero_remainder
.Lzero_loop:
    vmovdqu %ymm0, (%r10)
    addq $32, %r10
    decq %rax
    jnz .Lzero_loop
.Lzero_remainder:
    andq $3, %rdx            # %rdx = nbins % 4
    jz .Lzero_done
    xorq %rax, %rax
.Lzero_scalar:
    movq %rax, (%r10)
    addq $8, %r10
    decq %rdx
    jnz .Lzero_scalar
.Lzero_done:
    # Count frequencies
    movq %rdi, %rcx          # %rcx = n
    shrq $2, %rcx            # %rcx = n / 4
    jz .Lremainder
.Lcount_loop4:
    movq (%rsi), %rax
    movq 8(%rsi), %rdx
    movq 16(%rsi), %r8
    movq 24(%rsi), %r10
    addq $32, %rsi
    incq (%r9,%rax,8)
    incq (%r9,%rdx,8)
    incq (%r9,%r8,8)
    incq (%r9,%r10,8)
    decq %rcx
    jnz .Lcount_loop4
.Lremainder:
    andq $3, %rdi            # %rdi = n % 4
    jz .Ldone
.Lcount_rem:
    movq (%rsi), %rax
    addq $8, %rsi
    incq (%r9,%rax,8)
    decq %rdi
    jnz .Lcount_rem
.Ldone:
    ret
    .cfi_endproc
.size histogram, .-histogram

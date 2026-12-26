    .text
    .globl histogram
# histogram(long n, const long *data, long nbins, long *hist)
# rdi=n, rsi=data, rdx=nbins, rcx=hist
histogram:
    # Save parameters in caller-saved registers (r8-r11 are safe to use)
    movq %rdi, %r8      # r8 = n
    movq %rsi, %r9      # r9 = data
    movq %rdx, %r10     # r10 = nbins
    movq %rcx, %r11     # r11 = hist

    # Zero out hist array using AVX2 (store 4 longs per iteration)
    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0
    xorl %eax, %eax             # i = 0
    movq %r10, %rcx             # remaining = nbins

.Lzero_vector:
    cmpq $4, %rcx
    jl  .Lzero_tail
    vmovdqu %ymm0, (%r11,%rax,8)   # store 4 longs (32 bytes) unaligned
    addq $4, %rax
    subq $4, %rcx
    jmp .Lzero_vector

.Lzero_tail:
    testq %rcx, %rcx
    jle .Lzero_done
.Lzero_tail_loop:
    movq $0, (%r11,%rax,8)
    incq %rax
    decq %rcx
    jnz .Lzero_tail_loop
.Lzero_done:

    # Count occurrences: for i = 0 to n-1: hist[data[i]]++
    xorl %eax, %eax             # i = 0
.Lcount_loop:
    cmpq %r8, %rax
    jge .Lcount_done
    movq (%r9,%rax,8), %rdx     # load data[i]
    incq (%r11,%rdx,8)          # hist[data[i]]++
    incq %rax
    jmp .Lcount_loop
.Lcount_done:
    vzeroupper                  # clear AVX state before returning
    ret

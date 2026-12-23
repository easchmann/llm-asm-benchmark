    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12

    # ------------------------------------------------------
    # Zero out hist array (nbins long words)
    # rdx = nbins, rcx = hist base
    # ------------------------------------------------------
    movq %rdx, %r8            # nbins
    movq %rcx, %r9            # hist pointer
    vxorps %ymm0, %ymm0, %ymm0 # 256-bit zero

    # Handle blocks of 4 longs (32 bytes) with AVX
    movq %r8, %r10
    shrq $2, %r10             # number of 4-long blocks
    jz .Lzero_small
.Lzero_loop:
    vmovups %ymm0, (%r9)
    addq $32, %r9
    decq %r10
    jnz .Lzero_loop

.Lzero_small:
    andq $3, %r8              # remaining 0-3 longs
    jz .Lzero_done
.Lzero_remain:
    movq $0, (%r9)
    addq $8, %r9
    decq %r8
    jnz .Lzero_remain
.Lzero_done:

    # ------------------------------------------------------
    # Counting loop: for i=0..n-1: hist[data[i]]++
    # rdi = n, rsi = data, rcx = hist (still base)
    # ------------------------------------------------------
    movq %rdi, %r10           # n
    movq %rsi, %r11           # data pointer
    movq %rcx, %r12           # hist base
    xorl %eax, %eax           # i = 0

    # Process 4 elements at a time (unrolled)
    movq %r10, %r13
    shrq $2, %r13             # number of 4-element blocks
    jz .Lcount_remain

.Lcount_unroll:
    movq (%r11,%rax,8), %rbx
    incq (%r12,%rbx,8)
    movq 8(%r11,%rax,8), %rbx
    incq (%r12,%rbx,8)
    movq 16(%r11,%rax,8), %rbx
    incq (%r12,%rbx,8)
    movq 24(%r11,%rax,8), %rbx
    incq (%r12,%rbx,8)
    addq $4, %rax
    decq %r13
    jnz .Lcount_unroll

.Lcount_remain:
    # Handle remaining 0-3 elements
    movq %r10, %r13
    andq $3, %r13
    jz .Lcount_done
.Lcount_remain_loop:
    movq (%r11,%rax,8), %rbx
    incq (%r12,%rbx,8)
    incq %rax
    decq %r13
    jnz .Lcount_remain_loop

.Lcount_done:

    # Restore and return
    popq %r12
    popq %rbx
    ret

.size histogram, .-histogram

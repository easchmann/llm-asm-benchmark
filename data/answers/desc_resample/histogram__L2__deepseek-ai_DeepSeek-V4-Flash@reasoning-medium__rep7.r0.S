.text
.globl histogram
histogram:
    # Move arguments to callee-saved like registers (caller-saved used)
    movq %rdi, %r11         # n
    movq %rsi, %r9          # data
    movq %rdx, %r10         # nbins
    movq %rcx, %r8          # hist

    # Zero out hist[0..nbins-1]
    xorl %eax, %eax         # i = 0 (index in long units)
    # nbins/4 chunks
    movq %r10, %rcx
    shrq $2, %rcx           # chunks = nbins / 4
    testq %rcx, %rcx
    jz .L_zero_tail

    vpxor %ymm0, %ymm0, %ymm0   # 32‑byte zero
.L_zero_chunk:
    vmovdqu %ymm0, (%r8, %rax, 8)   # store 4 longs
    addq $4, %rax
    decq %rcx
    jnz .L_zero_chunk

.L_zero_tail:
    movq %r10, %rcx
    andq $3, %rcx           # remainder nbins % 4
    jz .L_zero_done
.L_zero_tail_loop:
    movq $0, (%r8, %rax, 8)
    incq %rax
    decq %rcx
    jnz .L_zero_tail_loop

.L_zero_done:
    # Count occurrences in data
    movq %r11, %rcx         # n
    testq %rcx, %rcx
    jz .L_done
    xorl %eax, %eax         # i = 0
.L_count_loop:
    movq (%r9, %rax, 8), %rdx   # load data[i]
    incq (%r8, %rdx, 8)         # hist[data[i]]++
    incq %rax
    decq %rcx
    jnz .L_count_loop

.L_done:
    vzeroupper
    ret

    .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Save arguments in registers that survive loops
    movq %rdi, %r8        # r8 = n
    movq %rsi, %r9        # r9 = data
    movq %rdx, %r10       # r10 = nbins
    movq %rcx, %r11       # r11 = hist

    # ---- Zero out hist ----
    # Use AVX2 to store 4 qwords (32 bytes) at a time
    movq %r10, %rax
    shrq $2, %rax         # number of 4-qword chunks
    movq %rax, %rdx       # chunk counter
    vpxor %ymm0, %ymm0, %ymm0
1:
    testq %rdx, %rdx
    jz 2f
    vmovdqu %ymm0, (%r11)
    addq $32, %r11
    decq %rdx
    jmp 1b
2:
    # Handle remaining 0-3 bins
    movq %r10, %rax
    andq $3, %rax
3:
    testq %rax, %rax
    jz 4f
    movq $0, (%r11)
    addq $8, %r11
    decq %rax
    jmp 3b
4:
    # Restore original hist base: r11 = r11 - nbins*8
    movq %r10, %rax
    shlq $3, %rax
    subq %rax, %r11       # r11 now points to start of hist

    # ---- Count values ----
    # rcx = n (as a working copy)
    movq %r8, %rcx

    # Process 4 elements per iteration
    movq %rcx, %rax
    shrq $2, %rax         # number of 4-element chunks
    movq %rax, %rdi       # chunk counter
    andq $3, %rcx         # remainder (0-3)

    movq %r9, %rsi        # data pointer
    movq %r11, %rdx       # hist base

    # Main unrolled loop (4 at a time)
5:
    testq %rdi, %rdi
    jz 6f                 # if no more chunks, go to remainder
    movq (%rsi), %rax
    movq 8(%rsi), %r8
    movq 16(%rsi), %r9
    movq 24(%rsi), %r10
    incq (%rdx, %rax, 8)
    incq (%rdx, %r8, 8)
    incq (%rdx, %r9, 8)
    incq (%rdx, %r10, 8)
    addq $32, %rsi
    decq %rdi
    jmp 5b

    # Handle remaining elements (0-3)
6:
    testq %rcx, %rcx
    jz 7f
6a:
    movq (%rsi), %rax
    incq (%rdx, %rax, 8)
    addq $8, %rsi
    decq %rcx
    jnz 6a

7:
    vzeroupper
    ret
    .size histogram, .-histogram

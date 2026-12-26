.globl histogram
histogram:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = data
    movq %rdx, %r14        # r14 = nbins
    movq %rcx, %r15        # r15 = hist

    # ---- Zero out hist ----
    movq %r14, %r8         # r8 = nbins
    shrq $2, %r8           # r8 = nbins / 4 (full vectors)
    movq %r14, %r9
    andq $3, %r9           # r9 = nbins % 4

    vpxor %ymm0, %ymm0, %ymm0

    xorq %r10, %r10        # vector loop counter (counts vectors, each 32 bytes)
.Lzero_loop:
    cmpq %r8, %r10
    jae .Lzero_scalar
    # r11 = hist + (r10 * 32) bytes, computed via shift (r10*32 = r10 << 5)
    movq %r10, %r11
    shlq $5, %r11
    addq %r15, %r11
    vmovdqu %ymm0, (%r11)
    incq %r10
    jmp .Lzero_loop

.Lzero_scalar:
    # r10 already = number of full vectors processed
    # rbx = hist + (r10*32) bytes = hist + (r10 << 5)
    movq %r10, %rbx
    shlq $5, %rbx
    addq %r15, %rbx
    xorq %r11, %r11
.Lzero_scalar_loop:
    cmpq %r9, %r11
    jae .Lzero_done
    movq $0, (%rbx, %r11, 8)
    incq %r11
    jmp .Lzero_scalar_loop

.Lzero_done:
    # ---- Main histogram counting loop ----
    xorq %rbx, %rbx        # i = 0
.Lmain_loop:
    cmpq %r12, %rbx
    jae .Ldone
    movq (%r13, %rbx, 8), %r10   # r10 = data[i]
    movq (%r15, %r10, 8), %r11   # r11 = hist[r10]
    incq %r11
    movq %r11, (%r15, %r10, 8)
    incq %rbx
    jmp .Lmain_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

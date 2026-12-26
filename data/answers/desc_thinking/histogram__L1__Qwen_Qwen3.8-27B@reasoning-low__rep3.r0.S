.text
.globl histogram

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    movq %rcx, %r8          # r8 = hist (original base for phase 2)

    # === Phase 1: Zero hist[0..nbins-1] ===
    xorq %rax, %rax
    movq %rdx, %r11         # r11 = nbins / 4
    shrq $2, %r11

.Lzero_loop:
    testq %r11, %r11
    je .Lzero_tail
    movq %rax, (%rcx)
    movq %rax, 8(%rcx)
    movq %rax, 16(%rcx)
    movq %rax, 24(%rcx)
    addq $32, %rcx
    decq %r11
    jmp .Lzero_loop

.Lzero_tail:
    movq %rdx, %r11
    andq $3, %r11           # r11 = nbins % 4
.Lzero_tail_loop:
    testq %r11, %r11
    je .Lzero_done
    movq %rax, (%rcx)
    addq $8, %rcx
    decq %r11
    jmp .Lzero_tail_loop
.Lzero_done:

    # === Phase 2: hist[data[i]]++ for i = 0..n-1 ===
    # r8 = hist, rsi = data, rdi = n
    testq %rdi, %rdi
    je .Ldone

    xorq %r11, %r11         # r11 = i (current index)
    movq %rdi, %r10         # r10 = n / 4 (full groups)
    shrq $2, %r10

.Ldata_loop:
    testq %r10, %r10
    je .Ldata_tail
    movq (%rsi, %r11, 8), %rax
    addq $1, (%r8, %rax, 8)
    movq 8(%rsi, %r11, 8), %rax
    addq $1, (%r8, %rax, 8)
    movq 16(%rsi, %r11, 8), %rax
    addq $1, (%r8, %rax, 8)
    movq 24(%rsi, %r11, 8), %rax
    addq $1, (%r8, %rax, 8)
    addq $4, %r11
    decq %r10
    jmp .Ldata_loop

.Ldata_tail:
    cmpq %r11, %rdi
    jge .Ldone
.Ldata_tail_loop:
    movq (%rsi, %r11, 8), %rax
    addq $1, (%r8, %rax, 8)
    incq %r11
    cmpq %r11, %rdi
    jne .Ldata_tail_loop

.Ldone:
    ret

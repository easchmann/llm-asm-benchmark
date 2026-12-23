    .text
    .globl histogram
    .type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Save the original hist pointer in r10 (caller-saved)
    mov %rcx, %r10

    # ----- Zero out hist using 16-byte SSE2 stores -----
    mov %rcx, %r8               # r8 = &hist[0]
    mov %rdx, %r9               # r9 = nbins
    shl $3, %r9                 # r9 = nbins * 8 (total bytes)
    pxor %xmm0, %xmm0           # xmm0 = 0

    jmp .zero_check
.zero_loop:
    movups %xmm0, (%r8)         # store 16 zero bytes
    add $16, %r8
    sub $16, %r9
.zero_check:
    cmp $16, %r9
    jae .zero_loop

    # Handle leftover bytes (< 16)
    test %r9, %r9
    jz .zero_done
    mov %r9, %rax

    # 8 bytes
    cmp $8, %rax
    jb .zero_4
    movq $0, (%r8)
    add $8, %r8
    sub $8, %rax
.zero_4:
    # 4 bytes
    cmp $4, %rax
    jb .zero_2
    movl $0, (%r8)
    add $4, %r8
    sub $4, %rax
.zero_2:
    # 2 bytes
    cmp $2, %rax
    jb .zero_1
    movw $0, (%r8)
    add $2, %r8
    sub $2, %rax
.zero_1:
    # 1 byte
    test %rax, %rax
    jz .zero_done
    movb $0, (%r8)
.zero_done:

    # ----- Increment histogram values -----
    mov %rdi, %r9               # r9 = n (loop counter)
    mov %rsi, %r8               # r8 = data pointer
    mov %r10, %r11              # r11 = hist base

    test %r9, %r9
    jz .count_done

.count_loop:
    mov (%r8), %rax             # load data[i]
    incq (%r11,%rax,8)          # hist[data[i]]++
    add $8, %r8                 # advance to next element
    dec %r9
    jnz .count_loop

.count_done:
    ret
    .size histogram, .-histogram

.text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    mov     %rcx, %r11            # save hist base
    mov     %rdx, %r10            # nbins

    vpxor   %ymm0, %ymm0, %ymm0   # zero vector
    xor     %rax, %rax            # byte offset for vector stores
    mov     %r10, %r9
    shr     $2, %r9               # number of 256-bit stores (4 elements each)
    jz      .scalar_zero

.vector_zero:
    vmovdqu %ymm0, (%r11, %rax)
    add     $32, %rax
    dec     %r9
    jnz     .vector_zero

    # compute remainder elements
    mov     %rax, %r9
    shr     $3, %r9               # elements zeroed by vector stores
    sub     %r9, %r10             # remainder count
    jz      .hist_loop_init
    lea     (%r11, %rax), %r11    # advance to remainder start

.scalar_zero:
    movq    $0, (%r11)
    add     $8, %r11
    dec     %r10
    jnz     .scalar_zero

.hist_loop_init:
    mov     %rcx, %r11            # restore hist base
    mov     %rdi, %rcx            # n

.hist_loop:
    mov     (%rsi), %rax          # load data[i]
    addq    $1, (%r11, %rax, 8)   # hist[data[i]]++
    add     $8, %rsi
    dec     %rcx
    jnz     .hist_loop

    vzeroupper
    ret

.size histogram, .-histogram

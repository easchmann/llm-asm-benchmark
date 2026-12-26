.globl trmv
.text

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8d, %r8d             # i = 0

.row_loop:
    cmp     %rdi, %r8             # if i >= n, done
    jge     .done

    lea     1(%r8), %r10          # r10 = i+1 (number of used entries)
    mov     %r10, %r11
    and     $-4, %r11             # r11 = (i+1) & -4  (vector count)

    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0
    xor     %r9d, %r9d            # j = 0

    # --- vector part j=0..r11-1 step 4 ---
    test    %r11, %r11
    jz      .scalar_loop

.vector_loop:
    vmovupd (%rsi,%r9,8), %ymm1    # L[i][j] .. L[i][j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1   # * x[j] .. x[j+3]
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $4, %r9
    cmp     %r11, %r9
    jl      .vector_loop

    # Proper horizontal reduction of ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1  # get upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add to lower 128 bits
    vhaddpd %xmm0, %xmm0, %xmm0    # reduce 2 lanes
    vhaddpd %xmm0, %xmm0, %xmm0    # reduce to scalar
    
.scalar_loop:
    # scalar tail j = r9 .. i
    cmp     %r8, %r9
    jg      .store

.scalar_iter:
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    cmp     %r8, %r9
    jle     .scalar_iter

.store:
    movsd   %xmm0, (%rcx,%r8,8)    # y[i] = sum

    lea     (%rsi,%rdi,8), %rsi    # advance L row pointer by n*8
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv

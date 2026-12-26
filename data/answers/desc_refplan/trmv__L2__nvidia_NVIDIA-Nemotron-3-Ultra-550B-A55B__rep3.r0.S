.globl trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8, %r8            # i = 0
    lea     (,%rdi,8), %r10     # r10 = stride = 8*n (bytes per row)

.row_loop:
    cmp     %r8, %rdi           # i < n ?
    jge     .done

    lea     1(%r8), %r11        # r11 = i+1 (number of used elements in this row)
    mov     %r11, %rax
    and     $-4, %rax           # rax = (i+1) & -4  (vector loop limit)

    vxorpd  %ymm0, %ymm0, %ymm0 # clear accumulator (4 partial sums)
    xor     %r9, %r9            # j = 0
    cmp     %rax, %r9
    jge     .scalar_part        # skip vector part if no full 4-element chunks

.vector_loop:
    vmovupd (%rsi,%r9,8), %ymm1     # load L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2     # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %r9
    cmp     %rax, %r9
    jl      .vector_loop

.scalar_part:
    # horizontal reduction of ymm0 -> xmm0 (low 64 bits = sum)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # scalar loop for remaining 1..3 elements (j from rax to i)
.scalar_loop:
    cmp     %r9, %r8
    jl      .store_result
    vmovsd  (%rsi,%r9,8), %xmm1
    vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r9
    jmp     .scalar_loop

.store_result:
    vmovsd  %xmm0, (%rcx,%r8,8)   # y[i] = sum

    add     %r10, %rsi            # advance to next row (L += 8*n)
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret
.size trmv, .-trmv

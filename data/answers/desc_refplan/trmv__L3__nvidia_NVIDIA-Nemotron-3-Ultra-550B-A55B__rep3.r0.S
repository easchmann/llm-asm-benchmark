.text
.global trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r9  = row stride (8*n)
    # r8  = row index i
    # rax = vector loop index j_vec
    # r10 = i+1 (elements in row)
    # r11 = (i+1) & -4  (vector loop limit)
    # ymm0 = accumulator
    # ymm1 = temporary for L vector
    # xmm0, xmm1 = scalar reduction

    mov     r9, rdi          # r9 = n
    shl     r9, 3            # r9 = 8*n (row stride in bytes)
    xor     r8, r8           # i = 0

.row_loop:
    cmp     r8, rdi
    jge     .done

    vxorpd  ymm0, ymm0, ymm0     # clear accumulator

    mov     r10, r8
    inc     r10                  # r10 = i+1
    mov     r11, r10
    and     r11, -4              # r11 = (i+1) & -4

    xor     rax, rax             # j_vec = 0

.vector_loop:
    cmp     rax, r11
    jge     .vector_done

    vmovupd ymm1, [rsi + rax*8]          # load 4 doubles from L row
    vmulpd  ymm1, ymm1, [rdx + rax*8]    # multiply by 4 doubles from x
    vaddpd  ymm0, ymm0, ymm1             # accumulate
    add     rax, 4
    jmp     .vector_loop

.vector_done:
    # reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vmovhlps xmm1, xmm0
    vaddsd  xmm0, xmm0, xmm1

    # scalar loop for remaining columns (j = r11 .. i)
    # r11 already holds start index, r10 = i+1 (limit)
.scalar_loop:
    cmp     r11, r10
    jge     .scalar_done

    vmovsd  xmm1, [rsi + r11*8]
    vmulsd  xmm1, xmm1, [rdx + r11*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     r11
    jmp     .scalar_loop

.scalar_done:
    vmovsd  [rcx + r8*8], xmm0   # store y[i]

    add     rsi, r9              # advance to next row (L += 8*n)
    inc     r8
    jmp     .row_loop

.done:
    vzeroupper
    ret
.size trmv, .-trmv

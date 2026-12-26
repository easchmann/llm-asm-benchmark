.text
.globl trmv
.type trmv, @function

trmv:
    /* 
     * System V calling convention:
     *   rdi = n
     *   rsi = L (row-major n x n matrix, lower triangle used)
     *   rdx = x (input vector)
     *   rcx = y (output vector)
     */
    mov     r10, rdi            # r10 = n
    mov     r11, r10
    shl     r11, 3              # r11 = 8*n (row stride in bytes)
    xor     r8, r8              # r8 = i (row index)

.outer_loop:
    vxorpd  ymm0, ymm0, ymm0    # clear vector accumulator

    mov     rdi, r8
    inc     rdi                 # rdi = i+1 (number of valid elements in this row)
    mov     rax, rdi
    and     rax, -4             # rax = (i+1) rounded down to multiple of 4
    test    rax, rax
    jz      .scalar_part        # no full vector chunks

    xor     r9, r9              # r9 = j (column index)

.vector_loop:
    vmovupd ymm1, [rsi + r9*8]  # load 4 elements from L row
    vmovupd ymm2, [rdx + r9*8]  # load 4 elements from x
    vmulpd  ymm1, ymm1, ymm2    # multiply
    vaddpd  ymm0, ymm0, ymm1    # accumulate
    add     r9, 4
    cmp     r9, rax
    jl      .vector_loop

.scalar_part:
    /* Reduce ymm0 (4 partial sums) to a single scalar in xmm0 */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0    # xmm0[0] = xmm0[1] = total sum

    /* Handle remaining 0..3 elements (j from rax to i) */
    mov     rax, rdi            # rax = i+1 (loop bound)
.scalar_loop:
    cmp     r9, rax
    jge     .store_result
    vmovsd  xmm1, [rsi + r9*8]
    vmovsd  xmm2, [rdx + r9*8]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    inc     r9
    jmp     .scalar_loop

.store_result:
    vmovsd  [rcx + r8*8], xmm0  # y[i] = sum
    add     rsi, r11            # advance to next row of L
    inc     r8
    cmp     r8, r10
    jl      .outer_loop

    vzeroupper
    ret

.size trmv, .-trmv

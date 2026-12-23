.section .text
.global trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Compute row stride = 8 * n
    mov     rax, rdi
    shl     rax, 3              # rax = 8*n (bytes per row)

    xor     r8, r8              # r8 = i = 0
    # rsi already points to first row of L

.row_loop:
    cmp     r8, rdi
    jge     .done               # if i >= n, exit

    # r10 = i + 1 (number of active columns in this row)
    lea     r10, [r8 + 1]
    # r11 = largest multiple of 4 <= r10
    mov     r11, r10
    and     r11, -4

    # Clear vector accumulator
    vxorpd  ymm0, ymm0, ymm0

    # Vectorized part: process 4 columns per iteration
    xor     r9, r9              # r9 = j = 0
    test    r11, r11
    jz      .vector_done

.vector_loop:
    vmovupd ymm1, [rsi + r9*8]  # load L[i][j..j+3]
    vmovupd ymm2, [rdx + r9*8]  # load x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2    # multiply
    vaddpd  ymm0, ymm0, ymm1    # accumulate
    add     r9, 4               # j += 4
    cmp     r9, r11
    jl      .vector_loop

.vector_done:
    # Horizontal reduction of ymm0 -> xmm0 (scalar sum)
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0    # xmm0[0] = sum of 4 lanes

    # Scalar part for remaining columns (j from r9 to i inclusive)
    cmp     r9, r8
    jg      .store_result       # no scalar elements if r9 > i

.scalar_loop:
    movsd   xmm1, [rsi + r9*8]  # L[i][j]
    mulsd   xmm1, [rdx + r9*8]  # * x[j]
    addsd   xmm0, xmm1          # accumulate
    inc     r9
    cmp     r9, r8
    jle     .scalar_loop

.store_result:
    vmovsd  [rcx + r8*8], xmm0  # y[i] = sum

    # Advance to next row
    add     rsi, rax            # rsi += 8*n
    inc     r8
    jmp     .row_loop

.done:
    vzeroupper
    ret

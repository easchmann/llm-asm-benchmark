.code64
.section .text
.global trmv
.type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Compute row stride = 8 * n
    mov     %rdi, %rax
    shl     $3, %rax              # rax = 8*n (bytes per row)

    xor     %r8, %r8              # r8 = i = 0
    # rsi already points to first row of L

.row_loop:
    cmp     %rdi, %r8
    jge     .done                 # if i >= n, exit

    # r10 = i + 1 (number of active columns in this row)
    lea     1(%r8), %r10
    # r11 = largest multiple of 4 <= r10
    mov     %r10, %r11
    and     $-4, %r11

    # Clear vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vectorized part: process 4 columns per iteration
    xor     %r9, %r9              # r9 = j = 0
    test    %r11, %r11
    jz      .vector_done

.vector_loop:
    vmovupd (%rsi,%r9,8), %ymm1   # load L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2   # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $4, %r9               # j += 4
    cmp     %r11, %r9
    jl      .vector_loop

.vector_done:
    # Horizontal reduction of ymm0 -> xmm0 (scalar sum)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of 4 lanes

    # Scalar part for remaining columns (j from r9 to i inclusive)
    cmp     %r8, %r9
    jg      .store_result         # no scalar elements if r9 > i

.scalar_loop:
    movsd   (%rsi,%r9,8), %xmm1   # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1   # * x[j]
    addsd   %xmm1, %xmm0          # accumulate
    inc     %r9
    cmp     %r8, %r9
    jle     .scalar_loop

.store_result:
    vmovsd  %xmm0, (%rcx,%r8,8)   # y[i] = sum

    # Advance to next row
    add     %rax, %rsi            # rsi += 8*n
    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    ret

.globl trmv
.text

trmv:
    # Save callee-saved registers if needed (none used beyond caller-saved)
    # System V: rdi=n, rsi=L, rdx=x, rcx=y

    xor     %r8, %r8                # i = 0

row_loop:
    cmp     %rdi, %r8               # if i >= n, done
    jge     done

    # r10 = i + 1 (number of used entries)
    lea     1(%r8), %r10
    # r11 = (i+1) & -4  (largest multiple of 4 <= i+1)
    mov     %r10, %r11
    and     $-4, %r11

    # Clear vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: j = 0, step 4, while j < r11
    xor     %r9, %r9                # j = 0
    test    %r11, %r11
    jz      scalar_loop

vec_loop:
    # Load 4 doubles from L[row] + 8*j
    vmovupd (%rsi,%r9,8), %ymm1    # 4 doubles from L[i][j..j+3]
    # Multiply by x[j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r9
    cmp     %r11, %r9
    jl      vec_loop

    # Reduce ymm0 to a scalar sum in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0    # [a+b, c+d, a+b, c+d] but lower lanes only
    vperm2f128 $0x08, %ymm0, %ymm0, %ymm1  # extract upper 128 bits
    vaddsd  %xmm1, %xmm0, %xmm0    # add upper to lower

scalar_loop:
    # Scalar part: for j = r11; j <= i; j++
    mov     %r9, %r9                # j = r11 (already set)
    cmp     %r8, %r9                # if j > i, skip scalar loop
    jg      store_result

scalar_body:
    # Load L[i][j] and x[j]
    movsd   (%rsi,%r9,8), %xmm1    # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1    # * x[j]
    addsd   %xmm1, %xmm0           # sum += product

    inc     %r9
    cmp     %r8, %r9
    jle     scalar_body

store_result:
    # Store y[i] = sum
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance L pointer to next row: L += n * 8
    lea     (%rsi,%rdi,8), %rsi

    inc     %r8
    jmp     row_loop

done:
    vzeroupper
    ret

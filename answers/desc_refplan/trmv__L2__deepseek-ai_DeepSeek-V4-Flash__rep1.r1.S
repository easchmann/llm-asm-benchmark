.globl trmv
.text

trmv:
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
    jz      vector_done

vec_loop:
    # Load 4 doubles from L[row] + 8*j
    vmovupd (%rsi,%r9,8), %ymm1    # 4 doubles from L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r9
    cmp     %r11, %r9
    jl      vec_loop

vector_done:
    # Reduce ymm0 to a scalar sum
    # Extract upper 128 bits into xmm1, add to lower
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has [a+b, c+d] — do horizontal add
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = (a+b) + (c+d), xmm0[1] = same

scalar_loop:
    # Scalar part: for j = r11; j <= i; j++
    mov     %r11, %r9               # j = r11
    cmp     %r8, %r9                # if j > i, skip scalar loop
    jg      store_result

scalar_body:
    movsd   (%rsi,%r9,8), %xmm1    # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1    # * x[j]
    addsd   %xmm1, %xmm0           # sum += product

    inc     %r9
    cmp     %r8, %r9
    jle     scalar_body

store_result:
    # Store y[i] = sum (xmm0[0])
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance L pointer to next row: L += n * 8
    lea     (%rsi,%rdi,8), %rsi

    inc     %r8
    jmp     row_loop

done:
    vzeroupper
    ret
